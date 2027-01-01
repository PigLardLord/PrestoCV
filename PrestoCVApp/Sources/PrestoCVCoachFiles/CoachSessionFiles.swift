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
/// schema 1 (`CoachSessionFileV1`), or 2 when it has texts not sent (`CoachSessionFileV2`), with every outcome of R12.
///
/// - The store owns three folders, `<folder>`, `<folder>/Quarantine/` and `<folder>/Records/`, which holds what a
///   CV made with the coach keeps beside it (`CoachRecordStore`, in `CoachSessionFiles+Records.swift`). It reaches a
///   path of its own only through `folders(through:)`, which checks each of them from the store's own folder down, without following a link: each
///   must be a real folder, or not be there. A link or anything but a folder in place of one is never gone through:
///   with one in place of `<folder>`, a load, a save and a removal fail as `unreadable` and touch nothing; with one in
///   place of the quarantine, a damaged file stays where it is and nothing is purged. A folder the store makes is
///   checked again once made.
/// - A read opens the file once, without following a link or blocking, and reads it through that descriptor within the
///   size cap. A link, or anything but a regular file, is `unreadable` and left as it is; a file over the cap is
///   `tooLarge` and not read; a newer schema is `upgradeRequired` and left as it is. Only a file of a schema it
///   knows that does not decode is corrupt: it goes to `<folder>/Quarantine/` with its bytes, as `<n>~session.json`,
///   where a copy can be restored from, and the log says why. The quarantine keeps a copy `QuarantineRetention.days`
///   from when it entered, and at most `maxQuarantined` copies: the purge runs when the coach opens and when a copy
///   enters.
/// - A save writes nothing that could not be read back: it encodes, checks the cap and decodes through the same strict
///   path as a read, and refuses the session (`wouldNotReadBack`) when the file would differ. It writes atomically, on
///   iOS with complete protection. It replaces only a session of a schema it knows, or none: a file left as it is by a
///   read is left as it is by a save and by a removal too, and a corrupt one goes to the quarantine first.
/// - Times are kept in whole seconds.
/// - "Erase everything" empties it, the quarantine included, and removes a link in place of `<folder>` as a link
///   (`ErasableStore`).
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
    private static let quarantineName = "Quarantine"
    private static let recordsName = "Records"

    /// The most copies the quarantine keeps: a file damaged again and again never fills the device.
    static let maxQuarantined = 5

    private let folder: URL
    private let forms: any TradeForms
    private let languages: [String]
    let logger: any DiagnosticLogger
    private let clock: any TimeSource

    /// - Parameters:
    ///   - folder: the store's own folder, which it makes at its first write.
    ///   - forms: the forms a session resumes over.
    ///   - languages: the tags of the languages the app supports, which the questions offer.
    ///   - clock: the time a damaged file enters the quarantine, and the purge's now.
    public init(
        folder: URL, forms: any TradeForms, languages: [String], logger: any DiagnosticLogger, clock: any TimeSource
    ) {
        self.folder = folder
        self.forms = forms
        self.languages = languages
        self.logger = logger
        self.clock = clock
    }

    // MARK: CoachSessionStore

    public func load(thisYear: Int) async throws(CoachSessionFailure) -> PendingCoachSession? {
        guard let folder = try ownFolder(for: "load") else { return nil }
        purgeQuarantine()
        guard let kept = try readKept(in: folder) else { return nil }
        let contents = kept.session
        var form: TradeForm?
        if let trade = contents.trade, let market = contents.market {
            do throws(TradeFormFailure) {
                form = try await forms.form(of: trade, in: market)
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
        let languages = Script.languages(languages, first: contents.language.tag)
        let script = form.map { Script(form: $0.cv, languages: languages) }
            ?? contents.bankTrade.map { Script(trade: $0, languages: languages) }
            ?? Script.withoutForm(searchedFor: contents.searchedFor, languages: languages)
        let session = CoachSession(script: script, answers: contents.answers, skipped: contents.skipped,
                                   thisYear: thisYear)
        let words = session.wordsOfALanguage
        let leftIn = contents.leftIn.filter { words[$0.key] != nil }
        let asked = Set(session.path.map(\.id))
        return PendingCoachSession(
            language: contents.language, questions: contents.questions,
            leftIn: leftIn, market: contents.market, seed: contents.seed,
            form: form, session: session, started: contents.started, changed: contents.changed,
            unsent: kept.unsent.filter { asked.contains($0.key) })
    }

    public func save(_ pending: PendingCoachSession) async throws(CoachSessionFailure) {
        if let kept = try ownFolder(for: "save") { _ = try keptForWrite(in: kept) }
        let file = CoachSessionFile(pending)
        let data: Data
        do {
            data = try file.encoded()
        } catch {
            throw refusing("notACoachFile")
        }
        guard data.count <= Self.maxBytes else { throw refusing("tooLarge") }
        let readBack: CoachSessionFile
        do throws(CoachSessionFileV1.Invalid) {
            readBack = try CoachSessionFile.decode(data).file
        } catch {
            throw refusing(Self.reason(error))
        }
        guard readBack == file else { throw refusing("differs") }
        let made: URL
        do throws(FolderRefusal) {
            made = try madeFolders(through: .coach)
        } catch .foreign {
            logger.error(.coach, "coach.session.folderRefused", .token("of", "save"))
            throw .unreadable
        } catch {
            logger.error(.coach, "coach.session.notWritten", .token("of", "save"))
            throw .writeFailed
        }
        do {
            try data.write(to: Self.file(in: made), options: Self.writingOptions)
        } catch {
            logger.error(.coach, "coach.session.notWritten", .token("of", "save"))
            throw .writeFailed
        }
    }

    public func remove() async throws(CoachSessionFailure) {
        guard let folder = try ownFolder(for: "remove"), try keptForWrite(in: folder) else { return }
        do {
            try FileManager.default.removeItem(at: Self.file(in: folder))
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
        switch folders(through: .coach) {
        case .absent: break
        case .foreign(let entry): erase(entry, into: &report, counted: true)
        case .real(let folder): eraseEntries(of: folder, into: &report)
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
            guard Self.kind(at: entry) == .folder else {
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

    /// What the file in the store's own `folder` holds now: nil when there is none. A file this store must leave as it
    /// is throws; a corrupt one goes to the quarantine first.
    private func readKept(in folder: URL) throws(CoachSessionFailure) -> CoachSessionFile.Contents? {
        let file = Self.file(in: folder)
        switch StoredCoachFile.read(file, maxBytes: Self.maxBytes) {
        case .absent: return nil
        case .unreadable: throw .unreadable
        case .tooLarge: throw .tooLarge
        case .newer(let version): throw .upgradeRequired(version: version)
        case .corrupt(let invalid): throw .corrupt(quarantined: setAside(file, because: invalid))
        case .session(let contents): return contents
        }
    }

    /// Whether a session of a schema the store knows is kept in the store's own `folder`, which a write may replace or
    /// remove. A damaged file goes to the quarantine first, and then none is kept; a file the store must leave as it
    /// is, or a damaged one that could not be set aside, throws.
    private func keptForWrite(in folder: URL) throws(CoachSessionFailure) -> Bool {
        do throws(CoachSessionFailure) {
            return try readKept(in: folder) != nil
        } catch {
            guard error == .corrupt(quarantined: true) else { throw error }
            return false
        }
    }

    private static func file(in folder: URL) -> URL { folder.appendingPathComponent(fileName, isDirectory: false) }

    /// Moves the damaged `file` into the quarantine under a name no copy has. True when it moved. The quarantine must
    /// be a real folder of the store: a link in its place could lead the person's answers anywhere.
    private func setAside(_ file: URL, because invalid: CoachSessionFileV1.Invalid) -> Bool {
        let reason = Self.reason(invalid)
        do {
            let quarantine = try madeFolders(through: .quarantine)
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
        guard case .real(let quarantine) = folders(through: .quarantine) else { return }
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

    // MARK: The folders the store owns

    /// A folder the store owns.
    enum OwnedFolder {
        /// The store's own folder, which holds the session's file.
        case coach
        /// The quarantine inside it, which holds the copies of damaged files.
        case quarantine
        /// The records inside it, one file for each CV made with the coach that has one.
        case records
    }

    /// Where the folders the store owns stand, from its own folder down to the one an operation uses.
    enum Folders: Equatable {
        /// Each is a real folder: the deepest is at this URL.
        case real(URL)
        /// One is not there, so neither is any below it.
        case absent
        /// The entry at this URL, in place of one of them, is a link or not a folder: the store never goes through it.
        case foreign(URL)
    }

    /// Why a folder of the store was not made.
    enum FolderRefusal: Error {
        /// A link or anything but a folder is in its place, or in place of a folder above it.
        case foreign
        case notMade
    }

    /// The folders the store owns from its own folder down to `deepest`, in that order.
    private func chain(through deepest: OwnedFolder) -> [URL] {
        switch deepest {
        case .coach: [folder]
        case .quarantine: [folder, folder.appendingPathComponent(Self.quarantineName, isDirectory: true)]
        case .records: [folder, folder.appendingPathComponent(Self.recordsName, isDirectory: true)]
        }
    }

    /// Checks every folder the store owns from its own folder down to `deepest`, without following a link, and stops
    /// at the first that is not there or is not a real folder. Every operation of the store starts here: it is the one
    /// way the store reaches a path of its own.
    func folders(through deepest: OwnedFolder) -> Folders {
        var reached = folder
        for url in chain(through: deepest) {
            switch Self.kind(at: url) {
            case .folder: reached = url
            case .absent: return .absent
            case .other: return .foreign(url)
            }
        }
        return .real(reached)
    }

    /// The folder `deepest`, made with each folder above it that is not there. Each is checked as `folders(through:)`
    /// checks it, before it is made and again once made, so a link that took its place meanwhile is not gone through
    /// either.
    func madeFolders(through deepest: OwnedFolder) throws(FolderRefusal) -> URL {
        var reached = folder
        for url in chain(through: deepest) {
            if Self.kind(at: url) == .absent {
                do {
                    // The folders above the store's own are the app's, made as they are missing
                    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                } catch {
                    guard Self.kind(at: url) != .absent else { throw .notMade }
                }
            }
            guard Self.kind(at: url) == .folder else { throw .foreign }
            reached = url
        }
        return reached
    }

    /// The store's own folder when it is a real one, nil when it is not there. A link or anything but a folder in its
    /// place fails `operation` as unreadable, and the log says so.
    private func ownFolder(for operation: StaticString) throws(CoachSessionFailure) -> URL? {
        switch folders(through: .coach) {
        case .real(let folder): return folder
        case .absent: return nil
        case .foreign:
            logger.error(.coach, "coach.session.folderRefused", .token("of", operation))
            throw .unreadable
        }
    }

    /// What is at a path, as `lstat` sees it: a link is never followed.
    enum PathKind { case folder, absent, other }

    static func kind(at url: URL) -> PathKind {
        var status = stat()
        guard lstat(url.path, &status) == 0 else { return errno == ENOENT ? .absent : .other }
        return (status.st_mode & S_IFMT) == S_IFDIR ? .folder : .other
    }

    static func isGone(_ error: any Error) -> Bool {
        let error = error as NSError
        let missing = [NSFileNoSuchFileError, NSFileReadNoSuchFileError]
        return (error.domain == NSCocoaErrorDomain && missing.contains(error.code))
            || (error.domain == NSPOSIXErrorDomain && error.code == Int(ENOENT))
    }
}

/// The bytes of a file of this store, read the one way it reads any (R12): opened once, without following a link or
/// blocking, checked and read through that descriptor within the size cap, and its envelope peeked.
enum CoachFileBytes {
    /// The bytes of a file whose schema is not newer than the one asked for.
    case data(Data)
    case absent, newer(Int), noEnvelope, unreadable, tooLarge

    static func read(_ url: URL, maxBytes: Int, version: Int) -> CoachFileBytes {
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { return errno == ENOENT ? .absent : .unreadable }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var status = stat()
        guard fstat(fd, &status) == 0, (status.st_mode & S_IFMT) == S_IFREG else { return .unreadable }
        guard Int(status.st_size) <= maxBytes else { return .tooLarge }
        let data: Data
        do { data = try handle.read(upToCount: maxBytes + 1) ?? Data() } catch { return .unreadable }
        guard data.count <= maxBytes else { return .tooLarge }
        guard let schema = schema(of: data) else { return .noEnvelope }
        // A newer integer schemaVersion is a session from a newer build, left alone
        return schema > version ? .newer(schema) : .data(data)
    }

    /// The schema the frozen envelope names, nil when there is none.
    static func schema(of data: Data) -> Int? {
        struct Envelope: Decodable { let schemaVersion: Int }
        do { return try JSONDecoder().decode(Envelope.self, from: data).schemaVersion } catch { return nil }
    }
}

/// The session's file, decoded strictly.
enum StoredCoachFile {
    case session(CoachSessionFile.Contents), absent, newer(Int), corrupt(CoachSessionFileV1.Invalid), unreadable
    case tooLarge

    static func read(_ url: URL, maxBytes: Int) -> StoredCoachFile {
        switch CoachFileBytes.read(url, maxBytes: maxBytes, version: CoachSessionFile.newestVersion) {
        case .absent: return .absent
        case .newer(let version): return .newer(version)
        case .noEnvelope: return .corrupt(.noEnvelope)
        case .unreadable: return .unreadable
        case .tooLarge: return .tooLarge
        case .data(let data):
            do throws(CoachSessionFileV1.Invalid) {
                return .session(try CoachSessionFile.decode(data).contents)
            } catch {
                return .corrupt(error)
            }
        }
    }
}
