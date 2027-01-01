import Observation
internal import PrestoCVDomain
import PrestoCVWorkflowPorts
internal import TradeCVs
internal import TradeCoach

/// Keeps the coach's session while the chat goes on: one write at a time, each after the one asked for before it, so
/// that the last answer is the one kept. The chat never waits for it.
@MainActor
@Observable
final class CoachSessionKeeper {
    /// Whether the last session could not be kept: closing the chat would lose the answers given since.
    private(set) var isNotKept = false

    @ObservationIgnored private let coach: any CoachInterviewing
    /// The writes asked for, each after the one before.
    @ObservationIgnored private var writes: Task<Void, Never>?

    init(coach: any CoachInterviewing) { self.coach = coach }

    func keep(_ session: PendingCoachSession) {
        write { [weak self, coach] in
            do {
                try await coach.keep(session)
                self?.isNotKept = false
            } catch {
                self?.isNotKept = true
            }
        }
    }

    /// The CV made of the session `id` may be stored: the session is then kept no longer. `words` are those of an
    /// option in a language.
    func cvStored(_ id: CVID, words: @escaping @Sendable (Choice, DocumentLanguage) -> String?) {
        write { [coach] in await coach.cvStored(id, words: words) }
    }

    /// Waits until every write asked for so far has ended, kept or not.
    func settled() async { await writes?.value }

    private func write(_ work: @escaping @MainActor () async -> Void) {
        let before = writes
        writes = Task {
            await before?.value
            await work()
        }
    }
}
