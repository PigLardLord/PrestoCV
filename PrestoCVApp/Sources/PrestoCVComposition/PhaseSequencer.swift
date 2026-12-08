/// Applies the changes of the app's phase one after another, in the order they were sent. Each change is a file write or
/// removal (the run's mark), done off the main actor, so two tasks started one per change could end in either order: a
/// move to the background that ends after the return to the foreground would leave the mark the app removed, or remove
/// the one it made. One task takes the changes in turn, so the last change sent is the last applied.
final class PhaseSequencer: Sendable {
    private enum Item: Sendable {
        case phase(isActive: Bool)
        case barrier(CheckedContinuation<Void, Never>)
    }

    private let feed: AsyncStream<Item>.Continuation

    /// - Parameter apply: What a change does. It runs on one task, never twice at once.
    init(apply: @escaping @Sendable (_ isActive: Bool) async -> Void) {
        let (items, feed) = AsyncStream.makeStream(of: Item.self)
        self.feed = feed
        Task {
            for await item in items {
                switch item {
                case .phase(let isActive): await apply(isActive)
                case .barrier(let waiting): waiting.resume()
                }
            }
        }
    }

    deinit {
        feed.finish()
    }

    /// Queues a change: the app is in the foreground (`true`) or has moved to the background.
    func send(isActive: Bool) {
        feed.yield(.phase(isActive: isActive))
    }

    /// Returns once every change sent before this call has been applied.
    @concurrent func settled() async {
        await withCheckedContinuation { feed.yield(.barrier($0)) }
    }
}
