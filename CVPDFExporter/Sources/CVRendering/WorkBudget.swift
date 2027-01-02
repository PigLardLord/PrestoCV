/// The characters and places a check of a PDF's text may look at before it gives up, whatever the texts are. A check that
/// gives up, or whose task is cancelled, has found nothing out: it reports the texts it was looking for, so it fails closed.
struct WorkBudget {
    private(set) var isExhausted = false
    private let limit: Int
    private var work = 0, nextLook = 0

    init(_ limit: Int) { self.limit = limit }

    /// Counts work, and gives up when there is too much of it or the task is cancelled.
    mutating func spend(_ amount: Int) {
        work += amount
        if work > limit { isExhausted = true }
        if work >= nextLook {
            nextLook = work + 10_000
            if Task.isCancelled { isExhausted = true }
        }
    }
}
