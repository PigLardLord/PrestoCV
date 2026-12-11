import DiagnosticLogging

/// Where a run of the app stands, as the word the run marker keeps (ADR 0043 section 7). The marker holds the last one the
/// run reached, so that the next launch can tell how the run before it ended.
public enum RunPhase: Sendable, Equatable, CaseIterable {
    /// The app started and is not yet known to be in use or away. A run that is cut off here is told.
    case launching
    /// The app is active, in use. A run that is cut off here is told.
    case foreground
    /// The app is in the background. A run the system ends here is no crash.
    case background
    /// The process is quitting. Nothing after it changes the marker.
    case ended

    /// The word of the phase, chosen in code: the content of the marker file and the value of a log field.
    public var token: StaticString {
        switch self {
        case .launching: "launching"
        case .foreground: "foreground"
        case .background: "background"
        case .ended: "ended"
        }
    }

    /// The phase a stored word names, or nil for any other text: the reading is strict.
    public init?(token: String) {
        guard let phase = Self.allCases.first(where: { $0.token.description == token }) else { return nil }
        self = phase
    }
}

/// The last phase of a run, kept in order from the launch to the quit. The app tells what happens in the order it happens;
/// the ledger decides the token the marker holds, and nothing else decides it.
///
/// - A phase told is a fact, so it is kept at once, also during the launch: nothing is held back until the composition
///   is ready, and the launch's own await does not lose a change.
/// - When the launch settles, the app's real state is read and kept, so a change that came before anything listened is
///   not missed.
/// - `inactive` (a call, the Control Centre, the app switcher on its way) is no phase: it changes nothing.
/// - `ended` absorbs: nothing told or read after the quit changes the token.
///
/// A token one change stale mislabels the phase at worst; it never hides a run that was in use, since in use is always
/// the last thing the app told.
public struct RunPhaseLedger: Sendable, Equatable {
    /// The token the marker should hold
    public private(set) var current: RunPhase

    /// - Parameter startsInBackground: True when the launch began in the background, as a prewarm does: its token is
    ///   `background` from the first write, so that a kill before the person opens the app is no crash.
    public init(startsInBackground: Bool) {
        current = startsInBackground ? .background : .launching
    }

    /// The app told a phase. Only `foreground`, `background` and `ended` are told; `launching` is the start's alone.
    public mutating func told(_ phase: RunPhase) {
        guard current != .ended, phase != .launching else { return }
        current = phase
    }

    /// The launch settled, and the app's real state is `real`: `foreground` or `background`, or nil while it is inactive.
    public mutating func settled(real: RunPhase?) {
        guard let real, real == .foreground || real == .background else { return }
        told(real)
    }
}

/// How the run before this one ended, as its marker says.
public enum PreviousRun: Sendable, Equatable {
    /// It ended while in use, or before it was known to be away: the app closed by itself.
    case unexpected(RunPhase)
    /// It ended in the background: the system's normal close, or the person's swipe away.
    case systemClosed
    /// A normal quit, or no marker: nothing to tell.
    case none

    public init(last: RunPhase?) {
        switch last {
        case .foreground?: self = .unexpected(.foreground)
        case .launching?: self = .unexpected(.launching)
        case .background?: self = .systemClosed
        case .ended?, nil: self = .none
        }
    }

    /// Logs `launch.previousEnded`: a notice for a run that ended while in use, info for the system's close, nothing for a
    /// normal quit. The line holds the phase word and nothing else.
    public func report(to logger: any DiagnosticLogger) {
        switch self {
        case .unexpected(let phase): logger.notice(.launch, "launch.previousEnded", .token("phase", phase.token))
        case .systemClosed: logger.info(.launch, "launch.previousEnded", .token("phase", RunPhase.background.token))
        case .none: break
        }
    }
}

extension LogCategory {
    /// The launch of the app: how the run before it ended
    public static let launch = LogCategory("launch")
}
