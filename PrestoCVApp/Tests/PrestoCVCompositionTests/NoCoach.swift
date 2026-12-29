import Foundation
import PrestoCVDomain
import PrestoCVWorkflowPorts
import TradeCVs
import TradeCoach

/// A coach that no build offers, for a factory whose test shows none.
struct NoCoach: CoachInterviewing {
    func isOffered() async -> Bool { false }
    func begin() async throws(CoachSessionFailure) -> PendingCoachSession { throw .unreadable }
    func startAgain() -> PendingCoachSession {
        PendingCoachSession(market: .italy, seed: CVID(UUID()), form: nil,
                            session: CoachSession(script: .withoutForm(searchedFor: "")),
                            started: .distantPast, changed: .distantPast)
    }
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
