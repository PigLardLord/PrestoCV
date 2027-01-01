import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Testing
import TradeCVs
import TradeCoach

/// What the person wrote in the coach's field and did not send (#1042): it is kept with its question, comes back in the
/// field of that question alone, and is never an answer.
@MainActor
@Suite("The coach's text not sent")
struct CoachUnsentTextTests {
    private let coach = CoachFake()
    private let pause = Duration.seconds(1)

    private func open() async -> CoachChatViewModel {
        let chat = coach.chat()
        await chat.loadToTheQuestions()
        return chat
    }

    /// The chat closed and opened again, as from what the store kept.
    private func reopened(_ chat: CoachChatViewModel) async -> CoachChatViewModel {
        chat.closed()
        await chat.settled()
        let next = coach.chat()
        await next.load()
        return next
    }

    /// The texts of the session kept last, by question, or the words added to one; nil when no session is kept.
    private var kept: [QuestionID: String]? {
        coach.kept.withLock { $0?.unsent.mapValues { $0.field?.text ?? $0.added.map(\.text).joined(separator: "+") } }
    }
    private var writes: Int { coach.saved.withLock { $0.count } }

    /// Lets the pause after the last key pass.
    private func passThePause() async {
        await waitUntil("the pause") { coach.clock.sleeping > 0 }
        coach.clock.advance(by: pause)
    }

    @Test("a text typed and not sent is back in the field of its question once the chat was closed")
    func closed() async throws {
        let chat = await open()
        chat.write("Marta Galli")
        chat.text = "Cuoca di"

        let next = await reopened(chat)

        #expect(next.text == "Cuoca di")
        #expect(next.question == chat.question)
        #expect(next.turns.count == 1, "It is no answer")
        #expect(kept == [.roleForm: "Cuoca di"])
        #expect(coach.kept.withLock { $0?.session.answer(for: .roleForm) } == nil)
    }

    @Test("with no answer sent, a text typed alone is enough to go on from")
    func noAnswer() async throws {
        let chat = await open()
        chat.text = "Marta Gal"

        let next = await reopened(chat)

        #expect(next.status == .asking)
        #expect(next.text == "Marta Gal")
        #expect(next.turns.isEmpty)
    }

    @Test("an app that leaves the front keeps the text at once")
    func background() async throws {
        let chat = await open()
        chat.text = "Marta Gal"
        chat.sceneChanged(isActive: false)
        await chat.settled()
        #expect(kept == [.name: "Marta Gal"])
    }

    @Test("while the person types, the text is kept once, a pause after the last key")
    func typing() async throws {
        let chat = await open()
        for text in ["M", "Ma", "Mar"] { chat.text = text }
        await settle()
        #expect(writes == 0, "Not at each key")

        await passThePause()

        await waitUntil("the write") { writes == 1 }
        #expect(kept == [.name: "Mar"])
        chat.sceneChanged(isActive: false)
        await chat.settled()
        #expect(writes == 1, "Nothing changed since")
    }

    @Test("each key starts the pause again")
    func eachKey() async throws {
        let chat = await open()
        chat.text = "M"
        await waitUntil("the pause") { coach.clock.sleeping == 1 }
        coach.clock.advance(by: .milliseconds(600))
        chat.text = "Ma"
        await settle()
        await waitUntil("the new pause") { coach.clock.sleeping == 1 }
        coach.clock.advance(by: .milliseconds(600))
        await settle()
        #expect(writes == 0)
        coach.clock.advance(by: .milliseconds(400))
        await waitUntil("the write") { writes == 1 }
        #expect(kept == [.name: "Ma"])
    }

    @Test("a text sent or skipped is kept no longer", arguments: [true, false])
    func sentOrSkipped(isSent: Bool) async throws {
        let chat = await open()
        chat.text = "Marta Gal"
        chat.sceneChanged(isActive: false)
        if isSent { chat.sendText() } else { chat.skip() }
        await chat.settled()
        #expect(kept == [:])

        let next = await reopened(chat)

        #expect(next.text.isEmpty)
        #expect(next.question == chat.question)
    }

    @Test("a text emptied leaves nothing to go on from, when nothing was answered")
    func emptied() async throws {
        let chat = await open()
        chat.text = "Marta Gal"
        chat.sceneChanged(isActive: false)
        await chat.settled()
        #expect(kept != nil)
        chat.text = "  "

        chat.closed()
        await chat.settled()

        #expect(kept == nil)
        #expect(!chat.isNotKept)
    }

    @Test("a text taken up again and emptied does not come back, with an answer given and with none",
          arguments: [true, false])
    func emptiedLater(isAnswered: Bool) async throws {
        let chat = await open()
        if isAnswered { chat.write("Marta Galli") }
        chat.text = "Gal"
        let next = await reopened(chat)
        next.text = ""
        next.closed()
        await next.settled()
        #expect(kept == (isAnswered ? [:] : nil))
    }

