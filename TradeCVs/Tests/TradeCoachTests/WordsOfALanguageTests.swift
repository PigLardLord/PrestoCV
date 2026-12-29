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
        #expect(Set(session.wordsOfALanguage.keys) == [
            .roleForm, .jobTasks, .jobTools, .jobResult, .earlierJob(1, .role), .earlierJob(1, .tasks),
            .earlierJob(1, .result), .degree, .goals,
        ])
    }

    @Test("Of a pick only the words of the person's own are, and a skipped question has none")
    func picks() throws {
        var session = CoachSession(nil)
        try session.reach(.qualities, answering: .picks([
            .ownWords("Colpo d'occhio"), .option(.quality("precision"), label: "Precisione"), .ownWords("Pazienza"),
        ])) { _ in nil }
        #expect(session.wordsOfALanguage == [.qualities: ["Colpo d'occhio", "Pazienza"]])
    }
}
