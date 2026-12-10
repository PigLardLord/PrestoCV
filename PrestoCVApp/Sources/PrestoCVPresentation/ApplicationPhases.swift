/// Where the app stands in the system's life of it: in use, away, or quitting. `inactive` is the moment between (a call,
/// the Control Centre, the app switcher on its way) and tells nothing about how the run ends.
public enum ApplicationPhase: Sendable, Equatable {
    case active
    case inactive
    case background
    /// The process is about to end, as a Mac's Cmd-Q makes it
    case terminating
}

/// What the app's platform layer says about the app's phase: the state it is in now, and each change as it happens (#674).
/// The composition keeps the run marker from it, so the person never sees it.
public protocol ApplicationPhases: Sendable {
    /// The state of the app now. A launch the system made in the background reads `background`.
    @MainActor func current() -> ApplicationPhase

    /// Tells every change of phase, once per process, from now on. `change` runs on the main queue in the order the system
    /// delivers the changes, and does not hop to another task, so that no change can overtake another.
    @MainActor func observe(_ change: @escaping @Sendable (ApplicationPhase) -> Void)
}
