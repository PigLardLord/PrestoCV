import Testing
import TradeCVs
import TradeCoach

/// The answers a CV in another language needs written again (#968).
@Suite("Answers in words that belong to a language")
struct WordsOfALanguageTests {
    @Test("What the person said of their work is, not a name, a contact, a number or a tap")
    func words() throws {
        var session = CoachSession(nil)
        try session.walk { question in
            switch question.id {
            case .stillThere, .earlierJobs: .yes
            case .phone: .text("+39 333 1234567")
            case .email: .text("marta@example.com")
            default: plainReply(question)
            }
        }
        #expect(session.inWordsOfALanguage == [
            .roleForm, .jobTasks, .jobTools, .jobResult, .earlierJob(1, .role), .earlierJob(1, .tasks),
            .earlierJob(1, .result), .degree, .goals,
        ])
    }

    @Test("A pick is when it holds words of the person's own, and a skipped question is not")
    func picks() throws {
        var session = CoachSession(nil)
        try session.reach(.qualities, answering: .picks([.ownWords("Colpo d'occhio")])) { _ in nil }
        #expect(session.inWordsOfALanguage == [.qualities])
    }
}
