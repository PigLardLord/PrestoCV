import PrestoCVCoreTestSupport
import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Synchronization
import Testing
import TradeCoach

/// The coach's chat (#719), on the core's own session of the questions with no trade's form.
@MainActor
@Suite("The coach's chat")
struct CoachChatViewModelTests {
    private static func open(_ coach: CoachFake = CoachFake()) async -> CoachChatViewModel {
        let chat = coach.chat()
        await chat.loadToTheQuestions()
        return chat
    }

    @Test("it opens on the first question, with its place among them and nothing answered")
    func opens() async throws {
        let chat = CoachFake().chat()
        #expect(chat.status == .loading)

        await chat.loadToTheQuestions()

        #expect(chat.status == .asking)
        #expect(chat.question?.key == "coach.question.name")
        #expect(chat.question?.input == .field(.name))
        #expect(chat.turns.isEmpty)
        #expect(chat.position == 1)
        #expect(chat.total > 1)
    }

    @Test("an answer goes word for word among the turns, the next question comes and the field empties")
    func answers() async throws {
        let chat = await Self.open()

        chat.write("  Marta Galli")

        let turn = try #require(chat.turns.first)
        #expect(turn.question.key == "coach.question.name")
        guard case .texts(let texts) = turn.reply else { Issue.record("no words: \(turn.reply)"); return }
        #expect(texts.count == 1)
        #expect(chat.question?.key != "coach.question.name")
        #expect(chat.text.isEmpty)
        #expect(chat.position == 2)
    }

