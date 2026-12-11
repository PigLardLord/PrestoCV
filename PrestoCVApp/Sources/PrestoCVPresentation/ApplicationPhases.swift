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
    /// True only when the system says this launch is a prewarm, which it makes in the background before the person opens the
    /// app. On iOS that is the environment variable `ActivePrewarm` set to `1`; on macOS it is always false. The state at
    /// launch is no such signal: the app is not yet active while its `App` is made, in a normal launch too, so a kill
    /// between launch and the first activation must not read as the system's close.
    @MainActor var launchesInBackground: Bool { get }

    /// The state of the app now, read when the launch settles.
    @MainActor func current() -> ApplicationPhase

    /// Tells every change of phase, once per process, from now on. `change` runs on the main queue in the order the system
    /// delivers the changes, and does not hop to another task, so that no change can overtake another. A notification
    /// posted on the main thread runs its block before `post` returns, so a Mac's quit is told before the process ends.
    @MainActor func observe(_ change: @escaping @Sendable (ApplicationPhase) -> Void)
}

/// The system's sign that a launch is a prewarm (Apple, "Reducing your app's launch time"): iOS sets the environment variable
/// `ActivePrewarm` to `1` in a process it starts in the background before the person opens the app.
public enum PrewarmSignal {
    /// True when `environment` carries the prewarm signal.
    public static func isSet(in environment: [String: String]) -> Bool {
        environment["ActivePrewarm"] == "1"
    }
}
