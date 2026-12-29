@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Testing
import TradeCVs
import TradeCoach

/// The coach's chat for a CV in a language with no trade to search (#968): what stands above the answers, where the job
/// is changed, and the job a person wrote there once the CV is in another language.
@MainActor
@Suite("The coach's chat where there are no trades")
struct CoachNoTradesTests {
    /// A trade that needs a qualification, with the names of the trade of who does not hold it.
    private static let nurse = TradeEntry(
        trade: "nurse", names: TradeNames(shown: "Infermiere/a", aliases: []), isCurated: true,
        needs: ["nursing-degree"], qualifications: ["bls-d"],
        close: CloseTrade(names: TradeNames(shown: "Assistente familiare", aliases: []), qualifications: []))
    private static let englishNurse = TradeEntry(
        trade: "nurse", names: TradeNames(shown: "Nurse", aliases: []), isCurated: true, qualifications: ["bls-d"])
    private static let italian = CoachLanguage(language: .preferred(["it"]), country: "IT")
    private static let english = CoachLanguage(language: .preferred(["en"]), country: "GB")
    /// A language that has no trade of its own.
    private static let dutch = CoachLanguage(language: .preferred(["nl"]), country: nil)

    private static let name = "coach.question.name"
    private static let job = "coach.question.ownTrade"

    private let coach = CoachFake()

    private let dutchTrades = TradesFake([])

    private func newChat(italian trades: TradesFake = TradesFake([nurse])) -> CoachChatViewModel {
        CoachChatViewModel(
            coach: coach, language: Self.italian.language, languages: [Self.italian, Self.english, Self.dutch],
            makeTrades: { [dutchTrades] language in
                switch language.tag {
                case "it": trades
                case "en": TradesFake([Self.englishNurse])
                default: dutchTrades
                }
            }, words: { "\($1.tag)<\($0)>" }, ready: {})
    }

    /// A new chat for a CV in Dutch, at its first question.
    private func dutchChat() async throws -> CoachChatViewModel {
        let chat = newChat()
        await chat.load()
        chat.pick(Self.dutch)
        try await #require(chat.reading).value
        chat.pickForQuestions(Self.dutch)
        #expect(chat.status == .asking)
        return chat
    }

    private func italianSearch() async throws -> (CoachChatViewModel, TradeSearchViewModel) {
        let chat = newChat()
        await chat.load()
        chat.pick(Self.italian)
        let search = try #require(chat.trades)
        await waitUntil("the trades") { search.state == .common }
        return (chat, search)
    }

