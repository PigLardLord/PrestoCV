import DiagnosticLogging
import Foundation

/// Where the record of the support file is kept (ADR 0043). It takes log entries as they are, and nothing else: no text
/// can be given to it, so none can reach the file the person sends. The composition root makes the one store of the
/// process; `StoringLogger` writes to it and the Contact support screen reads it.
public protocol EventStoring: Sendable {
    /// Keeps the entry, as it came at `time`, under the record's bounds (`EventRetention`). It returns at once and never
    /// throws: a store that writes to a file writes later, and a failure stays out of the record.
    func record(_ entry: LogEntry, at time: Date)
    /// The events kept, oldest first, after everything recorded so far, without those older than the record keeps at
    /// `time`. A record that exists and cannot be read throws `unreadable`; one that does not exist yet is empty.
    func events(at time: Date) async throws(EventRecordFailure) -> [RecordedEvent]
    /// Empties the record: what was kept and what was recorded and not kept yet. It throws `write` when the record could
    /// not be removed.
    func clear() async throws(EventRecordFailure)
}

/// Why the record could not be read or emptied.
public enum EventRecordFailure: Error, Equatable, Sendable, LoggableError {
    /// The record exists, and does not read as one.
    case unreadable
    /// The record could not be written or removed.
    case write

    public var logCode: StaticString {
        switch self {
        case .unreadable: "unreadable"
        case .write: "write"
        }
    }
}

/// A logger that keeps each entry it is given in the record, with the time it came (ADR 0043). The composition root puts
/// it behind a `MinimumLevelLogger` at `notice`, so that the record keeps the decisions and the failures a person meets,
/// and not the steps.
public struct StoringLogger: DiagnosticLogger {
    private let store: any EventStoring
    private let now: @Sendable () -> Date

    /// - Parameter now: the time of an entry, which the composition root reads from the device's clock.
    public init(store: any EventStoring, now: @escaping @Sendable () -> Date) {
        self.store = store
        self.now = now
    }

    public func log(_ entry: LogEntry) {
        store.record(entry, at: now())
    }
}
