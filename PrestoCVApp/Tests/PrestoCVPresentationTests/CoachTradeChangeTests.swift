@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Testing
import TradeCVs
import TradeCoach

/// Changing the trade picked by mistake from the coach's chat (#718): back to the search, with the answers that still
/// apply kept.
@MainActor
@Suite("Changing the trade from the coach's chat")
struct CoachTradeChangeTests {
    private static let cook = TradeEntry(
        trade: "cook", names: TradeNames(shown: "Cuoco/a", aliases: ["Chef"]), isCurated: true)
    private static let nurse = TradeEntry(
        trade: "nurse", names: TradeNames(shown: "Infermiere/a", aliases: []), isCurated: true,
        needs: ["nursing-degree"], qualifications: ["bls-d"])
    private static let carer = TradeEntry(
        trade: "carer", names: TradeNames(shown: "Assistente familiare", aliases: []), isCurated: true,
        qualifications: ["bls-d"])
    private static let notListed = CoachText.key("coach.trades.notListed")

    private let finder = TradesFake([cook, nurse, carer])
    private let coach: CoachFake

    init() { coach = CoachFake(trades: finder) }

    /// The search shown, once its trades are there. A chat with no trade looks first whether there are some.
    private func search(of chat: CoachChatViewModel) async throws -> TradeSearchViewModel {
        await chat.looking?.value
        let search = try #require(chat.trades)
        await waitUntil("the trades") { search.state != .reading }
        return search
    }