    @Test("what the field starts from is not the person's text, and is not kept")
    func startingWords() async throws {
        let chat = coach.chat()
        coach.kept.withLock { kept in
            var session = CoachFake.session(
                over: .withoutForm(searchedFor: "Giostraia", languages: CoachFake.languages))
            try? session.session.handle(.answer(.text("Marta Galli")), thisYear: CoachFake.thisYear)
            kept = session
        }
        await chat.load()
        #expect(chat.text == "Giostraia")
        chat.closed()
        await chat.settled()
        #expect(writes == 0)
    }

    @Test("an answer being changed is open again with its new words, and the other half-written text waits for its own")
    func whileChanging() async throws {
        let chat = await open()
        chat.write("Marta Galli")
        chat.text = "Cuoca di"
        try chat.change("coach.question.name")
        chat.text = "Marta Gallini"

        let next = await reopened(chat)

        #expect(next.isChanging)
        #expect(next.question?.key == "coach.question.name")
        #expect(next.text == "Marta Gallini")
        #expect(next.reply(to: "coach.question.name") == .texts([.words("Marta Galli")]), "The answer is as it was")
        next.cancelChange()
        #expect(next.text == "Cuoca di")
        next.closed()
        await next.settled()
        #expect(kept == [.roleForm: "Cuoca di"])
    }

    @Test("an answer opened and not touched leaves nothing unsent")
    func changeNotTouched() async throws {
        let chat = await open()
        chat.write("Marta Galli")
        await chat.settled()
        try chat.change("coach.question.name")
        chat.closed()
        await chat.settled()
        #expect(writes == 1)
        #expect(kept == [:])
    }

    @Test("a text left in the language the CV had keeps it, so that it is marked when it is sent")
    func language() async throws {
        let italian = try #require(DocumentLanguage("it"))
        var session = CoachFake.session(over: nil)
        try session.session.handle(.answer(.text("Marta Galli")), thisYear: CoachFake.thisYear)
        session.unsent = [.roleForm: Unsent(field: UnsentText(text: "Giostraia", leftIn: italian))]
        coach.kept.withLock { $0 = session }
        let chat = coach.chat()
        await chat.load()
        #expect(chat.text == "Giostraia")
        chat.text = "Giostraia "
        chat.sceneChanged(isActive: false)
        await chat.settled()
        #expect(coach.kept.withLock { $0?.unsent[.roleForm]?.field?.leftIn } == italian)

        chat.sendText()

        #expect(chat.turns.last?.leftIn?.tag == "it")
    }

    @Test("words written beside the choices of a question are kept too")
    func besideChoices() async throws {
        let chat = await open()
        chat.write("Marta Galli")
        chat.skip(to: "coach.question.qualities")
        chat.text = "Pazien"

        let next = await reopened(chat)

        #expect(next.question?.key == "coach.question.qualities")
        #expect(next.text == "Pazien")
        let chosen = next.picks.filter(\.isChosen)
        #expect(chosen.isEmpty)
    }

    /// A chat at the qualities, a multiple pick, with the name answered.
    private func atTheQualities() async -> CoachChatViewModel {
        let chat = await open()
        chat.write("Marta Galli")
        chat.skip(to: "coach.question.qualities")
        return chat
    }

    private func chosen(in chat: CoachChatViewModel) -> [CoachText] { chat.picks.filter(\.isChosen).map(\.text) }

    @Test("words added to the choices of a question and not sent are added again, and sent with them")
    func addedWords() async throws {
        let chat = await atTheQualities()
        chat.write("Paziente")
        chat.write("Curiosa")
        chat.text = "Pun"

        let next = await reopened(chat)

        #expect(chosen(in: next) == [.words("Paziente"), .words("Curiosa")])
        #expect(next.text == "Pun")
        let before = writes
        next.sceneChanged(isActive: false)
        await next.settled()
        #expect(writes == before, "Nothing changed since")
        next.text = ""
        next.sendPicks()
        #expect(next.reply(to: "coach.question.qualities") == .texts([.words("Paziente"), .words("Curiosa")]))
        #expect(try await chosen(in: changing("coach.question.qualities", in: reopened(next))).count == 2, "Once")
    }

    private func changing(_ key: String, in chat: CoachChatViewModel) throws -> CoachChatViewModel {
        try chat.change(key)
        return chat
    }

