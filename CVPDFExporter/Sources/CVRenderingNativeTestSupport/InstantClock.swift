#if canImport(WebKit)   // Apple platforms only (R11)
import Synchronization

/// A clock on which every sleep ends at once: the test reads what was slept.
public final class InstantClock: Clock {
    private let start = ContinuousClock.now
    private let sleeps = Mutex<[Duration]>([])

    public init() {}

    public var slept: [Duration] { sleeps.withLock { $0 } }
    public var now: ContinuousClock.Instant { start }
    public var minimumResolution: Duration { .zero }

    public func sleep(until deadline: ContinuousClock.Instant, tolerance: Duration?) async throws {
        try Task.checkCancellation()
        sleeps.withLock { $0.append(start.duration(to: deadline)) }
    }
}
#endif
