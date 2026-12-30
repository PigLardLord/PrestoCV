import Foundation
import PrestoCVDomain
import PrestoCVWorkflowPorts
import TradeCVs
import TradeCoach

/// A coach that no build offers, for a factory whose test shows none.
struct NoCoach: CoachInterviewing {
    func isOffered() async -> Bool { false }
    func begin(
        words: @Sendable (Choice, DocumentLanguage) -> String?
    ) async throws(CoachSessionFailure) -> PendingCoachSession? { throw .unreadable }
    func begin(
        from start: CoachStart, language: DocumentLanguage, questions: DocumentLanguage
    ) -> PendingCoachSession {
        PendingCoachSession(language: language, questions: questions, leftIn: [:], market: nil,
                            seed: CVID(UUID()), form: nil,
                            session: CoachSession(script: .withoutForm(searchedFor: "", languages: ["en"])),
                            started: .distantPast, changed: .distantPast)
    }
    func changing(
        _ pending: PendingCoachSession, to start: CoachStart, language: DocumentLanguage, questions: DocumentLanguage
    ) -> PendingCoachSession { pending }
    func asking(_ pending: PendingCoachSession, in questions: DocumentLanguage) -> PendingCoachSession { pending }
    func applying(
        _ event: CoachSession.Event, to pending: PendingCoachSession
    ) throws(SessionRefusal) -> PendingCoachSession { pending }
    func keep(_ pending: PendingCoachSession) async throws(CoachSessionFailure) {}
    func cv(
        from result: CoachResult, of pending: PendingCoachSession, words: @Sendable (Choice) -> String?
    ) async throws(CoachDraftFailure) -> CV {
        throw CoachDraftFailure()
    }
    func cvStored(_ id: CVID, words: @Sendable (Choice, DocumentLanguage) -> String?) async {}
    func isLeftHalfway() async throws(CoachSessionFailure) -> Bool { false }
    func discard() async throws(CoachSessionFailure) {}
    func refreshLines(for language: DocumentLanguage, market: Market?) async -> Bool { false }
}

/// A search of the trades that has none, for the same factory.
struct NoTrades: TradeFinding {
    func find(_ words: String?) async -> TradesFound { .nothingToSearch }
    func trade(_ id: String) async -> TradeEntry? { nil }
    func readAgain() async {}
}