    @Test("words added are kept a pause after, with nothing in the field, and one taken back no longer")
    func addedAndTakenBack() async throws {
        let chat = await atTheQualities()
        await chat.settled()
        let before = writes
        chat.write("Paziente")
        await passThePause()
        await waitUntil("the write") { writes == before + 1 }
        #expect(kept == [.qualities: "Paziente"])
        chat.toggle(try #require(chat.picks.last))
        await passThePause()
        await waitUntil("the other write") { writes == before + 2 }
        #expect(kept == [:])
    }

    @Test("words added in the language the CV had keep it, and are marked when they are sent")
    func addedInAnotherLanguage() async throws {
        let italian = try #require(DocumentLanguage("it"))
        let chat = await atTheQualities()
        chat.closed()
        await chat.settled()
        let words = Unsent(field: nil, added: [UnsentText(text: "Paziente", leftIn: italian)])
        coach.kept.withLock { $0?.unsent = [.qualities: words] }

        let next = coach.chat()
        await next.load()
        next.write("Curious")
        next.sceneChanged(isActive: false)
        await next.settled()

        let both = Unsent(field: nil, added: words.added + [UnsentText(text: "Curious", leftIn: nil)])
        #expect(coach.kept.withLock { $0?.unsent } == [.qualities: both])
        next.sendPicks()
        #expect(next.turns.last { $0.question.key == "coach.question.qualities" }?.leftIn?.tag == "it")
    }

    @Test("words added to an answer being changed come back over it; those it had are not unsent")
    func addedWhileChanging() async throws {
        let chat = await atTheQualities()
        chat.write("Paziente")
        chat.sendPicks()
        try chat.change("coach.question.qualities")
        chat.write("Curiosa")

        let next = await reopened(chat)

        #expect(next.isChanging)
        #expect(chosen(in: next) == [.words("Paziente"), .words("Curiosa")])
        #expect(next.reply(to: "coach.question.qualities") == .texts([.words("Paziente")]))
        next.cancelChange()
        next.closed()
        await next.settled()
        #expect(kept == [:])
    }

    @Test("a chat that was closed writes nothing more, so that answers deleted do not come back")
    func nothingAfterClosing() async throws {
        let chat = await open()
        chat.text = "Marta"
        await waitUntil("the pause") { coach.clock.sleeping > 0 }
        chat.closed()
        await chat.settled()
        #expect(writes == 1)
        chat.text = "Marta G"
        coach.clock.advance(by: pause)
        await settle()
        #expect(writes == 1)
    }

    @Test("a CV never holds a text not sent")
    func notInTheCV() async throws {
        let chat = await open()
        chat.write("Marta Galli")
        chat.text = "Cuoca di"
        chat.sceneChanged(isActive: false)
        chat.skip(to: "no such question")
        await waitUntil("the CV") { chat.status == .finished }
        #expect(chat.result?.cv.personal.professionalTitle.isEmpty == true)
        chat.closed()
        await chat.settled()
        #expect(kept == [:])
    }

    @Test("the shell offers to go on after a chat closed with only a text in its field")
    func reminder() async throws {
        let shell = Editing().shell(coach: coach)
        shell.start(at: .coach)
        let chat = try #require(shell.coach)
        await chat.loadToTheQuestions()
        chat.text = "Marta Gal"
        shell.closeCoach()
        await waitUntil("the notice") { shell.reminder.shown == .halfway }

        await shell.deleteCoachAnswers()

        #expect(kept == nil)
        shell.showCoach()
        let next = try #require(shell.coach)
        await next.loadToTheQuestions()
        #expect(next.text.isEmpty)
    }

    @Test("a text emptied whose file could not be deleted is said by the notice, which deletes it or says it could not")
    func notDeleted() async throws {
        let shell = Editing().shell(coach: coach)
        shell.start(at: .coach)
        let chat = try #require(shell.coach)
        await chat.loadToTheQuestions()
        chat.text = "Marta Gal"
        chat.sceneChanged(isActive: false)
        coach.discardError.withLock { $0 = .writeFailed }
        chat.text = ""

        shell.closeCoach()

        await waitUntil("the notice") { shell.reminder.shown == .halfway }
        await shell.deleteCoachAnswers()
        #expect(shell.reminder.shown == .notDeleted)
        coach.discardError.withLock { $0 = nil }
        await shell.deleteCoachAnswers()
        #expect(shell.reminder.shown == nil)
        #expect(kept == nil)
    }

    // MARK: Lines

    @Test("the questions whose answer fills a text of several lines take them; a name or a title takes one line")
    func lines() async throws {
        let chat = await open()
        var fields: [String: CoachField] = [:]
        while chat.status == .asking, let question = chat.question {
            if case .field(let field) = question.input { fields[question.id] = field }
            if question.input == .yesNo, question.key == "coach.question.earlierJobs" {
                chat.answer(yes: true)
            } else {
                chat.skip()
            }
        }
        let ofLines = fields.filter { $0.value == .lines }.keys.sorted()
        #expect(ofLines == [
            QuestionID.earlierJob(1, .result), .earlierJob(1, .tasks), .goals, .jobResult, .jobTasks, .jobTools,
        ].map { String(describing: $0) }.sorted())
    }
}
