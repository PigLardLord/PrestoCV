#if canImport(WebKit)   // Apple-only adapter support (R11): the whole file is platform-guarded

/// How long work that needs the main actor may take. WebKit reports to the app on the main actor, so time in which the
/// main actor could not run is not time the work was given (#942). The limit is waited for in short steps, each ending
/// back on the main actor: a standstill of any length counts as the one step it fell in, and work that never ends still
/// reaches its limit, because the steps go on.
public struct MainActorTimeLimit: Sendable {
    static let step: Duration = .milliseconds(500)

    let duration: Duration
    let clock: any Clock<Duration>

    public init(_ duration: Duration, clock: any Clock<Duration>) {
        self.duration = duration
        self.clock = clock
    }

    /// Returns once the limit is used up, and throws when its task is cancelled.
    @MainActor
    public func run() async throws {
        var left = duration
        while left > .zero {
            let step = min(left, Self.step)
            try await clock.sleep(for: step)
            left -= step
        }
    }
}
#endif
