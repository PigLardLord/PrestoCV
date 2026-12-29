@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Testing

/// Changing an answer already given in the coach's chat (#719), on the core's own session.
@MainActor
@Suite("Changing an answer of the coach's chat")
struct CoachChangeTests {
    private let coach = CoachFake()

    private func open() async -> CoachChatViewModel {
        let chat = coach.chat()
        await chat.loadToTheQuestions()
        return chat
    }

    /// A chat with one earlier job answered: the gate, its role and its company, and the rest of it skipped.
    private func withAnEarlierJob() async -> CoachChatViewModel {
        let chat = await open()
        chat.skip(to: "coach.question.earlierJobs")
        chat.answer(yes: true)
        chat.write("Aiuto cuoco")
        chat.write("Hotel Miramare")
        chat.skip(to: "coach.question.degree")
        return chat
    }

    @Test("a tap on an answer opens its question with the words given, and a new one changes that answer alone")
    func changesOne() async throws {
        let chat = await open()
        chat.write("Marta Gali")
        chat.write("Cook")
        let asked = chat.question
        let place = chat.position

        try chat.change("coach.question.name")
        #expect(chat.isChanging)
        #expect(chat.question?.key == "coach.question.name")
        #expect(chat.text == "Marta Gali")
        #expect(chat.position == place, "The place in the questions stays")

        chat.write("Marta Galli")
        #expect(!chat.isChanging)
        #expect(chat.turns.map(\.reply) == [.texts([.words("Marta Galli")]), .texts([.words("Cook")])])
        #expect(chat.question == asked)
        #expect(chat.text.isEmpty)
        await chat.settled()
        #expect(coach.saved.withLock { $0.last?.session.history.count } == 2)
    }

    @Test("what was half written in the open question is there again after the change, or after Annulla")
    func keepsTheHalfWritten() async throws {
        let chat = await open()
        chat.write("Marta Galli")
        chat.text = "Coo"

        try chat.change("coach.question.name")
        chat.write("Marta Blu")
        #expect(chat.text == "Coo")

        try chat.change("coach.question.name")
        chat.cancelChange()
        #expect(chat.text == "Coo")
        chat.write("Cook")
        #expect(chat.text.isEmpty, "What was written is used once")
    }

    @Test("the choices not sent are there again after a change")
    func keepsTheChoices() async throws {
        let chat = await open()
        chat.write("Marta Galli")
        chat.skip(to: "coach.question.qualities")
        chat.toggle(chat.picks[1])
        chat.write("Patient")
        let chosen = chat.picks

        try chat.change("coach.question.name")
        #expect(chat.picks.isEmpty)
        chat.cancelChange()
        #expect(chat.picks == chosen)
        #expect(chat.canSendPicks)
    }

    @Test("Annulla leaves every answer as it was, and keeps nothing")
    func cancels() async throws {
        let chat = await open()
        chat.write("Marta Galli")
        await chat.settled()
        let turns = chat.turns
        let asked = chat.question
        let writes = coach.saved.withLock { $0.count }

        try chat.change("coach.question.name")
        chat.text = "Someone else"
        chat.cancelChange()

        #expect(chat.turns == turns)
        #expect(chat.question == asked)
        #expect(!chat.isChanging)
        await chat.settled()
        #expect(coach.saved.withLock { $0.count } == writes)
        chat.cancelChange()
        #expect(chat.question == asked, "With no change open it does nothing")
    }

    @Test("a question that was skipped can be answered with a tap on it, and an answer emptied is skipped")
    func skippedAndEmptied() async throws {
        let chat = await open()
        #expect(!chat.canSendText)
        chat.skip()
        try chat.change("coach.question.name")
        #expect(chat.text.isEmpty)
        chat.write("Marta Galli")
        #expect(chat.reply(to: "coach.question.name") == .texts([.words("Marta Galli")]))

        try chat.change("coach.question.name")
        chat.text = ""
        #expect(chat.canSendText, "An answer can be taken back")
        chat.sendText()
        #expect(chat.reply(to: "coach.question.name") == .skipped)
        #expect(!chat.canSendText)
    }

    @Test("Salta does nothing while an answer is changed")
    func noSkip() async throws {
        let chat = await open()
        chat.write("Marta Galli")
        try chat.change("coach.question.name")
        chat.skip()
        #expect(chat.isChanging)
        #expect(chat.reply(to: "coach.question.name") == .texts([.words("Marta Galli")]))
    }

    @Test("a new answer that is not taken says why, and the old one stays")
    func refused() async throws {
        let chat = await open()
        chat.skip(to: "coach.question.startYear")
        chat.write("2019")
        try chat.change("coach.question.startYear")
        chat.write("19")
        #expect(chat.problem == .notAYear)
        #expect(chat.isChanging)
        #expect(chat.text == "19")
        #expect(chat.reply(to: "coach.question.startYear") == .texts([.words("2019")]))
    }

    @Test("yes, no and a single choice show the one given")
    func showsTheChoiceGiven() async throws {
        let chat = await open()
        chat.skip(to: "coach.question.stillThere")
        #expect(chat.given == nil)
        chat.answer(yes: true)
        try chat.change("coach.question.stillThere")
        #expect(chat.given == .yes)
        chat.answer(yes: true)
        #expect(!chat.isChanging)
        #expect(chat.given == nil)
        #expect(chat.reply(to: "coach.question.stillThere") == .yes)
    }