    private func pick(_ name: String, in chat: CoachChatViewModel) async throws {
        let search = try await search(of: chat)
        search.pick(try #require(search.rows.first { $0.name == name }))
    }

    /// A new chat over the trade named, up to its first question.
    private func chat(of name: String) async throws -> CoachChatViewModel {
        let chat = coach.chat()
        await chat.load()
        #expect(chat.trade == nil)
        try await pick(name, in: chat)
        return chat
    }

    /// A nurse's chat with the name, the role and the two qualifications answered.
    private func answered() async throws -> CoachChatViewModel {
        let chat = try await chat(of: "Infermiere/a")
        chat.write("Marta Galli")
        try pickTheFirstName(in: chat)
        chat.answer(yes: true)
        chat.answer(yes: true)
        await chat.settled()
        return chat
    }

    private func pickTheFirstName(in chat: CoachChatViewModel) throws {
        guard case .pick(let options)? = chat.question?.input else { Issue.record("no names to pick"); return }
        chat.pick(try #require(options.first))
    }

    private var writes: Int { coach.saved.withLock { $0.count } }

    @Test("the chat says its trade, or that it is not in the list, from its first question")
    func saysTheTrade() async throws {
        let picked = try await chat(of: "Cuoco/a")
        #expect(picked.trade == .words("Cuoco/a"))
        let own = coach.chat()
        await own.loadToTheQuestions()
        #expect(own.trade == Self.notListed)
    }

    @Test("with nothing answered another trade is taken at once, and nothing is kept")
    func beforeAnyAnswer() async throws {
        let chat = try await chat(of: "Cuoco/a")
        chat.changeTrade()
        #expect(chat.status == .choosingTrade && chat.isChanging && chat.question == nil)

        try await pick("Infermiere/a", in: chat)

        #expect(chat.status == .asking && !chat.isChanging && chat.trades == nil)
        #expect(chat.trade == .words("Infermiere/a"))
        #expect(chat.question?.key == "coach.question.name")
        await chat.settled()
        #expect(writes == 0)
    }

    @Test("a change says how many answers it leaves out, then asks the role again and keeps the others")
    func changesTheTrade() async throws {
        let chat = try await answered()
        let turns = chat.turns
        let before = writes
        let seed = coach.saved.withLock { $0.last?.seed }

        chat.changeTrade()
        #expect(chat.turns == turns)
        try await pick("Assistente familiare", in: chat)

        // The role and the degree; the other qualification is asked of both trades
        #expect(chat.leavesOut == 2)
        #expect(chat.status == .choosingTrade && chat.trade == .words("Infermiere/a"))
        await chat.settled()
        #expect(writes == before, "Nothing is kept before the person decides")

        chat.changeAnyway()

        #expect(chat.leavesOut == nil && !chat.isChanging && chat.status == .asking)
        #expect(chat.trade == .words("Assistente familiare"))
        #expect(chat.reply(to: "coach.question.name") == .texts([.words("Marta Galli")]))
        guard case .pick(let options)? = chat.question?.input else { Issue.record("no names to pick"); return }
        #expect(options.map(\.text) == [.words("Assistente familiare")])
        chat.pick(options[0])
        #expect(chat.reply(to: "coach.flag.bls-d") == .yes)
        #expect(chat.reply(to: "coach.flag.nursing-degree") == nil)
        await chat.settled()
        #expect(coach.saved.withLock { $0.last?.seed } == seed, "It is the same CV")
    }

    @Test("Annulla leaves the trade, the answers and what was half written as they were")
    func cancels() async throws {
        let chat = try await answered()
        chat.text = "1"
        let (turns, question, before) = (chat.turns, chat.question, writes)

        chat.changeTrade()
        chat.cancelChange()
        #expect(chat.turns == turns && chat.question == question && chat.text == "1")
        #expect(chat.status == .asking && !chat.isChanging && chat.trades == nil)

        chat.changeTrade()
        try await pick("Cuoco/a", in: chat)
        #expect(chat.leavesOut == 3)
        chat.cancelChange()
        #expect(chat.leavesOut == nil && chat.turns == turns && chat.text == "1")
        #expect(chat.trade == .words("Infermiere/a"))
        await chat.settled()
        #expect(writes == before)
    }

    @Test("the same trade again changes nothing, in a chat taken up again too")
    func sameTrade() async throws {
        let first = try await answered()
        let turns = first.turns
        first.changeTrade()
        try await pick("Infermiere/a", in: first)
        #expect(first.turns == turns && first.status == .asking && first.leavesOut == nil)

        finder.asked.withLock { $0 = [] }
        let next = coach.chat()
        await next.load()
        #expect(next.trade == .words("Infermiere/a"))
        #expect(finder.asked.withLock { $0.isEmpty }, "The trades are read only when the person changes theirs")
        next.changeTrade()
        try await pick("Infermiere/a", in: next)
        #expect(next.turns == turns && next.status == .asking && next.leavesOut == nil)
    }

    @Test("with no trade of the list, the same choice again changes nothing and other words are a change")
    func notInTheList() async throws {
        let chat = coach.chat()
        await chat.load()
        var search = try await search(of: chat)
        search.query = "Pizzaiolo"
        await waitUntil("no match") { search.state == .noMatch }
        search.goOnWithOwnWords()
        chat.write("Marta Galli")
        chat.write("Pizzaiolo")
        let turns = chat.turns

        chat.changeTrade()
        search = try await self.search(of: chat)
        search.goOnWithoutATrade()
        #expect(chat.turns == turns && chat.status == .asking && chat.leavesOut == nil)

        chat.changeTrade()
        search = try await self.search(of: chat)
        search.query = "Giostraio"
        await waitUntil("no match") { search.state == .noMatch }
        search.goOnWithOwnWords()
        #expect(chat.leavesOut == 1)
        chat.changeAnyway()
        #expect(chat.trade == Self.notListed)
        #expect(chat.question?.key == "coach.question.ownTrade" && chat.text == "Giostraio")
    }

    @Test("typing another trade takes the warning back, and another one tapped counts again")
    func warningOfAnotherTrade() async throws {
        let chat = try await answered()
        chat.changeTrade()
        try await pick("Assistente familiare", in: chat)
        #expect(chat.leavesOut == 2)
        try await pick("Cuoco/a", in: chat)
        #expect(chat.leavesOut == 3)

        let warning = try #require(chat.warning)
        try await pick("Cuoco/a", in: chat)
        #expect(chat.warning != warning, "Said again, with the same count")

        let search = try await search(of: chat)
        search.query = "chef"
        #expect(chat.leavesOut == nil)
        chat.changeAnyway()
        #expect(chat.status == .choosingTrade, "There is no change to take")
    }

    @Test("a skipped answer that falls is not counted, and its trade is taken at once")
    func skippedNotCounted() async throws {
        let chat = try await chat(of: "Infermiere/a")
        chat.write("Marta Galli")
        chat.skip()
        chat.changeTrade()
        try await pick("Cuoco/a", in: chat)
        #expect(chat.leavesOut == nil && chat.trade == .words("Cuoco/a"))
        #expect(chat.question?.input.isPick == true, "The role is asked again")
        await chat.settled()
        #expect(coach.saved.withLock { $0.last?.session.script.trade?.trade } == "cook")
    }

    @Test("a tap on the trade while an answer is changed leaves that answer as it was")
    func whileChangingAnAnswer() async throws {
        let chat = try await answered()
        chat.text = "1"
        let turns = chat.turns
        try chat.change("coach.question.name")
        chat.text = "Someone else"

        chat.changeTrade()
        chat.changeTrade()
        #expect(chat.status == .choosingTrade)
        chat.cancelChange()

        #expect(chat.turns == turns && !chat.isChanging && chat.text == "1")
    }

    @Test("a chat closed while its trade is changed goes on with the trade before")
    func closedWhileChanging() async throws {
        let chat = try await answered()
        let turns = chat.turns
        chat.changeTrade()
        try await pick("Cuoco/a", in: chat)

        let next = coach.chat()
        await next.load()

        #expect(next.trade == .words("Infermiere/a") && next.turns == turns && next.status == .asking)
    }

    @Test("the choices not sent are there again, whatever order the new trade gives the options")
    func keepsTheChoices() async throws {
        let chat = coach.chat()
        await chat.loadToTheQuestions()
        chat.skip(to: "coach.question.languages")
        let second = chat.picks[1].text
        chat.toggle(chat.picks[1])
        chat.write("Latino")

        chat.changeTrade()
        try await pick("Cuoco/a", in: chat)
        #expect(chat.leavesOut == nil)
        chat.skip(to: "coach.question.languages")

        #expect(chat.picks.filter(\.isChosen).map(\.text) == [second, .words("Latino")])
        #expect(chat.picks.map(\.id) == Array(chat.picks.indices))
        chat.sendPicks()
        #expect(chat.problem == nil)
    }
}

private extension CoachInput {
    var isPick: Bool { if case .pick = self { true } else { false } }
}
