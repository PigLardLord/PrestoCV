import Testing
import CVRenderingTestSupport

/// The bound on a native renderer's page-break sweep (#557): the work runs a few items at a time and the sweep reads
/// as a loop over the items one at a time would, with the same results and the same error.
@MainActor
@Suite("Bounded concurrency runs items a few at a time (#557)")
struct BoundedConcurrencyTests {
    /// Counts the items running, and the most that ran at once.
    @MainActor
    final class Gauge {
        private(set) var running = 0, most = 0, started: [Int] = []

        func run<Value>(_ item: Int, _ value: Value) async -> Value {
            started.append(item)
            running += 1
            most = max(most, running)
            // Lets the other started items reach their own start before this one ends.
            for _ in 0..<(item % 3 + 1) { await Task.yield() }
            running -= 1
            return value
        }
    }

    struct Failure: Error, Equatable { let item: Int }

    @Test("the results come back in the items' order")
    func resultsInOrder() async throws {
        let gauge = Gauge()
        let results = try await BoundedConcurrency.map(Array(0..<20), width: 4) { item in
            await gauge.run(item, item * 10)
        }
        #expect(results == (0..<20).map { $0 * 10 })
    }

    @Test("never more than the width run at once, and the width is reached", arguments: [1, 2, 4, 6])
    func bounded(width: Int) async throws {
        let gauge = Gauge()
        _ = try await BoundedConcurrency.map(Array(0..<20), width: width) { item in await gauge.run(item, item) }
        #expect(gauge.most == width)
        #expect(gauge.running == 0)
    }

    @Test("the items start in their order")
    func startOrder() async throws {
        let gauge = Gauge()
        _ = try await BoundedConcurrency.map(Array(0..<20), width: 4) { item in await gauge.run(item, item) }
        #expect(gauge.started == Array(0..<20))
    }

    @Test("a width of one runs the items one after another")
    func sequential() async throws {
        let gauge = Gauge()
        let results = try await BoundedConcurrency.map(Array(0..<8), width: 1) { item in await gauge.run(item, item) }
        #expect(results == Array(0..<8))
        #expect(gauge.most == 1)
        #expect(gauge.started == Array(0..<8))
    }

    @Test("a width above the item count runs them all at once")
    func widerThanItems() async throws {
        let gauge = Gauge()
        let results = try await BoundedConcurrency.map([7, 8, 9], width: 10) { item in await gauge.run(item, item) }
        #expect(results == [7, 8, 9])
        #expect(gauge.most == 3)
    }

    @Test("no items give no results")
    func empty() async throws {
        let results = try await BoundedConcurrency.map([Int](), width: 4) { (item: Int) -> Int in item }
        #expect(results.isEmpty)
    }

