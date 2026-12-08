import DiagnosticLogging
import Foundation
import Synchronization

/// Tells the next launch whether this run ended unexpectedly: a file written when the run is in the foreground and removed
/// when the app moves to the background or ends cleanly (ADR 0043). A launch that finds the file still there knows that
/// the run before it was cut off, by a crash, a hang the system ended or a kill, while it was in the foreground.
///
/// An app the system ends after it moved to the background is no crash: it removed its marker when it moved. It writes the
/// marker again when it comes back. The file is empty and sits in the support folder of the record, which the store keeps
/// out of the backup and protected; a marker a backup restored would tell of a crash that never happened.
///
/// Every call is quick and never throws: a marker that cannot be written or removed is logged to the unified log only,
/// under the record's category, and a missing marker only means a crash is not told.
public final class RunMarker: Sendable {
    private struct State {
        /// False once the app moved to the background, until it comes back.
        var running = true
        /// True once the process ends: nothing marks the run after that.
        var ended = false
    }

    private let file: URL
    private let logger: any DiagnosticLogger
    private let protection: any RecordFolderProtecting
    private let state = Mutex(State())

    /// - Parameters:
    ///   - file: the marker's file, in the support folder of the record.
    ///   - logger: where the marker's failures go. It must not lead into the record.
    ///   - protection: what keeps the folder out of the backup and protected.
    public init(file: URL, logger: any DiagnosticLogger, protection: any RecordFolderProtecting) {
        self.file = file
        self.logger = logger
        self.protection = protection
    }

    /// The marker of the system: its folder out of the backup, protected as the record's is.
    public convenience init(file: URL, logger: any DiagnosticLogger) {
        self.init(file: file, logger: logger, protection: SystemRecordProtection())
    }

    /// Starts a run. Returns whether the run before it ended unexpectedly: the marker was still there. Then marks this run,
    /// unless the app is not in the foreground (`isActive` false: a launch the system made in the background) or already
    /// moved to the background. The mark that was there is removed in that case, since the run before it is told.
    public func begin(isActive: Bool) -> Bool {
        state.withLock { state in
            let previous = FileManager.default.fileExists(atPath: file.path)
            if !isActive { state.running = false }
            if state.running && !state.ended { write() } else { remove() }
            return previous
        }
    }

    /// The process ends: the run ends cleanly, and no later change marks it again.
    public func end() {
        state.withLock { state in
            state.ended = true
            state.running = false
            remove()
        }
    }

    /// The app moved to the background, or ends: the run ends cleanly from here.
    public func rest() {
        state.withLock { state in
            state.running = false
            remove()
        }
    }

    /// Writes the mark again if the run is in the foreground and it is gone: Clear on the support screen removes the whole
    /// folder, the mark with it. In the background it does nothing.
    public func restore() {
        state.withLock { state in
            if state.running && !state.ended { write() }
        }
    }

    /// The app came back to the foreground: a run that is cut off from here on is told.
    public func resume() {
        state.withLock { state in
            guard !state.ended else { return }
            state.running = true
            write()
        }
    }

    private func write() {
        let folder = file.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try protection.protect(folder)
            try Data().write(to: file, options: .atomic)
        } catch {
            logger.error(.record, "record.markerFailed", .error(RunMarkerFailure.write))
        }
    }

    private func remove() {
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            try FileManager.default.removeItem(at: file)
        } catch {
            logger.error(.record, "record.markerFailed", .error(RunMarkerFailure.remove))
        }
    }
}

/// Why the mark could not be kept, as a word chosen in code. A mark that stays after a failed removal is tried again at the
/// next move to the background.
enum RunMarkerFailure: LoggableError {
    case write, remove

    var logCode: StaticString {
        switch self {
        case .write: "write"
        case .remove: "remove"
        }
    }
}
