/// Work on many items with a bound on how much runs at once (#557): a native renderer's page-break sweep prints
/// dozens of documents, and each print spends most of its time waiting for the web content process, so a few prints
/// can wait together.
public enum BoundedConcurrency {
    /// Runs `work` on every item, at most `width` at a time and started in the items' order, and returns the results in
    /// that order. When items fail, no further item starts, the started ones end, and the error of the first failed
    /// item in order is thrown: the error a loop over the items one at a time would throw.
    @MainActor
    public static func map<Item: Sendable, Value: Sendable>(
        _ items: [Item], width: Int, _ work: @escaping @MainActor @Sendable (Item) async throws -> Value
    ) async throws -> [Value] {
        precondition(width >= 1, "at least one item runs at a time")
        var outcomes: [Int: Result<Value, any Error>] = [:], failed = false
        await withTaskGroup(of: (Int, Result<Value, any Error>).self) { group in
            for (index, item) in items.enumerated() {
                if index >= width, let finished = await group.next() {
                    outcomes[finished.0] = finished.1
                    if case .failure = finished.1 { failed = true }
                }
                if failed { break }
                // A main-actor child task of a generic group crashes the compiler's region checker; the item's own
                // task runs on the main actor instead, enqueued in the items' order, and the child waits for it.
                let call = Task { @MainActor in try await work(item) }
                group.addTask {
                    await withTaskCancellationHandler { (index, await call.result) } onCancel: { call.cancel() }
                }
            }
            for await (index, outcome) in group { outcomes[index] = outcome }
        }
        // The items that never started come after a failed one, so the first failure in order is met before them.
        return try items.indices.map { index in
            guard let outcome = outcomes[index] else { preconditionFailure("an item that never started follows a failed one") }
            return try outcome.get()
        }
    }
}
