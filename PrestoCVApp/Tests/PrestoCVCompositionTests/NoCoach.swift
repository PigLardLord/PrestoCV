import Foundation
import PrestoCVDomain
import PrestoCVWorkflowPorts
import TradeCVs
import TradeCoach

/// A coach that no build offers, for a factory whose test shows none.
struct NoCoach: CoachInterviewing {
    func isOffered() async -> Bool { false }
    func begin() async throws(CoachSessionFailure) -> PendingCoachSession { throw .unreadable }
    func begin(from start: CoachStart) -> PendingCoachSession {
        PendingCoachSession(market: .italy, seed: CVID(UUID()), form: nil,
                            session: CoachSession(script: .withoutForm(searchedFor: "")),
                            started: .distantPast, changed: .distantPast)
    }
    func changing(_ pending: PendingCoachSession, to start: CoachStart) -> PendingCoachSession { pending }
    func applying(
        _ event: CoachSession.Event, to pending: PendingCoachSession
    ) throws(SessionRefusal) -> PendingCoachSession { pending }
    func keep(_ pending: PendingCoachSession) async throws(CoachSessionFailure) {}
    func cv(from result: CoachResult, of pending: PendingCoachSession) async throws(CoachDraftFailure) -> CV {
        throw CoachDraftFailure()
    }
    func cvStored(_ id: CVID) async {}
    func isLeftHalfway() async throws(CoachSessionFailure) -> Bool { false }
    func discard() async throws(CoachSessionFailure) {}
}

/// A search of the trades that has none, for the same factory.
struct NoTrades: TradeFinding {
    func find(_ words: String?) async -> TradesFound { .nothingToSearch }
}
