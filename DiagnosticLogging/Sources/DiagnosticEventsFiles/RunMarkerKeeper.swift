import DiagnosticEvents
import DiagnosticLogging
import Foundation
import Synchronization

/// Keeps the run's last phase in one small file, so that the next launch can tell whether the run before it closed by
/// itself while in use (ADR 0043 section 7). It is the only writer of the file, and every change goes through one lock in
/// the order the app tells it, so no change can overtake another.
///
/// A change is written before the call returns, never through a task of its own: the quit of a Mac ends the process
/// right after it is told, and a write left for later would be lost. The file is a few bytes, written atomically; the
/// folder is excluded from backup and protected until the first unlock (`completeUntilFirstUserAuthentication`, not the record's
/// `complete`: the marker holds one word and no personal data, and a change told while the device is locked, as a
/// background or a prewarm launch can be, must not fail and leave a stale token), and is not the record's, so that Clear on the support
/// screen cannot remove the marker of a run in use.
///
/// Nothing here throws: a write that fails is logged under the record's category to the logger it was given, which must not
/// lead into the record, and is tried again at the next change. A missing marker only means a closing is not told.
public final class RunMarkerKeeper: Sendable {
    private struct State {
        var ledger: RunPhaseLedger?
        var written: RunPhase?
        var folderProtected = false
        /// True while the earlier token could not be read because the device keeps the file closed (before the first unlock):
        /// nothing is written until it is read, so the unread token is not overwritten.
        var unread = false
        /// True once a refused read was logged: it is logged once per process
        var refusalLogged = false
        /// How the run before ended, found by a read after `begin` could not
        var late: PreviousRun?
    }

    private enum Reading {
        case token(RunPhase?)
        case closed
    }

    private let file: URL
    private let logger: any DiagnosticLogger
    private let protection: any RecordFolderProtecting
    private let state = Mutex(State())

    /// - Parameters:
    ///   - file: the marker's file, in a folder of its own.
    ///   - logger: where the marker's failures go. It must not lead into the record.
    ///   - protection: what keeps the folder out of the backup and protected.
    public init(file: URL, logger: any DiagnosticLogger, protection: any RecordFolderProtecting) {
        self.file = file
        self.logger = logger
        self.protection = protection
    }

    /// The protection of the marker's folder: out of the backup, closed only until the first unlock.
    public static var systemProtection: SystemRecordProtection {
        SystemRecordProtection(level: .untilFirstUserAuthentication)
    }

    /// The marker of the system, with `systemProtection`.
    public convenience init(file: URL, logger: any DiagnosticLogger) {
        self.init(file: file, logger: logger, protection: Self.systemProtection)
    }

    /// Starts this run: reads how the run before it ended, then marks this one `launching`, or `background` when the
    /// launch began in the background. It does that once per process; a later call changes nothing and reads no run.
    public func begin(isBackground: Bool) -> PreviousRun {
        state.withLock { state in
            guard state.ledger == nil else { return .none }
            state.ledger = RunPhaseLedger(startsInBackground: isBackground)
            switch read() {
            case .token(let last):
                flush(&state)
                return PreviousRun(last: last)
            case .closed:
                state.unread = true
                logRefusal(&state)
                return .none
            }
        }
    }

    /// The app told a phase: `foreground`, `background` or `ended`. Before `begin` it changes nothing.
    public func told(_ phase: RunPhase) {
        state.withLock { state in
            guard state.ledger != nil else { return }
            state.ledger?.told(phase)
            readAgain(&state)
            flush(&state)
        }
    }

    /// The launch settled and the app's real state is `real`, nil while it is inactive.
    public func settled(real: RunPhase?) {
        state.withLock { state in
            guard state.ledger != nil else { return }
            state.ledger?.settled(real: real)
            readAgain(&state)
            flush(&state)
        }
    }

    /// True while the earlier token could not be read yet: the earlier run may still come, through `takeLateRun()`.
    public var isUnread: Bool {
        state.withLock { $0.unread }
    }

    /// How the run before ended, when `begin` could not read the marker (the device was locked) and a later read could. Given
    /// once; nil when `begin` told it, or the marker is still closed.
    public func takeLateRun() -> PreviousRun? {
        state.withLock { state in
            let late = state.late
            state.late = nil
            return late
        }
    }

    /// Logs a refused read once per process, so that a fault that lasts (not the lock before the first unlock) is visible.
    private func logRefusal(_ state: inout State) {
        guard !state.refusalLogged else { return }
        state.refusalLogged = true
        logger.error(.record, "record.markerFailed", .error(RunMarkerFailure.read))
    }

    /// Reads the earlier token again while it is unread, before anything is written.
    private func readAgain(_ state: inout State) {
        guard state.unread else { return }
        guard case .token(let last) = read() else {
            logRefusal(&state)
            return
        }
        state.unread = false
        state.late = PreviousRun(last: last)
    }

    /// Writes the ledger's token when the file does not hold it yet, which also retries a write that failed.
    private func flush(_ state: inout State) {
        guard !state.unread, let current = state.ledger?.current, state.written != current else { return }
        let folder = file.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if !state.folderProtected {
                try protection.protect(folder)
                state.folderProtected = true
            }
            try Data(current.token.description.utf8).write(to: file, options: .atomic)
            state.written = current
        } catch {
            logger.error(.record, "record.markerFailed", .error(RunMarkerFailure.write))
        }
    }

    /// The token the file holds (nil for no file, a file larger than any token or any other text), or `closed` when the device
    /// keeps the file closed, as before the first unlock: that is not "no file".
    private func read() -> Reading {
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch let error as CocoaError where error.code == .fileReadNoPermission {
            return .closed
        } catch {
            // No file on a first launch, or a folder or other thing where it should be: no run is told
            return .token(nil)
        }
        guard data.count <= 16, let text = String(data: data, encoding: .utf8) else { return .token(nil) }
        return .token(RunPhase(token: text))
    }
}

/// Why the marker could not be kept, as a word chosen in code.
enum RunMarkerFailure: LoggableError {
    case write, read

    var logCode: StaticString {
        switch self {
        case .write: "write"
        case .read: "read"
        }
    }
}
