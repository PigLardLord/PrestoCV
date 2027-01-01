import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Testing
import TradeCoach

/// An email address or a phone number with a mistake in it (#1043): the chat says so at its question, as it does for a
/// year, where the CV would leave it out without a word.
@MainActor
@Suite("The contacts in the coach")
struct CoachContactTests {
    private let coach = CoachFake()

    @Test("a contact the CV would refuse keeps the words written and says why, until they change", arguments: [
        ("coach.question.email", "marta@example", CoachProblem.notAnEmail, "marta@example.com"),
        ("coach.question.phone", "340 7654321 after six", .notAPhone, "340 7654321"),
    ])
    func refused(question: String, wrong: String, problem: CoachProblem, right: String) async {
        let chat = coach.chat()
        await chat.loadToTheQuestions()
        chat.skip(to: question)
        let answered = chat.turns.count

        chat.write(wrong)
        #expect(chat.problem == problem)
        #expect(chat.text == wrong)
        #expect(chat.question?.key == question && chat.turns.count == answered)

        chat.text = right
        #expect(chat.problem == nil)
        chat.sendText()
        #expect(chat.problem == nil)
        #expect(chat.turns.last?.reply == .texts([.words(right)]))
    }

    @Test("a contact the CV would refuse can still be skipped")
    func skipped() async {
        let chat = coach.chat()
        await chat.loadToTheQuestions()
        chat.skip(to: "coach.question.email")
        chat.write("marta@example")
        chat.skip()
        #expect(chat.problem == nil && chat.turns.last?.reply == .skipped)
    }

    @Test("a chat kept with an address the CV refuses asks for it again, with the old words in the field")
    func resumed() async throws {
        var pending = CoachFake.session(over: nil)
        while case .asking(let question, _, _) = pending.session.state {
            let answers: [QuestionID: String] = [.name: "Marta Galli", .email: "marta@example"]
            try pending.session.handle(
                answers[question.id].map { .answer(.text($0)) } ?? .skip, thisYear: CoachFake.thisYear)
        }
        let kept = pending.askingRefusedContactsAgain(thisYear: CoachFake.thisYear)
        coach.kept.withLock { $0 = kept }

        let chat = coach.chat()
        await chat.load()

        #expect(chat.question?.key == "coach.question.email")
        #expect(chat.text == "marta@example")
        #expect(chat.canSendText && chat.problem == nil)
    }
}
