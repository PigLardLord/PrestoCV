import DiagnosticLogging
import Foundation
#if canImport(Glibc)   // outbound adapter: platform code is allowed here (R11)
import Glibc
#elseif canImport(Android)
import Android
#elseif canImport(Darwin)
import Darwin
#endif
import PrestoCVApplication
import PrestoCVWorkflowPorts
import TradeCoach

extension LogCategory {
    /// The coach's session closed halfway (#874)
    static let coach = LogCategory("coach")
}

/// The adapter of `CoachSessionStore`: the session the person closed halfway, in one file, `<folder>/session.json`, of
/// schema 1 (`CoachSessionFileV1`), with every outcome of R12.
///
/// - A read opens the file once, without following a link or blocking, and reads it through that descriptor within the
///   size cap. A link, or anything but a regular file, is `unreadable` and left as it is; a file over the cap is
///   `tooLarge` and not read; a newer schema is `upgradeRequired` and left as it is. Only a file of schema 1 that does
///   not decode is corrupt: it goes to `<folder>/Quarantine/` with its bytes, as `<n>~session.json`, where a copy can
///   be restored from, and the log says why. The quarantine keeps a copy `QuarantineRetention.days` from when it
///   entered, and at most `maxQuarantined` copies: the purge runs when the coach opens and when a copy enters. A link
///   or a file in its place is no quarantine, and a damaged file then stays where it is.
/// - A save writes nothing that could not be read back: it encodes, checks the cap and decodes through the same strict
///   path as a read, and refuses the session (`wouldNotReadBack`) when the file would differ. It writes atomically, on
///   iOS with complete protection. It replaces only a session of this schema, or none: a file left as it is by a read
///   is left as it is by a save and by a removal too, and a corrupt one goes to the quarantine first.
/// - Times are kept in whole seconds.
/// - "Erase everything" empties it, the quarantine included (`ErasableStore`).
/// - A session is resumed over the form its trade has now (`TradeForms`): a trade no longer bundled resumes as "Il mio
///   mestiere non c'è", and an answer to a question no longer asked is ignored. A form that is there and does not read
///   makes the load `unreadable`, and the file is left as it is.
///
/// The composition makes one store for the app, and the actor serves its calls one at a time. The log names a kind of
/// failure only, never a value of the file, which holds the person's answers.
public actor CoachSessionFiles: CoachSessionStore, ErasableStore {
    /// The largest file read or written: far more than the answers of any session.
    public static let maxBytes = 1_048_576

    /// Atomic, and on iOS with complete protection (R12). A Mac does not apply the protection.
    static var writingOptions: Data.WritingOptions {
        #if os(iOS)
        [.atomic, .completeFileProtection]
        #else
        [.atomic]
        #endif
    }

    private static let fileName = "session.json"

    /// The most copies the quarantine keeps: a file damaged again and again never fills the device.
    static let maxQuarantined = 5

    private let folder: URL
    private let forms: any TradeForms
    private let logger: any DiagnosticLogger
    private let clock: any TimeSource

    private var file: URL { folder.appendingPathComponent(Self.fileName, isDirectory: false) }
    private var quarantine: URL { folder.appendingPathComponent("Quarantine", isDirectory: true) }

    /// - Parameters:
    ///   - folder: the store's own folder, which it makes at its first write.
    ///   - forms: the forms a session resumes over.
    ///   - clock: the time a damaged file enters the quarantine, and the purge's now.
    public init(folder: URL, forms: any TradeForms, logger: any DiagnosticLogger, clock: any TimeSource) {
        self.folder = folder
        self.forms = forms
        self.logger = logger
        self.clock = clock
    }

    // MARK: CoachSessionStore

    public func load(thisYear: Int) async throws(CoachSessionFailure) -> PendingCoachSession? {
        purgeQuarantine()
        guard let contents = try readKept() else { return nil }
        var form: TradeForm?
        if let trade = contents.trade {
            do throws(TradeFormFailure) {
                form = try await forms.form(of: trade, in: contents.market)
            } catch .missing {
                // A trade no longer bundled: no trade, with the answers its questions still take
                logger.notice(.coach, "coach.session.tradeMissing")
            } catch {
                // A form there that does not read now may read later: resuming without it would write the trade off
                // at the next save, with the answers to its questions
                logger.error(.coach, "coach.session.formUnreadable")
                throw .unreadable
            }
        }
        let script = form.map { Script(form: $0.cv) } ?? Script.withoutForm(searchedFor: "")
        let session = CoachSession(script: script, answers: contents.answers, skipped: contents.skipped,
                                   thisYear: thisYear)
        return PendingCoachSession(market: contents.market, seed: contents.seed, form: form, session: session,
                                   started: contents.started, changed: contents.changed)
    }

    public func save(_ pending: PendingCoachSession) async throws(CoachSessionFailure) {
        _ = try keptForWrite()
        let dto = CoachSessionFileV1(pending)
        let data: Data
        do {
            data = try CoachSessionFileV1.encoder().encode(dto)
        } catch {
            throw refusing("notACoachFile")
        }
        guard data.count <= Self.maxBytes else { throw refusing("tooLarge") }
        let readBack: CoachSessionFileV1
        do throws(CoachSessionFileV1.Invalid) {
            readBack = try CoachSessionFileV1.decode(data).file
        } catch {
            throw refusing(Self.reason(error))
        }
        guard readBack == dto else { throw refusing("differs") }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: file, options: Self.writingOptions)
        } catch {
            logger.error(.coach, "coach.session.notWritten", .token("of", "save"))
            throw .writeFailed
        }
    }

    public func remove() async throws(CoachSessionFailure) {
        guard try keptForWrite() else { return }
        do {
            try FileManager.default.removeItem(at: file)
        } catch {
            guard !Self.isGone(error) else { return }
            logger.error(.coach, "coach.session.notWritten", .token("of", "remove"))
            throw .writeFailed
        }
    }

    // MARK: ErasableStore

    /// Removes every entry of the coach's folder: the session's file whatever it holds, every copy in the quarantine,
    /// and any other, such as the copy a write that did not end leaves behind. A link, in place of the folder or of an
    /// entry, is removed as itself: what it points to is never touched. The files removed are counted, the folders
    /// are not.
    public func eraseAll() async -> EraseAllReport {
        var report = EraseAllReport(erased: 0)
        switch Self.isRealDirectory(folder) {
        case nil: break
        case false?: erase(folder, into: &report, counted: true)
        case true?: eraseEntries(of: folder, into: &report)
        }
        return report
    }

    /// Removes every entry of a real folder, and each folder in it once emptied. One that cannot be listed stays in
    /// the report, and the log says so.
    private func eraseEntries(of directory: URL, into report: inout EraseAllReport) {
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        } catch {
            guard !Self.isGone(error) else { return }
            logger.error(.coach, "coach.session.notWritten", .token("of", "erase"))
            report.remaining.append(RemainingItem(kind: .coachSession, name: directory.lastPathComponent))
            return
        }
        for name in names.sorted() {
            let entry = directory.appendingPathComponent(name)
            guard Self.isRealDirectory(entry) == true else {
                erase(entry, into: &report, counted: true)
                continue
            }
            let left = report.remaining.count
            eraseEntries(of: entry, into: &report)
            if report.remaining.count == left { erase(entry, into: &report, counted: false) }
        }
    }

    private func erase(_ url: URL, into report: inout EraseAllReport, counted: Bool) {
        do {
            try FileManager.default.removeItem(at: url)
            if counted { report.erased += 1 }
        } catch {
            guard !Self.isGone(error) else { return }
            logger.error(.coach, "coach.session.notWritten", .token("of", "erase"))
            report.remaining.append(RemainingItem(kind: .coachSession, name: url.lastPathComponent))
        }
    }

    // MARK: Reading

    /// What the file holds now: nil when there is none. A file this store must leave as it is throws; a corrupt one
    /// goes to the quarantine first.
    private func readKept() throws(CoachSessionFailure) -> CoachSessionFileV1.Contents? {
        switch StoredCoachFile.read(file, maxBytes: Self.maxBytes) {
        case .absent: return nil
        case .unreadable: throw .unreadable
        case .tooLarge: throw .tooLarge
        case .newer(let version): throw .upgradeRequired(version: version)
        case .corrupt(let invalid): throw .corrupt(quarantined: setAside(because: invalid))
        case .session(let contents): return contents
        }
    }

    /// Whether a session of this schema is kept, which a write may replace or remove. A damaged file goes to the
    /// quarantine first, and then none is kept; a file the store must leave as it is, or a damaged one that could not
    /// be set aside, throws.
    private func keptForWrite() throws(CoachSessionFailure) -> Bool {
        do throws(CoachSessionFailure) {
            return try readKept() != nil
        } catch {
            guard error == .corrupt(quarantined: true) else { throw error }
            return false
        }
    }

    /// Moves the damaged file into the quarantine under a name no copy has. True when it moved. The quarantine must be
    /// a real folder of the store: a link in its place could lead the person's answers anywhere.
    private func setAside(because invalid: CoachSessionFileV1.Invalid) -> Bool {
        let reason = Self.reason(invalid)
        do {
            try FileManager.default.createDirectory(at: quarantine, withIntermediateDirectories: true)
            guard Self.isRealDirectory(quarantine) == true else { throw CocoaError(.fileWriteUnknown) }
            let taken = Set(try FileManager.default.contentsOfDirectory(atPath: quarantine.path))
            let number = (1...).first { !taken.contains("\($0)~\(Self.fileName)") } ?? 1
            let copy = quarantine.appendingPathComponent("\(number)~\(Self.fileName)")
            // A copy's age counts from when it enters the quarantine
            try FileManager.default.setAttributes([.modificationDate: clock.now()], ofItemAtPath: file.path)
            try FileManager.default.moveItem(at: file, to: copy)
            logger.notice(.coach, "coach.session.quarantined", .token("reason", reason))
            purgeQuarantine()
            return true
        } catch {
            logger.error(.coach, "coach.session.quarantineFailed", .token("reason", reason))
            return false
        }
    }

    /// Removes the copies the quarantine kept longer than `QuarantineRetention`, counted from when each entered it, and
    /// the oldest beyond `maxQuarantined`. A copy that cannot be removed stays and is logged: the purge never fails
    /// what the store was doing.
    private func purgeQuarantine() {
        guard Self.isRealDirectory(quarantine) == true else { return }
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(atPath: quarantine.path)
        } catch {
            if !Self.isGone(error) { logger.error(.coach, "coach.session.notWritten", .token("of", "purge")) }
            return
        }
        let oldest = clock.now().addingTimeInterval(-QuarantineRetention.seconds)
        let newestFirst = names.map { quarantine.appendingPathComponent($0) }
            .map { (url: $0, entered: Self.entered($0)) }
            .sorted { ($0.entered, $0.url.lastPathComponent) > ($1.entered, $1.url.lastPathComponent) }
        var purged = 0
        for (index, copy) in newestFirst.enumerated() where index >= Self.maxQuarantined || copy.entered < oldest {
            do {
                try FileManager.default.removeItem(at: copy.url)
                purged += 1
            } catch {
                guard !Self.isGone(error) else { continue }
                logger.error(.coach, "coach.session.notWritten", .token("of", "purge"))
            }
        }
        if purged > 0 { logger.notice(.coach, "coach.session.quarantinePurged", .count("copies", purged)) }
    }

    /// When a copy entered the quarantine; one whose time does not read goes first.
    private static func entered(_ copy: URL) -> Date {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: copy.path)
            return attributes[.modificationDate] as? Date ?? .distantPast
        } catch {
            return .distantPast
        }
    }

    /// Logs a session the store would not write, and the failure it throws.
    private func refusing(_ reason: StaticString) -> CoachSessionFailure {
        logger.error(.coach, "coach.session.writeRefused", .token("reason", reason))
        return .wouldNotReadBack
    }

    private static func reason(_ invalid: CoachSessionFileV1.Invalid) -> StaticString {
        switch invalid {
        case .noEnvelope: "noEnvelope"
        case .notACoachFile: "notACoachFile"
        case .invalid: "invalid"
        }
    }

    /// Whether `url` is a real folder, not a link to one; nil when nothing is there.
    static func isRealDirectory(_ url: URL) -> Bool? {
        var status = stat()
        guard lstat(url.path, &status) == 0 else { return errno == ENOENT ? nil : false }
        return (status.st_mode & S_IFMT) == S_IFDIR
    }

    private static func isGone(_ error: any Error) -> Bool {
        let error = error as NSError
        let missing = [NSFileNoSuchFileError, NSFileReadNoSuchFileError]
        return (error.domain == NSCocoaErrorDomain && missing.contains(error.code))
            || (error.domain == NSPOSIXErrorDomain && error.code == Int(ENOENT))
    }
}