    @Test("the option given of a single choice is the one among the options shown")
    func showsTheOptionGiven() async throws {
        let chat = await open()
        chat.skip(to: "coach.question.languages")
        chat.toggle(chat.picks[1])
        chat.sendPicks()
        let asked = try #require(chat.question)
        guard case .pick(let options) = asked.input else { Issue.record("no levels"); return }
        chat.pick(options[1])
        try chat.change(asked.key)
        #expect(options.filter { chat.given == .texts([$0.text]) } == [options[1]])
    }

    @Test("a multiple pick opens with the options and the words given, chosen")
    func opensPicks() async throws {
        let chat = await open()
        chat.skip(to: "coach.question.languages")
        chat.toggle(chat.picks[1])
        chat.write("Latin")
        chat.sendPicks()
        let options = chat.picks.count

        try chat.change("coach.question.languages")
        #expect(chat.picks.filter(\.isChosen).map(\.text) == [.key("coach.language.en"), .words("Latin")])
        #expect(chat.picks.count > options)

        chat.toggle(chat.picks[2])
        chat.sendPicks()
        #expect(chat.reply(to: "coach.question.languages")
            == .texts([.words("<coach.language.en>"), .words("<coach.language.es>"), .words("Latin")]))
    }

    @Test("what is half written in two open questions is kept for each of them")
    func keepsEachHalfWritten() async throws {
        let chat = await open()
        chat.skip(to: "coach.question.startYear")
        chat.write("2015")
        chat.answer(yes: false)
        chat.write("2018")
        chat.text = "Cook"
        let left = chat.question?.key

        // The end year no longer fits: it is asked again before the question left
        try chat.change("coach.question.startYear")
        chat.write("2020")
        chat.text = "202"
        try chat.change("coach.question.name")
        chat.cancelChange()
        #expect(chat.question?.key == "coach.question.endYear")
        #expect(chat.text == "202")

        chat.write("2022")
        #expect(chat.question?.key == left)
        #expect(chat.text == "Cook")
    }

    @Test("a tap on the answer being changed keeps the correction, and the answers it would leave out stay said")
    func tapsTheOneBeingChanged() async throws {
        let chat = await withAnEarlierJob()
        try chat.change("coach.question.earlierJobs")
        chat.answer(yes: false)
        try chat.change("coach.question.earlierJobs")
        #expect(chat.leavesOut == 2)
        chat.cancelChange()

        try chat.change("coach.question.name")
        chat.text = "Marta Gal"
        try chat.change("coach.question.name")
        #expect(chat.isChanging)
        #expect(chat.text == "Marta Gal")
    }

    // MARK: Answers a change would leave out of the CV

    @Test("a change that leaves answers out says how many before it is taken, skipped ones not counted")
    func saysWhatItLeavesOut() async throws {
        let chat = await withAnEarlierJob()
        await chat.settled()
        let turns = chat.turns
        let writes = coach.saved.withLock { $0.count }

        try chat.change("coach.question.earlierJobs")
        chat.answer(yes: false)

        #expect(chat.leavesOut == 2)
        #expect(chat.isChanging)
        #expect(chat.turns == turns)
        await chat.settled()
        #expect(coach.saved.withLock { $0.count } == writes, "Nothing is kept before the person decides")

        chat.changeAnyway()
        #expect(chat.leavesOut == nil)
        #expect(!chat.isChanging)
        #expect(chat.reply(to: "coach.question.earlierJobs") == .no)
        #expect(chat.turns.count < turns.count)
        #expect(chat.question?.key == "coach.question.degree")
        await chat.settled()
        #expect(coach.saved.withLock { $0.count } == writes + 1)
    }

    @Test("leaving it as it was takes no change, and another answer to the question asks again")
    func leavesItAsItWas() async throws {
        let chat = await withAnEarlierJob()
        let turns = chat.turns
        try chat.change("coach.question.earlierJobs")
        chat.answer(yes: false)
        chat.cancelChange()
        #expect(chat.leavesOut == nil)
        #expect(chat.turns == turns)
        #expect(chat.question?.key == "coach.question.degree")
        chat.changeAnyway()
        #expect(chat.turns == turns, "There is no change to take")

        try chat.change("coach.question.earlierJobs")
        chat.answer(yes: false)
        chat.answer(yes: true)
        #expect(chat.leavesOut == nil)
        #expect(chat.turns == turns)
    }

    @Test("a language taken off leaves its level out, until the choices change again")
    func languageTakenOff() async throws {
        let chat = await open()
        chat.skip(to: "coach.question.languages")
        chat.toggle(chat.picks[0])
        chat.toggle(chat.picks[1])
        chat.sendPicks()
        for _ in 0..<2 {
            guard case .pick(let options)? = chat.question?.input else { Issue.record("no levels"); return }
            chat.pick(options[0])
        }
        try chat.change("coach.question.languages")
        chat.toggle(chat.picks[0])
        chat.sendPicks()
        #expect(chat.leavesOut == 1)
        chat.toggle(chat.picks[0])
        #expect(chat.leavesOut == nil, "The number was of the choices before")
        chat.sendPicks()
        #expect(!chat.isChanging)
    }

    @Test("an end year before the new start is asked again with the year given, and nothing is left out")
    func endAskedAgain() async throws {
        let chat = await open()
        chat.skip(to: "coach.question.startYear")
        chat.write("2015")
        chat.answer(yes: false)
        chat.write("2018")
        chat.text = "Cook"
        let left = chat.question?.key

        try chat.change("coach.question.startYear")
        chat.write("2020")
        #expect(chat.leavesOut == nil)
        #expect(chat.question?.key == "coach.question.endYear")
        #expect(chat.text == "2018")
        chat.write("2022")
        #expect(chat.question?.key == left)
        #expect(chat.text == "Cook", "What was half written waits for its own question")
    }
}
