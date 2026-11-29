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

    @Test("cancelling the sweep cancels the items that run", .timeLimit(.minutes(1)))
    func cancellation() async {
        let sweep = Task { @MainActor in
            try await BoundedConcurrency.map(Array(0..<8), width: 4) { (item: Int) -> Int in
                // Without the cancellation the sleeps end and the sweep returns its items: the check then fails.
                try await Task.sleep(for: .seconds(10))
                return item
            }
        }
        sweep.cancel()
        await #expect(throws: CancellationError.self) { try await sweep.value }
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
