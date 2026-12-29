@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Testing
import TradeCVs
import TradeCoach

/// The coach's first question (#968): the language of the CV, asked before the trade and changed from the chat. That of
/// the questions has its own tests (`CoachQuestionsLanguageTests`).
@MainActor
@Suite("The language of the CV in the coach's chat")
struct CoachLanguageQuestionTests {
    private static let nurse = TradeEntry(
        trade: "nurse", names: TradeNames(shown: "Infermiere/a", aliases: []), isCurated: true,
        needs: ["nursing-degree"], qualifications: ["bls-d"])
    private static let englishNurse = TradeEntry(
        trade: "nurse", names: TradeNames(shown: "Nurse", aliases: []), isCurated: true, qualifications: ["bls-d"])
    private static let italian = CoachLanguage(language: .preferred(["it"]), country: "IT")
    private static let english = CoachLanguage(language: .preferred(["en"]), country: "GB")
    /// A language that has no trade of its own.
    private static let dutch = CoachLanguage(language: .preferred(["nl"]), country: nil)

    private let coach = CoachFake()
    private let englishTrades = TradesFake([englishNurse])

    private func newChat(of languages: [CoachLanguage] = [italian, english, dutch]) -> CoachChatViewModel {
        CoachChatViewModel(
            coach: coach, language: .preferred(["it"]), languages: languages,
            makeTrades: { [englishTrades] language in
                switch language.tag {
                case "it": TradesFake([Self.nurse])
                case "en": englishTrades
                default: TradesFake([])
                }
            }, words: { "\($1.tag)<\($0)>" }, ready: {})
    }