/// The session's file, read the one way this store reads it (R12): opened once, without following a link or blocking,
/// checked and read through that descriptor within the size cap, its envelope peeked, then decoded strictly.
enum StoredCoachFile {
    case session(CoachSessionFileV1.Contents), absent, newer(Int), corrupt(CoachSessionFileV1.Invalid), unreadable
    case tooLarge

    static func read(_ url: URL, maxBytes: Int) -> StoredCoachFile {
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { return errno == ENOENT ? .absent : .unreadable }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var status = stat()
        guard fstat(fd, &status) == 0, (status.st_mode & S_IFMT) == S_IFREG else { return .unreadable }
        guard Int(status.st_size) <= maxBytes else { return .tooLarge }
        let data: Data
        do { data = try handle.read(upToCount: maxBytes + 1) ?? Data() } catch { return .unreadable }
        guard data.count <= maxBytes else { return .tooLarge }
        // The frozen envelope: a newer integer schemaVersion is a session from a newer build, left alone
        struct Peek: Decodable { let schemaVersion: Int }
        let schema: Int
        do {
            schema = try JSONDecoder().decode(Peek.self, from: data).schemaVersion
        } catch {
            return .corrupt(.noEnvelope)
        }
        if schema > CoachSessionFileV1.version { return .newer(schema) }
        do throws(CoachSessionFileV1.Invalid) {
            return .session(try CoachSessionFileV1.decode(data).contents)
        } catch {
            return .corrupt(error)
        }
    }
}
