import DiagnosticEvents
import DiagnosticEventsFiles
import Observation
import PrestoCVPresentation

/// Holds the composition the app shows and can launch it again after a failure. A `Task` runs once and returns the same
/// value on every read, so the app keeps this instead: it owns the current launch, starts a new one only after a failure,
/// and runs one launch at a time, so that a double tap on retry makes one composition (R4, ADR 0008).
///
/// It also starts the run marker (#674, ADR 0043 section 7): before the launch's first await it reads how the run before
/// this one ended and marks this one, and it observes the app's phase once for the whole process, so that no change of
/// phase, and no quit, depends on a window or on the launch being done.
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
    private let launch: @Sendable (TraceSettlement) async -> CompositionState
    private let settlement = TraceSettlement()
    private let marker: RunMarkerKeeper
    private let phases: any ApplicationPhases
    /// How the run before this one ended, until a ready composition has logged it
    private var previousRun = PreviousRun.none
    /// True once the run before was told, or known to need no telling: it is told once per process
    private var previousRunTold = false

    /// - Parameters:
    ///   - marker: The run marker: the one writer of the run's last phase.
    ///   - phases: The app's phase, which the platform layer reads and observes.
    ///   - launch: Makes one composition. It gets the settlement shared by all launches of this holder, so that the
    ///     trace of a retry waits for the purge of the launch before it.
    public init(
        marker: RunMarkerKeeper, phases: any ApplicationPhases,
        launch: @escaping @Sendable (TraceSettlement) async -> CompositionState
    ) {
        self.marker = marker
        self.phases = phases
        self.launch = launch
    }

    /// Starts the first launch. Later calls change nothing.
    public func start() {
        guard !started else { return }
        started = true
        // Before the launch's first await, in this one step: nothing told between the read of the earlier run and the
        // observer can be missed, and what comes later is told in the order it happens.
        previousRun = marker.begin(isBackground: phases.launchesInBackground)
        let marker = marker
        phases.observe { [weak self] phase in
            guard let runPhase = phase.runPhase else { return }
            marker.told(runPhase)
            // An earlier run the locked device kept closed may be readable now: tell it once a composition is ready
            Task { @MainActor in self?.tellPreviousRun() }
        }
        run()
    }

    /// Starts a new launch when the last one failed and none runs. In any other phase it changes nothing.
    public func retry() {
        guard case .failed = phase else { return }
        run()
    }

    /// Tells how the run before ended through the ready composition's logger, once per process. A marker the device still keeps
    /// closed (before the first unlock) tells nothing yet: the earlier run is told by the first change of phase after it
    /// can be read, or at the next call.
    private func tellPreviousRun() {
        guard !previousRunTold, case .ready(let composition) = phase else { return }
        if let late = marker.takeLateRun(), late != .none { previousRun = late }
        if previousRun == .none && marker.isUnread { return }
        previousRun.report(to: composition.logger)
        previousRunTold = true
    }

    private func run() {
        phase = .launching
        let launch = launch, settlement = settlement
        Task {
            let state = await launch(settlement)
            // The app's real state is read when the launch settles, ready or failed, and always: a change told before
            // anything listened, or during the launch, is then not missed
            marker.settled(real: phases.current().runPhase)
            switch state {
            case .ready(let composition):
                phase = .ready(composition)
                tellPreviousRun()
            case .failed(let failure): phase = .failed(failure)
            }
        }
    }
}

extension ApplicationPhase {
    /// The phase the run marker keeps for this one; nil for `inactive`, which changes nothing.
    var runPhase: RunPhase? {
        switch self {
        case .active: .foreground
        case .background: .background
        case .terminating: .ended
        case .inactive: nil
        }
    }
}