    @Test("a new chat makes its CV in the language it was given, with the options picked in that language's words")
    func cvLanguage() async throws {
        let coach = CoachFake()
        let asked = Mutex<[String]>([])
        let chat = CoachChatViewModel(
            coach: coach, language: .preferred(["it"]), languages: [],
            makeTrades: { language in
                asked.withLock { $0.append(language.tag) }
                return coach.trades
            },
            words: { "\($1.tag)<\($0)>" }, ready: {}, clock: ManualClock(), pause: .seconds(1))
        await chat.loadToTheQuestions()
        #expect(asked.withLock { $0 } == ["it"])
        #expect(coach.cvLanguages.withLock { $0 } == ["it"])

        chat.skip(to: "coach.question.qualities")
        chat.toggle(try #require(chat.picks.first))
        chat.sendPicks()
        chat.skip(to: "no such question")
        await waitUntil("the CV") { chat.status == .finished }

        let skill = try #require(chat.result?.cv.sections.skills.first?.name)
        #expect(skill.hasPrefix("it<coach.quality."))
    }

    @Test("a chat gone on with keeps the language of its CV, whatever language the app is in now")
    func resumedLanguage() async throws {
        let coach = CoachFake()
        let italian = try coach.applying(
            .answer(.text("Marta Galli")),
            to: CoachFake.session(over: nil, language: ExportLanguage.preferred(["it"]).language))
        coach.kept.withLock { $0 = italian }
        let asked = Mutex<[String]>([])
        let chat = CoachChatViewModel(
            coach: coach, language: .preferred(["en"]), languages: [],
            makeTrades: { language in
                asked.withLock { $0.append(language.tag) }
                return coach.trades
            },
            words: { "\($1.tag)<\($0)>" }, ready: {}, clock: ManualClock(), pause: .seconds(1))
        await chat.load()
        #expect(chat.status == .asking)

        chat.changeTrade()
        try await #require(chat.looking).value
        #expect(asked.withLock { $0 } == ["it"])

        chat.skip(to: "coach.question.qualities")
        chat.toggle(try #require(chat.picks.first))
        chat.sendPicks()
        chat.skip(to: "no such question")
        await waitUntil("the CV") { chat.status == .finished }
        #expect(try #require(chat.result?.cv.sections.skills.first?.name).hasPrefix("it<coach.quality."))
    }

    @Test("with nothing written, or spaces alone, nothing is sent")
    func nothingToSend() async {
        let chat = await Self.open()
        #expect(!chat.canSendText)
        chat.write(" \n ")
        #expect(!chat.canSendText)
        #expect(chat.turns.isEmpty)
    }

    @Test("Salta leaves the question empty, and every question can be skipped to the end")
    func skips() async {
        let chat = await Self.open()
        chat.skip()
        #expect(chat.turns.map(\.reply) == [.skipped])

        chat.skip(to: "no such question")
        await waitUntil("the CV") { chat.status == .finished }
        #expect(chat.question == nil)
        #expect(chat.turns.allSatisfy { $0.reply == .skipped })
    }

    @Test("a year that is not one keeps the words written and says why, until they change")
    func wrongYear() async {
        let chat = await Self.open()
        chat.skip(to: "coach.question.startYear")
        #expect(chat.question?.input == .field(.digits))
        let answered = chat.turns.count

        chat.write("last year")
        #expect(chat.problem == .notAYear)
        #expect(chat.text == "last year")
        #expect(chat.turns.count == answered)

        chat.text = "19"
        #expect(chat.problem == nil)
        chat.write("3026")
        guard case .yearOutOfRange(_, let last) = chat.problem else { Issue.record("no range"); return }
        #expect(last >= CoachFake.thisYear)

        chat.write("2019")
        #expect(chat.problem == nil)
        #expect(chat.turns.last?.reply == .texts([.words("2019")]))
    }

    @Test("yes and no are answered on a tap, and choose what is asked next")
    func yesNo() async {
        let chat = await Self.open()
        chat.skip(to: "coach.question.startYear")
        chat.write("2019")
        #expect(chat.question?.input == .yesNo)
        chat.text = "yes"
        chat.sendText()
        #expect(chat.question?.input == .yesNo, "The field sends nothing to a yes or no")

        chat.answer(yes: false)

        #expect(chat.turns.last?.reply == .no)
        #expect(chat.question?.key == "coach.question.endYear")
    }

    @Test("a tap answers a question of one option, which the turn shows by its key")
    func pickOne() async throws {
        let chat = await Self.open()
        chat.skip(to: "coach.question.languages")
        chat.toggle(try #require(chat.picks.first))
        chat.sendPicks()
        #expect(chat.question?.key == "coach.question.languageLevel")
        #expect(chat.question?.subject == .key("coach.language.de"))
        guard case .pick(let options)? = chat.question?.input else { Issue.record("no options"); return }

        let last = try #require(options.last)
        chat.pick(last)

        #expect(last.text == .key("coach.level.native"))
        #expect(chat.turns.last?.reply == .texts([last.text]))
    }

    @Test("a multiple pick sends the options as the person read them, and the words they added")
    func pickSome() async throws {
        let chat = await Self.open()
        chat.skip(to: "coach.question.languages")
        #expect(chat.question?.input == .picks)
        #expect(!chat.canSendPicks)
        chat.sendPicks()
        #expect(chat.question?.input == .picks, "Nothing chosen sends nothing")

        chat.toggle(chat.picks[1])
        chat.toggle(chat.picks[2])
        chat.toggle(chat.picks[2])
        chat.write(" Latin ")
        #expect(chat.picks.last?.text == .words("Latin"))
        #expect(chat.text.isEmpty)
        chat.text = "Greek"
        chat.sendPicks()

        #expect(chat.turns.last?.reply
            == .texts([.key("coach.language.en"), .words("Latin"), .words("Greek")]))
    }

    @Test("one quality over the most the question takes is not chosen, and the chat says how many it takes")
    func tooMany() async {
        let chat = await Self.open()
        chat.skip(to: "coach.question.qualities")
        for pick in chat.picks.prefix(4) { chat.toggle(pick) }
        #expect(chat.picks.count(where: \.isChosen) == 3)
        #expect(chat.problem == .tooManyPicks(max: 3))

        chat.toggle(chat.picks[0])
        #expect(chat.problem == nil)
        chat.write("Patient")
        #expect(chat.picks.count(where: \.isChosen) == 3)
        chat.write("Kind")
        #expect(chat.problem == .tooManyPicks(max: 3))
        #expect(chat.text == "Kind", "The words not taken stay in the field")
        chat.sendPicks()
        #expect(chat.question?.key == "coach.question.qualities", "Nothing is sent while words are left out")
    }

    @Test("an item that is not among those shown is not chosen, and what was said stays")
    func unknownPick() async {
        let chat = await Self.open()
        chat.skip(to: "coach.question.qualities")
        for pick in chat.picks.prefix(4) { chat.toggle(pick) }
        let shown = chat.picks
        chat.toggle(CoachPick(id: shown.count, text: .words("Kind"), isChosen: false))
        #expect(chat.picks == shown && chat.problem == .tooManyPicks(max: 3))
    }

    @Test("every answer taken is kept at once, in order, and a new chat goes on from there")
    func keeps() async {
        let coach = CoachFake()
        let chat = await Self.open(coach)
        await coach.keepGate.close()
        chat.write("Marta Galli")
        chat.write("Baker")
        chat.write("not a number of years")
        await coach.keepGate.open()
        await chat.settled()
        #expect(coach.saved.withLock { $0.map(\.session.history.count) } == [1, 2])

        let again = await Self.open(coach)
        #expect(again.turns == Array(chat.turns))
        #expect(again.question == chat.question)
    }

    @Test("when an answer cannot be kept the chat goes on and says so, until one is kept")
    func notKept() async {
        let coach = CoachFake()
        coach.keepError.withLock { $0 = .writeFailed }
        let chat = await Self.open(coach)
        chat.write("Marta Galli")
        await chat.settled()
        #expect(chat.isNotKept)
        #expect(chat.status == .asking)

        coach.keepError.withLock { $0 = nil }
        chat.skip()
        await chat.settled()
        #expect(!chat.isNotKept)
    }

    @Test("a session that cannot be read lets the person start again")
    func unreadable() async {
        let coach = CoachFake()
        coach.beginError.withLock { $0 = .unreadable }
        let chat = await Self.open(coach)
        #expect(chat.status == .unreadable)
        #expect(chat.question == nil)

        chat.startAgain()
        chat.trades?.goOnWithoutATrade()
        #expect(chat.status == .asking)
        #expect(chat.question?.key == "coach.question.name")
        chat.write("Marta Galli")
        chat.startAgain()
        #expect(chat.turns.count == 1, "Once a question is asked, nothing starts again")
    }

    @Test("a CV that cannot be made keeps the answers, and can be made again")
    func notMade() async {
        let coach = CoachFake()
        coach.makesNoCV.withLock { $0 = true }
        let chat = await Self.open(coach)
        chat.write("Marta Galli")
        chat.skip(to: "no such question")
        await waitUntil("the failure") { chat.status == .notMade }
        #expect(chat.result == nil)

        coach.makesNoCV.withLock { $0 = false }
        chat.makeAgain()
        await waitUntil("the CV") { chat.status == .finished }
        #expect(chat.result?.cv.personal.fullName == "Marta Galli")
    }
}
