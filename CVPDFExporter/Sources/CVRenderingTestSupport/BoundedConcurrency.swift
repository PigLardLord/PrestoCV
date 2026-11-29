/// Work on many items with a bound on how much runs at once (#557): a native renderer's page-break sweep prints
/// dozens of documents, and each print spends most of its time waiting for the web content process, so a few prints
/// can wait together.
public enum BoundedConcurrency {
    /// Runs `work` on every item, at most `width` at a time and started in the items' order, and returns the results in
    /// that order. Once an item fails, no further item starts, the started ones end, and the error of the first failed
    /// item in order is thrown: the error a loop over the items one at a time would throw.
    @MainActor
    public static func map<Item: Sendable, Value: Sendable>(
        _ items: [Item], width: Int, _ work: @escaping @MainActor @Sendable (Item) async throws -> Value
    ) async throws -> [Value] {
        precondition(width >= 1, "at least one item runs at a time")
        var outcomes: [Int: Result<Value, any Error>] = [:]
        // A failure is recorded where it happens, not when the group hands its result over: a success handed over
        // first must not start another item, and neither may an item already waiting for its turn on the main actor.
        let failures = Failures()
        await withTaskGroup(of: (Int, Result<Value, any Error>).self) { group in
            for (index, item) in items.enumerated() {
                if index >= width, let finished = await group.next() { outcomes[finished.0] = finished.1 }
                if failures.firstFailed != nil { break }
                // A main-actor child task of a generic group crashes the compiler's region checker; the item's own
                // task runs on the main actor instead, enqueued in the items' order, and the child waits for it.
                let call = Task { @MainActor () async throws -> Value in
                    if failures.failed(before: index) { throw Skipped() }
                    do { return try await work(item) } catch {
                        failures.record(index)
                        throw error
                    }
                }
                group.addTask {
                    await withTaskCancellationHandler { (index, await call.result) } onCancel: { call.cancel() }
                }
            }
            for await (index, outcome) in group { outcomes[index] = outcome }
        }
        // An item that did not start, never added or skipped on its turn, comes after a failed one: the first failure
        // in order is met before it.
        return try items.indices.map { index in
            switch outcomes[index] {
            case .success(let value)?: return value
            case .failure(let error)? where !(error is Skipped): throw error
            default: preconditionFailure("an item that did not start follows a failed one")
            }
        }
    }

    /// The failed items of one run, on the main actor, where every item starts.
    @MainActor
    private final class Failures {
        private(set) var firstFailed: Int?

        func record(_ index: Int) { firstFailed = min(firstFailed ?? index, index) }

        /// Whether an item before this one failed: a loop over the items one at a time would have stopped there.
        func failed(before index: Int) -> Bool { firstFailed.map { $0 < index } ?? false }
    }

    /// The outcome of an item that did not start because an item before it failed.
    private struct Skipped: Error {}
}
