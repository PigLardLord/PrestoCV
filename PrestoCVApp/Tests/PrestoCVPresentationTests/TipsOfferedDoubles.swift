import Synchronization
import PrestoCVWorkflowPorts

/// The tips port with a fixed answer. It counts the questions it got, and holds the answer while its gate is closed, so
/// that a test decides when the store answers.
final class TipsOfferedFake: TipsOffered {
    private let onSale: Bool
    private let questions = Mutex(0)
    /// Holds the answer of `isOnSale()` while closed.
    let answer = Gate()

    init(onSale: Bool = true) {
        self.onSale = onSale
    }

    var asked: Int { questions.withLock { $0 } }

    func isOnSale() async -> Bool {
        questions.withLock { $0 += 1 }
        await answer.pass()
        // A cancelled ask answers no, as StoreKit does when it throws.
        return Task.isCancelled ? false : onSale
    }
}