    /// An Italian nurse's chat with the name, the role and the two qualifications answered; without the degree, the job
    /// the CV names too.
    private func nurseChat(holdsTheDegree: Bool) async throws -> CoachChatViewModel {
        let (chat, search) = try await italianSearch()
        search.pick(try #require(search.rows.first))
        chat.write("Marta Galli")
        try pickTheFirstName(in: chat)
        chat.answer(yes: holdsTheDegree)
        chat.answer(yes: true)
        if !holdsTheDegree { try pickTheFirstName(in: chat) }
        await chat.settled()
        return chat
    }

    private func pickTheFirstName(in chat: CoachChatViewModel) throws {
        guard case .pick(let options)? = chat.question?.input else { Issue.record("no names to pick"); return }
        chat.pick(try #require(options.first))
    }

    /// Changes the language up to the notice, or to the questions.
    private func ask(_ chat: CoachChatViewModel, for next: CoachLanguage) async throws {
        chat.changeLanguage()
        chat.pick(next)
        try await #require(chat.translating).value
    }

    private func change(_ chat: CoachChatViewModel, to next: CoachLanguage) async throws {
        try await ask(chat, for: next)
        if chat.notice != nil { chat.changeAnyway() }
        if chat.status == .choosingQuestionsLanguage { chat.pickForQuestions(next) }
        #expect(chat.status == .asking && chat.language == next.language)
    }

    // MARK: The trade above the answers

    @Test("Where nobody could search a trade none stands above the answers, and the job opens from its own answer")
    func noTradeAbove() async throws {
        let chat = try await dutchChat()
        #expect(!chat.showsTrade && chat.showsLanguage)
        chat.write("Marta Galli")
        chat.write("Kok")
        #expect(!chat.showsTrade)

        try chat.change(Self.job)
        #expect(chat.isChanging && chat.text == "Kok" && !chat.showsTrade)
        chat.write("Bakker")
        #expect(chat.reply(to: Self.job) == .texts([.words("Bakker")]))
    }

    @Test("In a language with trades the way to the search is there, and gone again without them")
    func shownWithTheLanguage() async throws {
        let chat = try await dutchChat()
        chat.write("Marta Galli")
        try await change(chat, to: Self.english)
        #expect(chat.showsTrade)
        try await change(chat, to: Self.dutch)
        #expect(!chat.showsTrade)
    }

    @Test("A trade picked or refused in a search stays above the answers in a language with none",
          arguments: [true, false])
    func saidInASearch(picked: Bool) async throws {
        let (chat, search) = try await italianSearch()
        if picked { search.pick(try #require(search.rows.first)) } else { search.goOnWithoutATrade() }
        #expect(chat.showsTrade)
        chat.write("Marta Galli")
        try await change(chat, to: Self.dutch)
        #expect(chat.showsTrade)
    }

    @Test("A trade tapped and then left with Annulla was not picked")
    func leftInASearch() async throws {
        let chat = try await dutchChat()
        chat.write("Marta Galli")
        chat.write("Kok")
        try await change(chat, to: Self.english)
        chat.changeTrade()
        try await #require(chat.looking).value
        let search = try #require(chat.trades)
        await waitUntil("the trades") { search.state == .common }
        search.pick(try #require(search.rows.first))
        #expect(chat.leavesOut == 1)
        chat.cancelChange()
        try await change(chat, to: Self.dutch)
        #expect(!chat.showsTrade)
    }

    @Test("With trades that could not be read the way to the search is there")
    func unreadable() async throws {
        let chat = newChat(italian: TradesFake([], isUnreadable: true))
        await chat.load()
        chat.pick(Self.dutch)
        chat.pickForQuestions(Self.dutch)
        await waitUntil("the questions") { chat.status == .asking }
        chat.write("Marta Galli")
        try await change(chat, to: Self.italian)
        #expect(chat.showsTrade)
        chat.changeTrade()
        try await #require(chat.looking).value
        #expect(chat.status == .choosingTrade)
    }

    @Test("A chat taken up again shows the way to the search only where there are trades", arguments: [true, false])
    func takenUpAgain(hasTrades: Bool) async throws {
        let first = try await dutchChat()
        first.write("Marta Galli")
        if hasTrades { try await change(first, to: Self.english) }
        await first.settled()

        let next = newChat()
        await next.load()
        #expect(next.status == .asking, "The questions never wait for the trades")
        await next.reading?.value
        #expect(next.showsTrade == hasTrades)
    }

    // MARK: A trade kept where there is none to search

    /// A chat with a trade taken up again where the bank has no trade any more.
    private func keptTrade(answered: Bool, trades: TradesFake) async throws -> CoachChatViewModel {
        let (first, search) = try await italianSearch()
        search.pick(try #require(search.rows.first))
        first.write("Marta Galli")
        if answered { try pickTheFirstName(in: first) }
        await first.settled()
        let chat = newChat(italian: trades)
        await chat.load()
        #expect(chat.trade == .words("Infermiere/a") && chat.showsTrade)
        return chat
    }

    @Test("A trade kept where there is none any more opens its job, never the search, tapped twice too")
    func keptTradeOpensTheJob() async throws {
        let chat = try await keptTrade(answered: true, trades: TradesFake([]))
        let (turns, question) = (chat.turns, chat.question)
        chat.changeTrade()
        chat.changeTrade()
        #expect(chat.trades == nil, "Not while it looks either")
        try await #require(chat.looking).value
        #expect(chat.status == .asking && chat.trades == nil)
        #expect(chat.isChanging && chat.question?.key == "coach.question.roleForm")
        chat.cancelChange()
        #expect(chat.turns == turns && chat.question == question)
    }

    @Test("With its job not answered yet, the chat stays at its question")
    func keptTradeNotAnswered() async throws {
        let chat = try await keptTrade(answered: false, trades: TradesFake([]))
        chat.changeTrade()
        try await #require(chat.looking).value
        #expect(chat.status == .asking && !chat.isChanging && chat.question?.key == "coach.question.roleForm")
    }

    @Test("A trade kept where the trades can be searched opens the search")
    func keptTradeOpensTheSearch() async throws {
        let chat = try await keptTrade(answered: true, trades: TradesFake([Self.nurse]))
        chat.changeTrade()
        try await #require(chat.looking).value
        #expect(chat.status == .choosingTrade && chat.isChanging)
    }

    // MARK: The job written there

    @Test("The job written stays when the CV goes back to the language of the trade before, one tap from the search")
    func theJobWrittenStays() async throws {
        let chat = try await nurseChat(holdsTheDegree: true)
        try await change(chat, to: Self.dutch)
        chat.write("Verpleegkundige")

        try await ask(chat, for: Self.italian)
        let notice = try #require(chat.notice)
        #expect(notice.leavesOut == 0 && notice.staying == [.init(language: Self.dutch.language, count: 1)])
        chat.changeAnyway()

        #expect(chat.status == .asking && chat.trade == .key("coach.trades.notListed") && chat.showsTrade)
        #expect(chat.reply(to: Self.job) == .texts([.words("Verpleegkundige")]))
        #expect(!chat.turns.contains { $0.question.key.hasPrefix("coach.flag.") })
        await chat.settled()
        let kept = try #require(coach.saved.withLock { $0.last })
        #expect(kept.session.answers.keys.allSatisfy { if case .flag = $0 { false } else { true } })

        chat.changeTrade()
        try await #require(chat.looking).value
        #expect(chat.status == .choosingTrade)
    }

    @Test("A job written and then emptied does not bring the trade back either")
    func emptied() async throws {
        let chat = try await nurseChat(holdsTheDegree: true)
        try await change(chat, to: Self.dutch)
        chat.write("Verpleegkundige")
        try chat.change(Self.job)
        chat.write("")
        try await change(chat, to: Self.italian)
        #expect(chat.trade == .key("coach.trades.notListed"))
    }

    @Test("A change of the job left with Annulla changes nothing: with none written the trade is back")
    func notWritten() async throws {
        let chat = try await nurseChat(holdsTheDegree: true)
        try await change(chat, to: Self.dutch)
        chat.text = "Verpleeg"
        chat.changeLanguage()
        chat.cancelChange()
        #expect(chat.text == "Verpleeg")
        try await change(chat, to: Self.italian)
        #expect(chat.trade == .words("Infermiere/a"))
    }

    @Test("A job written stays in a chat taken up again and in a third language too")
    func theJobStaysLater() async throws {
        let first = try await nurseChat(holdsTheDegree: true)
        try await change(first, to: Self.dutch)
        first.write("Verpleegkundige")
        try await change(first, to: Self.english)
        #expect(first.trade == .key("coach.trades.notListed"))
        await first.settled()

        let next = newChat()
        await next.load()
        try await change(next, to: Self.italian)
        #expect(next.trade == .key("coach.trades.notListed"))
        #expect(next.reply(to: Self.job) == .texts([.words("Verpleegkundige")]))
    }

    // MARK: The trades a refresh brings or takes

    private static let baker = TradeEntry(
        trade: "baker", names: TradeNames(shown: "Bakker", aliases: []), isCurated: true)

    /// Lets the refresh held end, and waits until its trades were read.
    private func refresh(_ chat: CoachChatViewModel) async throws {
        let refresh = try #require(chat.lines.running)
        await coach.refreshGate.open()
        await refresh.value
    }

    @Test("A new chat with no trade refreshes its lines, and those that come open the way from the next question")
    func firstTradesArrive() async throws {
        await coach.refreshGate.close()
        let chat = try await dutchChat()
        chat.text = "Marta"
        let question = chat.question
        dutchTrades.give([Self.baker])
        try await refresh(chat)
        #expect(coach.refreshes.withLock { $0 } == [CoachFake.LinesRefresh(language: "nl", market: nil)])
        #expect(!chat.showsTrade, "Nothing moves over the question the person is at")
        #expect(chat.status == .asking && chat.question == question && chat.text == "Marta")

        chat.sendText()
        #expect(chat.showsTrade)
        chat.changeTrade()
        try await #require(chat.looking).value
        let search = try #require(chat.trades)
        await waitUntil("the trades") { search.state == .common }
        #expect(search.rows.map(\.name) == ["Bakker"])
    }

    @Test("A chat taken up again with no trade gets the first trades of a refresh too")
    func arriveInAChatTakenUp() async throws {
        let first = try await dutchChat()
        first.write("Marta Galli")
        await first.settled()
        await coach.refreshGate.close()
        let chat = newChat()
        await chat.load()
        await chat.reading?.value
        #expect(!chat.showsTrade)
        dutchTrades.give([Self.baker])
        try await refresh(chat)
        chat.write("Kok")
        #expect(chat.showsTrade)
    }

    @Test("A refresh that takes the trades away leaves the trade picked, whose tap opens the job")
    func tradesTakenAway() async throws {
        await coach.refreshGate.close()
        let trades = TradesFake([Self.nurse])
        let chat = newChat(italian: trades)
        await chat.load()
        chat.pick(Self.italian)
        let search = try #require(chat.trades)
        await waitUntil("the trades") { search.state == .common }
        search.pick(try #require(search.rows.first))
        chat.write("Marta Galli")
        try pickTheFirstName(in: chat)
        trades.give([])
        try await refresh(chat)
        chat.changeTrade()
        #expect(chat.trades == nil)
        try await #require(chat.looking).value
        #expect(chat.isChanging && chat.question?.key == "coach.question.roleForm")
    }

    @Test("A search open while its trades go away closes on the job, at the next letter typed")
    func takenAwayDuringASearch() async throws {
        await coach.refreshGate.close()
        let trades = TradesFake([Self.nurse])
        let chat = newChat(italian: trades)
        await chat.load()
        chat.pick(Self.italian)
        chat.trades?.goOnWithoutATrade()
        chat.write("Marta Galli")
        chat.write("Giostraia")
        chat.changeTrade()
        try await #require(chat.looking).value
        let search = try #require(chat.trades)
        await waitUntil("the trades") { search.state == .common }
        trades.give([])
        try await refresh(chat)
        #expect(chat.status == .choosingTrade && search.state == .common, "The rows shown stay")
        search.query = "i"
        await waitUntil("the job") { chat.status == .asking }
        #expect(chat.trades == nil && chat.isChanging && chat.text == "Giostraia")
    }

    // MARK: The count of the answers left out

    @Test("The names picked for the job are not told as left out, where it is asked again")
    func namesNotCounted() async throws {
        let chat = try await nurseChat(holdsTheDegree: false)
        #expect(chat.reply(to: "coach.question.roleWithout") == .texts([.words("Assistente familiare")]))
        try await ask(chat, for: Self.dutch)
        #expect(chat.leavesOut == 2, "The two qualifications")
        chat.changeAnyway()
        chat.pickForQuestions(Self.dutch)
        #expect(chat.question?.key == Self.job)
    }

    @Test("The name picked without the qualification is told where the job is not asked again")
    func nameCounted() async throws {
        let chat = try await nurseChat(holdsTheDegree: false)
        try await ask(chat, for: Self.english)
        // The English nurse asks for no degree, so the CV would name the nurse's job
        #expect(chat.leavesOut == 2, "The degree and that name")
    }
}
