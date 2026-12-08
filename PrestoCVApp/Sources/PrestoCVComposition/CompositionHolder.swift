import Observation

/// Holds the composition the app shows and can launch it again after a failure. A `Task` runs once and returns the same
/// value on every read, so the app keeps this instead: it owns the current launch, starts a new one only after a failure,
/// and runs one launch at a time, so that a double tap on retry makes one composition (R4, ADR 0008).
@MainActor
@Observable
public final class CompositionHolder {
    /// Where the app's composition stands
    public enum Phase {
        case launching
        case ready(Composition)
        case failed(CompositionFailure)
    }

    public private(set) var phase = Phase.launching

    private var started = false
    /// Whether the app is in the foreground, as far as the holder was told: a composition that becomes ready after the app
    /// moved to the background is told so, since its run's mark was made only when it was ready (`RunMarker`).
    private var inForeground = true
    /// Applies the phase changes to the ready composition, in order.
    private var sequencer: PhaseSequencer?
    private let launch: @Sendable (TraceSettlement) async -> CompositionState
    private let settlement = TraceSettlement()

    /// - Parameter launch: Makes one composition. It gets the settlement shared by all launches of this holder, so that the
    ///   trace of a retry waits for the purge of the launch before it.
    public init(launch: @escaping @Sendable (TraceSettlement) async -> CompositionState) {
        self.launch = launch
    }

    /// Starts the first launch. Later calls change nothing.
    public func start() {
        guard !started else { return }
        started = true
        run()
    }

    /// Starts a new launch when the last one failed and none runs. In any other phase it changes nothing.
    public func retry() {
        guard case .failed = phase else { return }
        run()
    }

    /// The app came back to the foreground (the aggregate phase of all its scenes).
    public func appBecameActive() {
        inForeground = true
        settlement.setInForeground(true)
        sequencer?.send(isActive: true)
    }

    /// The app moved to the background: its run ends cleanly, so the system ending it later is no crash.
    public func appMovedToBackground() {
        inForeground = false
        settlement.setInForeground(false)
        sequencer?.send(isActive: false)
    }

    /// The process ends, as macOS says when the app quits.
    public func appEnds() {
        inForeground = false
        settlement.setInForeground(false)
        guard case .ready(let composition) = phase else { return }
        composition.appEnds()
    }

    /// Returns once every change of phase told so far has been applied to the composition.
    func phasesApplied() async {
        await sequencer?.settled()
    }

    private func run() {
        phase = .launching
        sequencer = nil
        let launch = launch, settlement = settlement
        Task {
            switch await launch(settlement) {
            case .ready(let composition):
                // The changes of phase from now on go to the composition in order. A launch that began in the background,
                // or an app that moved there while it launched, is told so first: its run is marked once it is ready.
                let sequencer = PhaseSequencer { isActive in
                    if isActive { await composition.appBecameActive() } else { await composition.appMovedToBackground() }
                }
                self.sequencer = sequencer
                if !inForeground { sequencer.send(isActive: false) }
                phase = .ready(composition)
            case .failed(let failure): phase = .failed(failure)
            }
        }
    }
}