    @Test("after a failure no further item starts, and the started ones end")
    func stopsStarting() async {
        let gauge = Gauge()
        await #expect(throws: Failure(item: 2)) {
            _ = try await BoundedConcurrency.map(Array(0..<20), width: 4) { item in
                let value = await gauge.run(item, item)
                if item == 2 { throw Failure(item: item) }
                return value
            }
        }
        #expect(gauge.started.count < 20)
        #expect(gauge.running == 0)
    }

    /// Items that log their start and their failure, so a test sees whether an item started after one failed. With a
    /// handover, item 0 waits for item 1 to start, then lets item 1 fail before it ends itself.
    @MainActor
    final class LoggedItems {
        private(set) var log: [String] = []
        private let failing: Int, handover: Bool
        private var first: CheckedContinuation<Void, Never>?, second: CheckedContinuation<Void, Never>?
        /// Set once the sweep is cancelled: from then on no item waits.
        private var lettingGo = false

        init(failing: Int, handover: Bool = false) {
            self.failing = failing
            self.handover = handover
        }

        func run(_ item: Int) async throws -> Int {
            log.append("start \(item)")
            if handover, item == 0 {
                if second == nil { await wait { first = $0 } }
                // Resuming item 1 only enqueues it on the main actor, ahead of anything this item's end leads to: the
                // sweep can take a result only after item 1 has failed.
                let next = second
                second = nil
                next?.resume()
            }
            if handover, item == 1 {
                await wait { gate in
                    second = gate
                    let previous = first
                    first = nil
                    previous?.resume()
                }
            }
            if item == failing {
                log.append("fail \(item)")
                throw Failure(item: item)
            }
            return item
        }

        /// A sweep that never lets an item go on is cancelled at the test's time limit, and that ends every wait, also
        /// one that begins after the cancel.
        private func wait(_ hold: (CheckedContinuation<Void, Never>) -> Void) async {
            await withTaskCancellationHandler {
                await withCheckedContinuation { gate in
                    if lettingGo || Task.isCancelled { return gate.resume() }
                    hold(gate)
                }
            } onCancel: {
                Task { @MainActor in self.letGo() }
            }
        }

        /// Each gate is taken before it is resumed, on the main actor: it resumes once.
        private func letGo() {
            lettingGo = true
            let gates = [first, second].compactMap { $0 }
            first = nil
            second = nil
            for gate in gates { gate.resume() }
        }
    }

    @Test("a failure stops the items that wait for their turn on the main actor")
    func stopsWaitingItems() async {
        // The first four items are enqueued before any of them runs: item 0 fails before items 1 to 3 get their turn.
        let items = LoggedItems(failing: 0)
        await #expect(throws: Failure(item: 0)) {
            _ = try await BoundedConcurrency.map(Array(0..<8), width: 4) { item in try await items.run(item) }
        }
        #expect(items.log == ["start 0", "fail 0"])
    }

    @Test("no item starts once one has failed, even while a success waits to be taken", .timeLimit(.minutes(1)))
    func stopsBeforeTakingSuccess() async {
        // Item 1 fails before item 0 ends, and the sweep takes its first result, most often item 0's success, only
        // after that: it must not start item 2.
        let items = LoggedItems(failing: 1, handover: true)
        await #expect(throws: Failure(item: 1)) {
            _ = try await BoundedConcurrency.map(Array(0..<4), width: 2) { item in try await items.run(item) }
        }
        #expect(items.log == ["start 0", "start 1", "fail 1"])
    }

    /// Counts the items that sleep, and tells the test once a given number of them have started.
    @MainActor
    final class Sleepers {
        private(set) var started = 0, running = 0
        private var waiting: (count: Int, continuation: CheckedContinuation<Void, Never>)?

        /// Returns once `count` items have started, or once the test is cancelled at its time limit: a sweep that never
        /// starts them then fails the test instead of leaving it suspended.
        func whenStarted(_ count: Int) async {
            if started >= count || Task.isCancelled { return }
            await withTaskCancellationHandler {
                await withCheckedContinuation { waiting = (count, $0) }
            } onCancel: {
                Task { @MainActor in self.stopWaiting() }
            }
        }

        func sleep(_ item: Int) async throws -> Int {
            started += 1
            running += 1
            defer { running -= 1 }
            if let waiting, started >= waiting.count { stopWaiting() }
            try await Task.sleep(for: .seconds(10))
            return item
        }

        /// Both ways out of the wait run here, on the main actor: the continuation resumes once.
        private func stopWaiting() {
            guard let waiting else { return }
            self.waiting = nil
            waiting.continuation.resume()
        }
    }

    @Test("cancelling the sweep stops every item that runs at once", .timeLimit(.minutes(1)))
    func cancellation() async throws {
        let sleepers = Sleepers()
        let sweep = Task { @MainActor in
            try await BoundedConcurrency.map(Array(0..<8), width: 4) { item in try await sleepers.sleep(item) }
        }
        await sleepers.whenStarted(4)
        let cancelled = ContinuousClock.now
        sweep.cancel()
        try #require(sleepers.started >= 4, "four items run before the cancel")
        await #expect(throws: CancellationError.self) { try await sweep.value }
        // An item left running would sleep its 10 s to the end before the sweep could return.
        #expect(cancelled.duration(to: .now) < .seconds(5))
        #expect(sleepers.started == 4)
        #expect(sleepers.running == 0)
    }

    @Test("the first failed item in order gives the error, not the first to fail in time")
    func firstInOrder() async {
        // Item 1 fails after item 3: a loop one at a time would stop at item 1.
        await #expect(throws: Failure(item: 1)) {
            _ = try await BoundedConcurrency.map(Array(0..<4), width: 4) { item in
                if item == 1 { for _ in 0..<20 { await Task.yield() } }
                if item == 1 || item == 3 { throw Failure(item: item) }
                return item
            }
        }
    }
}
