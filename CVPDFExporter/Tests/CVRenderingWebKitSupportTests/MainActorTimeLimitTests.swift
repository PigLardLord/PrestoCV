#if canImport(WebKit)   // Apple platforms only (R11)
import Testing
import Synchronization
@testable import CVRenderingWebKitSupport
import CVRenderingNativeTestSupport

/// The clock of a main actor that stood still for longer than any limit: the first sleep is over when the main actor
/// runs again, and no later one ends before its task is cancelled.
final class StandstillClock: Clock {
    typealias Instant = ContinuousClock.Instant
    private let base = ContinuousClock.now
    private let asked = Mutex(false)
    var now: Instant { base }
    var minimumResolution: Duration { .zero }
    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        let isFirst = asked.withLock { asked in defer { asked = true }; return !asked }
        if !isFirst { try await ContinuousClock().sleep(for: unreachedTimeout) }
    }
}

@MainActor
@Suite("#942 · a limit that counts the time the main actor could run")
struct MainActorTimeLimitTests {
    @Test("a standstill uses up one short step of the limit, not the whole of it")
    func standstill() async throws {
        let clock = InstantClock()
        try await MainActorTimeLimit(.seconds(30), clock: clock).run()
        #expect(clock.slept.max() == .milliseconds(500))
    }

    @Test("the steps add up to the limit, so work that never ends reaches it", arguments: [
        Duration.seconds(30), .milliseconds(1_200), .milliseconds(300),
    ])
    func wholeLimit(duration: Duration) async throws {
        let clock = InstantClock()
        try await MainActorTimeLimit(duration, clock: clock).run()
        #expect(clock.slept.reduce(.zero, +) == duration)
    }

    @Test("a limit whose task is cancelled ends in the cancellation")
    func cancelled() async {
        let task = Task { try await MainActorTimeLimit(.seconds(30), clock: InstantClock()).run() }
        task.cancel()
        let result = await task.result
        #expect(throws: CancellationError.self) { try result.get() }
    }
}
#endif
