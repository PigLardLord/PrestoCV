import DiagnosticEvents
import DiagnosticLogging
import Foundation
import Synchronization

/// Keeps the record's folder out of the backup and its file protected while the device is locked.
public protocol RecordFolderProtecting: Sendable {
    /// Applies the protection to a folder that exists, and checks it took. Throws when it cannot be sure.
    func protect(_ folder: URL) throws
}

/// The protection the system gives: exclusion from backup and complete file protection on Apple platforms, and nothing on
/// a platform that has neither.
public struct SystemRecordProtection: RecordFolderProtecting {
    /// How long the files of the folder stay closed on iOS
    public enum Level: Sendable, Equatable {
        /// Closed while the device is locked
        case complete
        /// Closed until the first unlock after a start: readable and writable while locked after that
        case untilFirstUserAuthentication
    }

    public let level: Level

    public init() {
        level = .complete
    }

    public init(level: Level) {
        self.level = level
    }

    public func protect(_ folder: URL) throws {
        #if canImport(Darwin)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var excluded = folder
        try excluded.setResourceValues(values)
        guard try excluded.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true else {
            throw EventRecordFailure.write
        }
        #if os(iOS)
        let type: FileProtectionType = level == .complete ? .complete : .completeUntilFirstUserAuthentication
        try FileManager.default.setAttributes([.protectionKey: type], ofItemAtPath: folder.path)
        #endif
        #endif
    }
}

extension LogCategory {
    /// The record of the support file, which logs its own failures to the unified log only
    static let record = LogCategory("record")
}

/// Keeps the record of the support file in one JSON file on the device (ADR 0043). The folder is made on the first write,
/// excluded from backup and protected while the device is locked: before the first write of each launch the store applies
/// that to the folder, also to one that exists already, and writes nothing if it cannot.
///
/// `record` returns at once: one task merges the entries into the record under its bounds (`EventRetention`) and replaces
/// the file whole. A failure is logged to the logger it was given, which must not lead back to the record, so that a
/// failure of the record never enters it. A file it cannot read for now, such as one the locked device keeps closed, is
/// left as it is, and the entries wait for the next try; a file that does not read as a record is reported, and replaced
/// at the next entry.
public final class EventFileStore: EventStoring {
    private let pending = PendingEntries()
    private let writer: RecordFileWriter
    private let wake: AsyncStream<Void>.Continuation

    /// - Parameters:
    ///   - file: the record's file, such as `Library/Application Support/PrestoCVNext/Support/record.json`.
    ///   - logger: where the store's failures go. It must not lead to a `StoringLogger`, or a failure would feed itself.
    public convenience init(file: URL, logger: any DiagnosticLogger) {
        self.init(file: file, logger: logger, protection: SystemRecordProtection())
    }

    /// - Parameter protection: what keeps the folder out of the backup and its file protected.
    public init(file: URL, logger: any DiagnosticLogger, protection: any RecordFolderProtecting) {
        let writer = RecordFileWriter(file: file, pending: pending, logger: logger, protection: protection)
        let (wakes, wake) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        self.writer = writer
        self.wake = wake
        Task {
            for await _ in wakes { await writer.drain() }
        }
    }

    deinit {
        wake.finish()
    }

    public func record(_ entry: LogEntry, at time: Date) {
        pending.put(entry, at: time)
        wake.yield()
    }

    public func events(at time: Date) async throws(EventRecordFailure) -> [RecordedEvent] {
        try await writer.events(at: time)
    }

    public func clear() async throws(EventRecordFailure) {
        try await writer.clear()
    }

    /// Waits until everything recorded so far is merged into the record, and written when the file can be.
    public func flush() async {
        await writer.drain()
    }
}

/// The entries recorded and not merged yet, the latest `EventRetention.limit` of them: more could not be kept anyway, as
/// the record keeps that many events.
private final class PendingEntries: Sendable {
    private let entries = Mutex<[(LogEntry, Date)]>([])

    func put(_ entry: LogEntry, at time: Date) {
        entries.withLock { entries in
            entries.append((entry, time))
            if entries.count > EventRetention.limit { entries.removeFirst(entries.count - EventRetention.limit) }
        }
    }

    func take() -> [(LogEntry, Date)] {
        entries.withLock { entries in
            defer { entries = [] }
            return entries
        }
    }

    func drop() {
        entries.withLock { $0 = [] }
    }
}