    private func pickTheNurse(in chat: CoachChatViewModel) async throws {
        let search = try #require(chat.trades)
        await waitUntil("the trades") { search.state != .reading }
        search.pick(try #require(search.rows.first))
    }

    /// An Italian nurse's chat with the name, the role, the degree and the other qualification answered.
    private func answered() async throws -> CoachChatViewModel {
        let chat = newChat()
        await chat.load()
        chat.pick(Self.italian)
        try await pickTheNurse(in: chat)
        chat.write("Marta Galli")
        guard case .pick(let names)? = chat.question?.input else { Issue.record("no names to pick"); return chat }
        chat.pick(try #require(names.first))
        chat.answer(yes: true)
        chat.answer(yes: true)
        await chat.settled()
        return chat
    }

    private var writes: Int { coach.saved.withLock { $0.count } }

    @Test("A new chat asks for the language first, and the trades searched are those of the one picked")
    func asksFirst() async throws {
        let chat = newChat()
        await chat.load()
        #expect(chat.status == .choosingLanguage && !chat.isChanging)
        #expect(chat.trades == nil && chat.question == nil && chat.trade == nil)
        #expect(chat.languages == [Self.italian, Self.english, Self.dutch])

        chat.pick(Self.english)
        chat.pickForQuestions(Self.italian)
        #expect(chat.status == .choosingTrade)
        try await pickTheNurse(in: chat)

        #expect(chat.trade == .words("Nurse") && chat.language == Self.english.language)
        #expect(coach.cvLanguages.withLock { $0 } == ["en"])
    }

    @Test("The progress stays while the language is asked again from the chat, and a new chat has none")
    func progress() async throws {
        let chat = newChat()
        await chat.load()
        #expect(!chat.showsProgress)
        chat.pick(Self.english)
        #expect(!chat.showsProgress)
        chat.pickForQuestions(Self.italian)
        try await pickTheNurse(in: chat)
        let (position, total) = (chat.position, chat.total)
        #expect(chat.showsProgress && total > 1)

        chat.changeLanguage()

        #expect(chat.status == .choosingLanguage && chat.showsProgress)
        #expect(chat.position == position && chat.total == total)
    }

    @Test("Read again before an answer, the question stays")
    func loadedAgain() async {
        let chat = newChat()
        await chat.load()
        await chat.load()
        #expect(chat.status == .choosingLanguage)
    }

    @Test("With one language there is nothing to ask, and the chat starts from the trade")
    func oneLanguage() async {
        let chat = newChat(of: [Self.italian])
        await chat.load()
        #expect(chat.status == .choosingTrade && !chat.asksLanguage)
        chat.trades?.goOnWithoutATrade()
        chat.changeLanguage()
        #expect(chat.status == .asking)
    }

    /// A new chat for a CV in Dutch, which goes to its questions by itself.
    private func dutchChat() async -> CoachChatViewModel {
        let chat = newChat()
        await chat.load()
        chat.pick(Self.dutch)
        chat.pickForQuestions(Self.dutch)
        await waitUntil("the questions") { chat.status == .asking }
        return chat
    }

    @Test("A language with no trades goes straight to the questions, with no job proposed")
    func noTrades() async throws {
        let chat = await dutchChat()
        #expect(chat.trades == nil && chat.language == Self.dutch.language)
        #expect(chat.trade == .key("coach.trades.notListed") && chat.question?.key == "coach.question.name")
        #expect(coach.starts.withLock { $0 } == [.noTrade(searchedFor: "")])
    }

    @Test("Once the trades are read behind the question, a language with none never opens the search",
          arguments: [true, false])
    func neverOpensTheSearch(inTheAppsLanguage: Bool) async throws {
        let chat = CoachChatViewModel(
            coach: coach, language: (inTheAppsLanguage ? Self.dutch : Self.italian).language,
            languages: [Self.italian, Self.dutch],
            makeTrades: { TradesFake($0.tag == "it" ? [Self.nurse] : []) }, words: { key, _ in key }, ready: {})
        await chat.load()
        if !inTheAppsLanguage { chat.pick(Self.dutch) }
        try await #require(chat.reading).value
        if inTheAppsLanguage { chat.pick(Self.dutch) } else { chat.pickForQuestions(Self.dutch) }
        #expect(chat.status == .asking && chat.trades == nil, "With no search in between")
    }

    @Test("Another language picked instead of one with no trades opens its search")
    func anotherLanguageInstead() async throws {
        let chat = newChat()
        await chat.load()
        chat.pick(Self.dutch)
        try await #require(chat.reading).value
        chat.changeLanguage()
        chat.pick(Self.italian)
        #expect(chat.status == .choosingTrade)
    }

    @Test("Where there are no trades a tap on the trade opens the job the person wrote, never the search")
    func changesTheJob() async throws {
        let chat = await dutchChat()
        chat.changeTrade()
        try await #require(chat.looking).value
        #expect(chat.status == .asking && !chat.isChanging, "The job is still to be asked")
        #expect(chat.question?.key == "coach.question.name")

        chat.write("Marta Galli")
        try chat.change("coach.question.name")
        chat.changeTrade()
        try await #require(chat.looking).value
        #expect(!chat.isChanging && chat.question?.key == "coach.question.ownTrade")

        chat.write("Kok")
        chat.text = "1"
        chat.changeTrade()
        try await #require(chat.looking).value
        #expect(chat.status == .asking && chat.isChanging && chat.trades == nil)
        #expect(chat.question?.key == "coach.question.ownTrade" && chat.text == "Kok")
        chat.cancelChange()
        #expect(!chat.isChanging && chat.text == "1")
    }

    @Test("Writing while the trades are looked for leaves the trade as it is")
    func writesWhileItLooks() async throws {
        let chat = newChat()
        await chat.load()
        chat.pick(Self.english)
        chat.pickForQuestions(Self.english)
        chat.trades?.goOnWithoutATrade()
        await englishTrades.gate.close()
        chat.changeTrade()
        let looking = try #require(chat.looking)
        chat.text = "M"
        await englishTrades.gate.open()
        await looking.value
        #expect(chat.status == .asking && !chat.isChanging && chat.text == "M")
    }

    @Test("From a language with no trades to one that has some, the trade can be searched")
    func searchesAfterNoTrades() async throws {
        let chat = await dutchChat()
        chat.write("Marta Galli")
        try await change(chat, to: Self.english)
        chat.changeTrade()
        try await #require(chat.looking).value
        #expect(chat.status == .choosingTrade && chat.isChanging)
        try await pickTheNurse(in: chat)
        #expect(chat.trade == .words("Nurse"))
        #expect(chat.reply(to: "coach.question.name") == .texts([.words("Marta Galli")]))
    }

    @Test("A session that cannot be read starts again from the language")
    func startsAgain() async {
        coach.beginError.withLock { $0 = .unreadable }
        let chat = newChat()
        await chat.load()
        #expect(chat.status == .unreadable)
        chat.startAgain()
        #expect(chat.status == .choosingLanguage)
    }

    @Test("A chat taken up again goes on in its language, without asking")
    func takenUpAgain() async throws {
        let first = newChat()
        await first.load()
        first.pick(Self.english)
        first.pickForQuestions(Self.italian)
        try await pickTheNurse(in: first)
        first.write("Marta Galli")
        await first.settled()

        let next = newChat()
        await next.load()
        #expect(next.status == .asking && next.language == Self.english.language)
    }

    @Test("Another language keeps the trade, under its name there, and the answers both ask for")
    func changes() async throws {
        let chat = try await answered()
        let (turns, before) = (chat.turns, writes)
        chat.text = "1"

        chat.changeLanguage()
        #expect(chat.status == .choosingLanguage && chat.isChanging && chat.question == nil && chat.turns == turns)
        chat.pick(Self.english)
        await waitUntil("the count") { chat.leavesOut != nil }

        // The degree alone, which is a question of the Italian market
        #expect(chat.leavesOut == 1 && chat.warning != nil)
        #expect(chat.status == .choosingLanguage && chat.language == Self.italian.language)
        await chat.settled()
        #expect(writes == before, "Nothing is kept before the person decides")

        chat.changeAnyway()
        #expect(chat.status == .choosingQuestionsLanguage && !chat.isChanging && chat.notice == nil)
        chat.pickForQuestions(Self.italian)

        #expect(chat.status == .asking && !chat.isChanging && chat.leavesOut == nil)
        #expect(chat.language == Self.english.language && chat.trade == .words("Nurse"))
        #expect(chat.reply(to: "coach.question.name") == .texts([.words("Marta Galli")]))
        #expect(chat.reply(to: "coach.question.roleForm") == .texts([.words("Nurse")]))
        #expect(chat.reply(to: "coach.flag.bls-d") == .yes)
        #expect(chat.reply(to: "coach.flag.nursing-degree") == nil)
        #expect(chat.text == "1", "What was half written stays")
        await chat.settled()
        #expect(coach.saved.withLock { $0.last?.language.tag } == "en")
    }

    @Test("After the language changed, the trade is searched in the new one")
    func searchesInTheNewLanguage() async throws {
        let chat = try await answered()
        chat.changeLanguage()
        chat.pick(Self.english)
        await waitUntil("the count") { chat.leavesOut != nil }
        chat.changeAnyway()
        chat.pickForQuestions(Self.english)
        chat.changeTrade()
        await chat.looking?.value
        let search = try #require(chat.trades)
        await waitUntil("the trades") { search.state == .common }
        #expect(search.rows.map(\.name) == ["Nurse"])
    }

    @Test("In a language without that trade the person writes it, and starts from no name of the other language")
    func tradeOfOneMarket() async throws {
        let chat = try await answered()
        chat.changeLanguage()
        chat.pick(Self.dutch)
        await waitUntil("the count") { chat.leavesOut != nil }
        chat.changeAnyway()
        chat.pickForQuestions(Self.dutch)
        #expect(chat.trade == .key("coach.trades.notListed"))
        #expect(chat.question?.key == "coach.question.ownTrade" && chat.text.isEmpty)
    }

    @Test("A trade that a language does not have is back once the language that has it is")
    func tradeComesBack() async throws {
        let chat = try await answered()
        try await change(chat, to: Self.dutch)
        #expect(chat.trade == .key("coach.trades.notListed"))
        try await change(chat, to: Self.english)
        #expect(chat.trade == .words("Nurse"))
        try await change(chat, to: Self.dutch)
        try await change(chat, to: Self.italian)
        #expect(chat.trade == .words("Infermiere/a"))
        #expect(chat.reply(to: "coach.question.name") == .texts([.words("Marta Galli")]))
    }

    @Test("A trade the person gave up does not come back with the language")
    func tradeGivenUp() async throws {
        let chat = try await answered()
        try await change(chat, to: Self.dutch)
        try await change(chat, to: Self.italian)
        chat.changeTrade()
        let search = try #require(chat.trades)
        await waitUntil("the trades") { search.state == .common }
        search.goOnWithoutATrade()
        if chat.leavesOut != nil { chat.changeAnyway() }
        try await change(chat, to: Self.english)
        try await change(chat, to: Self.italian)
        #expect(chat.trade != .words("Infermiere/a"))
    }

    @Test("The options picked go into the CV in its language, not in the app's")
    func wordsOfTheCV() async throws {
        let chat = newChat()
        await chat.load()
        chat.pick(Self.english)
        chat.pickForQuestions(Self.italian)
        try await pickTheNurse(in: chat)
        while chat.status == .asking, let question = chat.question {
            if question.key == "coach.question.qualities" {
                chat.toggle(try #require(chat.picks.first))
                chat.sendPicks()
            } else {
                chat.skip()
            }
        }
        await waitUntil("the CV") { chat.status == .finished }
        let skills = try #require(chat.result?.cv.sections.skills.map(\.name))
        #expect(!skills.isEmpty && skills.allSatisfy { $0.hasPrefix("en<") }, "\(skills)")
    }

    @Test("A chat kept in another variety of a language offered marks that one, and a tap on it changes nothing")
    func varietyInUse() async throws {
        let portuguese = CoachLanguage(language: .preferred(["pt-PT"]), country: "PT")
        let first = newChat(of: [portuguese, Self.english])
        await first.load()
        first.pick(portuguese)
        first.trades?.goOnWithoutATrade()
        first.write("Marta Galli")
        await first.settled()

        let offered = CoachLanguage(language: .preferred(["pt"]), country: "PT")
        let next = newChat(of: [Self.italian, offered])
        await next.load()
        #expect(next.languageInUse == offered)
        next.changeLanguage()
        next.pick(offered)
        #expect(next.status == .asking && next.language == portuguese.language)
    }

    /// Changes the language and takes the change, with the answers it leaves out.
    private func change(_ chat: CoachChatViewModel, to next: CoachLanguage) async throws {
        chat.changeLanguage()
        chat.pick(next)
        try await #require(chat.translating).value
        if chat.notice != nil { chat.changeAnyway() }
        // Asked in the CV's language, where it is not the app's
        if chat.status == .choosingQuestionsLanguage { chat.pickForQuestions(next) }
        #expect(chat.status == .asking && chat.language == next.language)
    }

    @Test("With no answer in the person's own words the answers all stay, and the language changes at once")
    func withoutATrade() async {
        let chat = newChat()
        await chat.load()
        chat.pick(Self.italian)
        chat.trades?.goOnWithoutATrade()
        chat.write("Marta Galli")
        let turns = chat.turns
        chat.changeLanguage()
        chat.pick(Self.english)
        await waitUntil("the change") { chat.status == .choosingQuestionsLanguage }
        #expect(chat.notice == nil && chat.turns == turns && chat.language == Self.english.language)
    }

    @Test("Annulla and the same language leave everything as it was")
    func leavesIt() async throws {
        let chat = try await answered()
        chat.text = "1"
        let (turns, question, before) = (chat.turns, chat.question, writes)

        chat.changeLanguage()
        chat.cancelChange()
        #expect(chat.status == .asking && !chat.isChanging && chat.question == question && chat.text == "1")

        chat.changeLanguage()
        chat.pick(Self.italian)
        #expect(chat.status == .asking && chat.turns == turns && chat.text == "1")

        chat.changeLanguage()
        chat.pick(Self.english)
        await waitUntil("the count") { chat.leavesOut != nil }
        chat.cancelChange()
        #expect(chat.status == .asking && chat.leavesOut == nil && chat.turns == turns)
        #expect(chat.language == Self.italian.language)
        await chat.settled()
        #expect(writes == before)
    }

    @Test("Annulla while the trade is looked for in the other language stops the change")
    func cancelsWhileItLooks() async throws {
        let chat = try await answered()
        let turns = chat.turns
        await englishTrades.gate.close()
        chat.changeLanguage()
        chat.pick(Self.english)
        let looking = try #require(chat.translating)
        chat.cancelChange()
        await englishTrades.gate.open()
        await looking.value
        #expect(chat.status == .asking && chat.leavesOut == nil && chat.turns == turns)
        #expect(chat.language == Self.italian.language)
    }

    @Test("While the language is asked again, a tap on an answer or on the trade opens that one")
    func otherAnswersOpen() async throws {
        let chat = try await answered()
        chat.changeLanguage()
        try chat.change("coach.question.name")
        #expect(chat.status == .asking && chat.isChanging && chat.question?.key == "coach.question.name")

        chat.changeLanguage()
        chat.changeTrade()
        #expect(chat.status == .choosingTrade && chat.isChanging)
        chat.cancelChange()
        #expect(chat.status == .asking && !chat.isChanging)
    }
}