/// Reads, merges and writes the record, one call at a time, off the main actor.
private actor RecordFileWriter {
    private let file: URL
    private let pending: PendingEntries
    private let logger: any DiagnosticLogger
    private let protection: any RecordFolderProtecting
    private let files = FileManager.default
    /// The record as it stands, once the file has been read; nil until then
    private var kept: [RecordedEvent]?
    /// Entries taken from the queue while the file could not be read, merged once it can
    private var waiting: [(LogEntry, Date)] = []
    /// The stored file does not read as a record, and nothing replaced it yet
    private var storedIsUnreadable = false
    /// The record holds more than the file: a write failed, or entries were merged and not written
    private var isUnwritten = false
    /// The file still holds events that expired: pruning them could not be written, and a read reports that
    private var pruneIsUnwritten = false
    /// Whether the folder was protected and the protection checked since the store started
    private var folderIsProtected = false
    /// Whether the file's failing to read, and the write's failing, were logged and no success has followed: a failure that
    /// goes on is logged once, not at every try
    private var readFailureIsLogged = false
    private var writeFailureIsLogged = false

    init(file: URL, pending: PendingEntries, logger: any DiagnosticLogger, protection: any RecordFolderProtecting) {
        self.file = file
        self.pending = pending
        self.logger = logger
        self.protection = protection
    }

    private var folder: URL { file.deletingLastPathComponent() }

    // MARK: Writing

    func drain() {
        waiting = Array((waiting + pending.take()).suffix(EventRetention.limit))
        guard !waiting.isEmpty || isUnwritten else { return }
        guard var events = loaded() else { return }
        for (entry, time) in waiting { events = EventRetention.record(entry, at: time, into: events) }
        waiting = []
        kept = events
        isUnwritten = true
        do {
            try persist(events)
            isUnwritten = false
            pruneIsUnwritten = false
            storedIsUnreadable = false
            writeFailureIsLogged = false
        } catch {
            if !writeFailureIsLogged { logger.error(.record, "record.writeFailed", .error(EventRecordFailure.write)) }
            writeFailureIsLogged = true
        }
    }

    /// Replaces the file with `events`, or removes it when none are left.
    private func persist(_ events: [RecordedEvent]) throws {
        if events.isEmpty {
            if files.fileExists(atPath: file.path) { try files.removeItem(at: file) }
            return
        }
        try prepareFolder()
        try RecordDocument.data(of: events).write(to: file, options: Self.writingOptions)
    }

    /// Makes the folder if it is missing, and protects it before the first write of this launch even if it exists: a launch
    /// that died between making it and protecting it must not leave a folder that is backed up.
    private func prepareFolder() throws {
        if !files.fileExists(atPath: folder.path) {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            folderIsProtected = false
        }
        guard !folderIsProtected else { return }
        try protection.protect(folder)
        folderIsProtected = true
    }

    private static var writingOptions: Data.WritingOptions {
        #if os(iOS)
        [.atomic, .completeFileProtection]
        #else
        [.atomic]
        #endif
    }

    // MARK: Reading

    /// The record, read from the file the first time: empty when there is no file, and when the file does not read as a
    /// record, which is then reported. Nil when the file cannot be read for now, so that nothing replaces it.
    private func loaded() -> [RecordedEvent]? {
        if let kept { return kept }
        guard files.fileExists(atPath: file.path) else {
            kept = []
            return []
        }
        let data: Data
        do {
            data = try RecordDocument.read(file)
        } catch RecordDocument.Failure.tooLarge {
            return unreadable()
        } catch {
            if !readFailureIsLogged { logger.error(.record, "record.readFailed", .error(EventRecordFailure.write)) }
            readFailureIsLogged = true
            return nil
        }
        readFailureIsLogged = false
        do throws(EventRecordFailure) {
            let events = try RecordDocument.events(in: data)
            kept = events
            return events
        } catch {
            return unreadable()
        }
    }

    private func unreadable() -> [RecordedEvent] {
        logger.error(.record, "record.readFailed", .error(EventRecordFailure.unreadable))
        storedIsUnreadable = true
        kept = []
        return []
    }

    /// The events current at `time`. Those that expired are forgotten in the file too, which is replaced, or removed when
    /// none are left: a record nobody adds to still loses what it may not keep. When that cannot be written the read throws
    /// `write`, rather than report a record that still holds the expired bytes as empty, and the next read tries again.
    func events(at time: Date) throws(EventRecordFailure) -> [RecordedEvent] {
        drain()
        guard let stored = loaded() else { throw .unreadable }
        guard !storedIsUnreadable else { throw .unreadable }
        let current = EventRetention.current(stored, at: time)
        if current.count != stored.count {
            kept = current
            isUnwritten = true
            pruneIsUnwritten = true
        }
        if pruneIsUnwritten {
            do {
                try persist(current)
                isUnwritten = false
                pruneIsUnwritten = false
                writeFailureIsLogged = false
            } catch {
                if !writeFailureIsLogged { logger.error(.record, "record.writeFailed", .error(EventRecordFailure.write)) }
                writeFailureIsLogged = true
                throw .write
            }
        }
        return current
    }

    // MARK: Clearing

    /// Removes the record's whole folder, so that a temporary file of a write cut short goes with the file; the next write
    /// makes and protects it again. What was recorded and not written is dropped only once the folder is gone: a Clear that
    /// fails leaves the record as it was.
    func clear() throws(EventRecordFailure) {
        do {
            if files.fileExists(atPath: folder.path) { try files.removeItem(at: folder) }
        } catch {
            logger.error(.record, "record.writeFailed", .error(EventRecordFailure.write))
            throw .write
        }
        pending.drop()
        waiting = []
        kept = []
        isUnwritten = false
        pruneIsUnwritten = false
        storedIsUnreadable = false
        folderIsProtected = false
        readFailureIsLogged = false
        writeFailureIsLogged = false
    }
}
