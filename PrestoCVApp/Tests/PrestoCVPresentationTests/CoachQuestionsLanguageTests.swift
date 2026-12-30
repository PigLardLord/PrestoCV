@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Testing
import TradeCVs
import TradeCoach

/// The coach's second question (#968): the language of its questions, asked when the CV is not in the app's.
@MainActor
@Suite("The language of the questions in the coach's chat")
struct CoachQuestionsLanguageTests {
    private static let italian = CoachLanguage(language: .preferred(["it"]), country: "IT")
    private static let english = CoachLanguage(language: .preferred(["en"]), country: "GB")
    private static let french = CoachLanguage(language: .preferred(["fr"]), country: "FR")

    private let coach = CoachFake()

    private func newChat(app: CoachLanguage = italian) -> CoachChatViewModel {
        CoachChatViewModel(
            coach: coach, language: app.language, languages: [Self.italian, Self.english, Self.french],
            makeTrades: { language in
                switch language.tag {
                case "it": TradesFake([CoachQuestionsLanguageTests.warehouse(
                    "Magazziniere/a", gendered: GenderedName(masculine: "Magazziniere", feminine: "Magazziniera"))])
                case "en": TradesFake([CoachQuestionsLanguageTests.warehouse("Warehouse worker")])
                default: TradesFake([])
                }
            }, words: { "\($1.tag)<\($0)>" }, ready: {})
    }

    private static func warehouse(_ name: String, gendered: GenderedName? = nil) -> TradeEntry {
        TradeEntry(
            trade: "warehouse-worker", names: TradeNames(shown: name, gendered: gendered, aliases: []), isCurated: true)
    }

    /// A chat with no trade of the list, up to its questions.
    private func chat(cv: CoachLanguage, questions: CoachLanguage? = nil) async -> CoachChatViewModel {
        let chat = newChat()
        await chat.load()
        chat.pick(cv)
        if let questions { chat.pickForQuestions(questions) }
        chat.trades?.goOnWithoutATrade()
        return chat
    }

    /// Changes the language of the CV, up to the notice or to what follows it.
    private func changeCV(of chat: CoachChatViewModel, to next: CoachLanguage) async throws {
        chat.changeLanguage()
        chat.pick(next)
        try await #require(chat.translating).value
    }

    // MARK: When it is asked

    @Test("With a CV in the app's language there is nothing to choose: the trade comes next")
    func appsOwn() async {
        let chat = newChat()
        await chat.load()
        chat.pick(Self.italian)
        #expect(chat.status == .choosingTrade && !chat.asksQuestionsLanguage && !chat.showsQuestionsLanguage)
        #expect(chat.footnote == .asWritten)
    }

    @Test("With a CV in another language it is asked before the trade, the CV's language first and then the app's")
    func asked() async {
        let chat = newChat()
        await chat.load()
        chat.pick(Self.english)
        #expect(chat.status == .choosingQuestionsLanguage && chat.trades == nil && !chat.isChanging)
        #expect(chat.questionsLanguages == [Self.english, Self.italian])
        #expect(chat.showsLanguage && !chat.showsQuestionsLanguage)
        #expect(chat.questionsLanguage == Self.italian.language, "Until it is chosen the chat is in the app's")

        chat.pickForQuestions(Self.english)
        #expect(chat.status == .choosingTrade && chat.questionsLanguage == Self.english.language)
        #expect(chat.footnote == .asWritten)
    }

    @Test("A tap on the CV's language in a new chat goes back to it, marked, and the app's then asks nothing more")
    func backToTheFirst() async {
        let chat = newChat()
        await chat.load()
        #expect(chat.markedLanguage == nil)
        chat.pick(Self.english)
        chat.changeLanguage()
        #expect(chat.status == .choosingLanguage && chat.markedLanguage == Self.english)
        chat.pick(Self.italian)
        #expect(chat.status == .choosingTrade && chat.questionsLanguage == Self.italian.language)
    }

    @Test("Questions in the app's language say that the answers are written in the CV's")
    func footnote() async {
        let chat = await chat(cv: Self.english, questions: Self.italian)
        #expect(chat.footnote == .write(in: Self.english.language))
        #expect(chat.questionFootnote == .write(in: Self.english.language))
        #expect(chat.showsQuestionsLanguage && chat.questionsLanguageInUse == Self.italian)
    }

    // MARK: The search

    @Test("The person's own words are a trade only in the CV's language", arguments: [true, false])
    func ownWords(inTheCVs: Bool) async throws {
        let chat = newChat()
        await chat.load()
        chat.pick(Self.english)
        chat.pickForQuestions(inTheCVs ? Self.english : Self.italian)
        let search = try #require(chat.trades)
        search.query = "Giostraia"
        await waitUntil("no match") { search.state == .noMatch }
        #expect(search.ownWords == (inTheCVs ? "Giostraia" : nil))
    }

    // MARK: Changed and kept

    @Test("Changed in the chat it moves nothing but the questions, and is kept with the answers")
    func changed() async throws {
        let chat = await chat(cv: Self.english, questions: Self.italian)
        chat.write("Marta Galli")
        chat.text = "Fork"
        let turns = chat.turns

        chat.changeQuestionsLanguage()
        #expect(chat.status == .choosingQuestionsLanguage && chat.isChanging && chat.showsProgress)
        #expect(chat.showsQuestionsLanguage && chat.question == nil)
        chat.pickForQuestions(Self.english)

        #expect(chat.status == .asking && chat.notice == nil && chat.turns == turns && chat.text == "Fork")
        #expect(chat.questionsLanguage == Self.english.language && chat.language == Self.english.language)
        await chat.settled()

        let next = newChat()
        await next.load()
        #expect(next.status == .asking && next.questionsLanguage == Self.english.language)
    }

    @Test("The same language, Annulla and a tap on an answer leave it as it was")
    func leftAsItWas() async throws {
        let chat = await chat(cv: Self.english, questions: Self.italian)
        chat.write("Marta Galli")
        await chat.settled()
        let writes = coach.saved.withLock { $0.count }

        chat.changeQuestionsLanguage()
        chat.pickForQuestions(Self.italian)
        #expect(chat.status == .asking && !chat.isChanging)
        chat.changeQuestionsLanguage()
        chat.cancelChange()
        #expect(chat.status == .asking && !chat.isChanging)
        chat.changeQuestionsLanguage()
        try chat.change("coach.question.name")
        #expect(chat.status == .asking && chat.isChanging && chat.question?.key == "coach.question.name")
        await chat.settled()
        #expect(coach.saved.withLock { $0.count } == writes && chat.questionsLanguage == Self.italian.language)
    }

    @Test("A chat taken up where the app is in the CV's language asks in it")
    func appInTheCVsLanguage() async {
        let first = await chat(cv: Self.english, questions: Self.italian)
        first.write("Marta Galli")
        await first.settled()
        let next = newChat(app: Self.english)
        await next.load()
        #expect(next.questionsLanguage == Self.english.language && !next.asksQuestionsLanguage)
    }

    @Test("Another language for the CV asks it again, and back to the app's it is gone")
    func followsTheCV() async throws {
        let chat = await chat(cv: Self.english, questions: Self.english)
        chat.write("Marta Galli")
        try await changeCV(of: chat, to: Self.french)
        #expect(chat.status == .choosingQuestionsLanguage && !chat.isChanging)
        #expect(chat.questionsLanguages == [Self.french, Self.italian])
        #expect(chat.questionsLanguage == Self.italian.language)
        chat.pickForQuestions(Self.french)
        #expect(chat.status == .asking && chat.questionsLanguage == Self.french.language)

        try await changeCV(of: chat, to: Self.italian)
        #expect(chat.status == .asking && chat.questionsLanguage == Self.italian.language)
        #expect(!chat.showsQuestionsLanguage)
    }

    // MARK: The answers left in the language before

    @Test("The answers written by the person are counted before the change, then marked until written again")
    func staying() async throws {
        let chat = await chat(cv: Self.italian)
        chat.write("Marta Galli")
        chat.write("Giostraia")
        chat.write("5")
        chat.write("Luna Park Rossi")
        try await changeCV(of: chat, to: Self.english)

        // The role alone: a name, a number and a company read the same in every language
        let notice = try #require(chat.notice)
        #expect(notice.leavesOut == 0 && notice.language == Self.english.language)
        #expect(notice.staying == [.init(language: Self.italian.language, count: 1)])
        #expect(chat.status == .choosingLanguage && chat.markedLanguage == Self.english)
        #expect(chat.language == Self.italian.language)

        chat.changeAnyway()
        chat.pickForQuestions(Self.italian)
        let marked = chat.turns.filter { $0.leftIn != nil }
        #expect(marked.map(\.leftIn) == [Self.italian.language])
        #expect(marked.first?.reply == .texts([.words("Giostraia")]))

        chat.change(try #require(marked.first))
        chat.write("Fairground worker")
        #expect(chat.turns.allSatisfy { $0.leftIn == nil })
    }

    @Test("Left as it was, the CV keeps its language and no answer is marked")
    func notTaken() async throws {
        let chat = await chat(cv: Self.italian)
        chat.write("Marta Galli")
        chat.write("Giostraia")
        try await changeCV(of: chat, to: Self.english)
        chat.cancelChange()
        #expect(chat.status == .asking && chat.notice == nil && chat.language == Self.italian.language)
        #expect(chat.turns.allSatisfy { $0.leftIn == nil })
    }

    @Test("The marks are there in a chat taken up again, and gone once the CV is back in their language")
    func marksKept() async throws {
        let first = await chat(cv: Self.italian)
        first.write("Marta Galli")
        first.write("Giostraia")
        try await changeCV(of: first, to: Self.english)
        first.changeAnyway()
        await first.settled()

        let next = newChat()
        await next.load()
        #expect(next.turns.map(\.leftIn) == [nil, Self.italian.language])
        try await changeCV(of: next, to: Self.italian)
        #expect(next.notice == nil && next.turns.allSatisfy { $0.leftIn == nil })
    }

    // MARK: What was written in which language

    /// A chat for a CV in Italian at the qualities, where the person picked one and added words of their own.
    private func chatWithOwnQuality() async throws -> CoachChatViewModel {
        let chat = await chat(cv: Self.italian)
        chat.write("Marta Galli")
        chat.skip(to: Self.qualities)
        chat.toggle(try #require(chat.picks.first))
        chat.text = "Colpo d'occhio"
        chat.sendPicks()
        return chat
    }

    private static let qualities = "coach.question.qualities"
    private static let goals = "coach.question.goals"

    private func mark(on key: String, in chat: CoachChatViewModel) -> String? {
        chat.turns.first { $0.question.key == key }?.leftIn?.tag
    }

    @Test("Another option beside the person's own words leaves them marked; without those words the mark goes")
    func ownWordsBesideAnOption() async throws {
        let chat = try await chatWithOwnQuality()
        try await changeCV(of: chat, to: Self.english)
        chat.changeAnyway()
        chat.pickForQuestions(Self.english)

        try chat.change(Self.qualities)
        chat.toggle(chat.picks[1])
        chat.sendPicks()
        #expect(chat.reply(to: Self.qualities) == .texts([
            .key("coach.quality.precision"), .key("coach.quality.reliability"), .words("Colpo d'occhio"),
        ]))
        #expect(mark(on: Self.qualities, in: chat) == "it")

        try chat.change(Self.qualities)
        chat.toggle(try #require(chat.picks.last))
        chat.sendPicks()
        #expect(mark(on: Self.qualities, in: chat) == nil)
    }

    @Test("An answer sent again as it was stays marked, in a chat taken up again too")
    func sentAgainUnchanged() async throws {
        let first = await chat(cv: Self.italian)
        first.write("Marta Galli")
        first.write("Giostraia")
        try await changeCV(of: first, to: Self.english)
        first.changeAnyway()
        first.pickForQuestions(Self.english)
        try first.change("coach.question.ownTrade")
        first.write(" \(first.text) ")
        #expect(mark(on: "coach.question.ownTrade", in: first) == "it")
        await first.settled()

        let next = newChat()
        await next.load()
        try next.change("coach.question.ownTrade")
        next.sendText()
        #expect(mark(on: "coach.question.ownTrade", in: next) == "it")
        try next.change("coach.question.ownTrade")
        next.text = ""
        next.sendText()
        #expect(next.reply(to: "coach.question.ownTrade") == .skipped)
        #expect(mark(on: "coach.question.ownTrade", in: next) == nil)
    }

    @Test("Each text keeps its own language when the CV changes it twice and goes back")
    func twiceAndBack() async throws {
        let chat = try await chatWithOwnQuality()
        try await changeCV(of: chat, to: Self.english)
        chat.changeAnyway()
        chat.pickForQuestions(Self.english)
        try chat.change(Self.qualities)
        chat.text = "Quick learner"
        chat.sendPicks()
        #expect(mark(on: Self.qualities, in: chat) == "it")

        try await changeCV(of: chat, to: Self.french)
        // One answer, in the language of its first words left
        #expect(chat.notice?.staying == [.init(language: Self.italian.language, count: 1)])
        chat.changeAnyway()
        chat.pickForQuestions(Self.french)
        #expect(mark(on: Self.qualities, in: chat) == "it")

        try await changeCV(of: chat, to: Self.italian)
        #expect(chat.notice?.staying == [.init(language: Self.english.language, count: 1)])
        chat.changeAnyway()
        #expect(mark(on: Self.qualities, in: chat) == "en")
    }

    @Test("What was half written before the change is marked when sent as it was, and not when written again",
          arguments: [true, false])
    func halfWritten(sentAsItWas: Bool) async throws {
        let chat = await chat(cv: Self.italian)
        chat.write("Marta Galli")
        chat.skip(to: Self.goals)
        chat.text = "Imparare a cucinare "
        try await changeCV(of: chat, to: Self.english)
        #expect(chat.notice == nil && chat.status == .choosingQuestionsLanguage)
        chat.pickForQuestions(Self.english)
        try await changeCV(of: chat, to: Self.french)
        chat.pickForQuestions(Self.french)
        #expect(chat.question?.key == Self.goals && chat.text == "Imparare a cucinare ")

        if !sentAsItWas { chat.text = "Apprendre la cuisine" }
        chat.sendText()
        #expect(mark(on: Self.goals, in: chat) == (sentAsItWas ? "it" : nil))
    }

    @Test("What was half written is not marked once the CV is back in its language")
    func halfWrittenAndBack() async throws {
        let chat = await chat(cv: Self.italian)
        chat.write("Marta Galli")
        chat.skip(to: Self.goals)
        chat.text = "Imparare a cucinare"
        try await changeCV(of: chat, to: Self.english)
        chat.pickForQuestions(Self.english)
        try await changeCV(of: chat, to: Self.italian)
        #expect(chat.question?.key == Self.goals && chat.text == "Imparare a cucinare")
        chat.sendText()
        #expect(chat.reply(to: Self.goals) == .texts([.words("Imparare a cucinare")]))
        #expect(mark(on: Self.goals, in: chat) == nil)
    }

    @Test("Words of their own added and not sent keep the voice of the language they were written in")
    func voiceOfHalfPicked() async throws {
        let chat = await chat(cv: Self.italian)
        chat.write("Marta Galli")
        chat.skip(to: Self.qualities)
        chat.write("Colpo d'occhio")
        try await changeCV(of: chat, to: Self.english)
        chat.pickForQuestions(Self.english)
        let own = try #require(chat.picks.last)
        #expect(own.text == .words("Colpo d'occhio"))
        #expect(chat.voice(of: own)?.tag == "it")
    }

    @Test("Words of their own added to a multiple pick and not sent are marked too once they are")
    func halfPicked() async throws {
        let chat = await chat(cv: Self.italian)
        chat.write("Marta Galli")
        chat.skip(to: Self.qualities)
        chat.write("Colpo d'occhio")
        try await changeCV(of: chat, to: Self.english)
        chat.pickForQuestions(Self.english)
        chat.toggle(try #require(chat.picks.first))
        chat.sendPicks()
        #expect(mark(on: Self.qualities, in: chat) == "it")
    }

    @Test("Each text is read with the voice of the language it is written in, and an option with the chat's")
    func voices() async throws {
        let chat = try await chatWithOwnQuality()
        try await changeCV(of: chat, to: Self.english)
        chat.changeAnyway()
        chat.pickForQuestions(Self.italian)
        let name = try #require(chat.turns.first)
        let quality = try #require(chat.turns.first { $0.question.key == Self.qualities })
        let skipped = try #require(chat.turns.first { $0.reply == .skipped })
        #expect(chat.voice(of: name) == Self.english.language, "Words with no mark are the CV's")
        #expect(chat.voice(of: quality) == Self.italian.language)
        #expect(chat.voice(of: skipped) == nil)
        #expect(chat.voice(of: [.key("coach.quality.precision")]) == nil)
        #expect(chat.voice(of: [.words("Warehouse worker")]) == Self.english.language)

        try chat.change(Self.qualities)
        chat.write("Patience")
        #expect(chat.picks.suffix(2).map { chat.voice(of: $0)?.tag } == ["it", "en"])
        #expect(chat.voice(of: try #require(chat.picks.first)) == nil)
    }

    @Test("A job skipped does not come back as the words searched in the language before")
    func skippedJob() async throws {
        let chat = newChat()
        await chat.load()
        chat.pick(Self.italian)
        let search = try #require(chat.trades)
        search.query = "Giostraia"
        await waitUntil("no match") { search.state == .noMatch }
        search.goOnWithOwnWords()
        chat.write("Marta Galli")
        #expect(chat.text == "Giostraia")
        chat.skip()
        try await changeCV(of: chat, to: Self.english)
        chat.pickForQuestions(Self.english)
        #expect(chat.reply(to: "coach.question.ownTrade") == .skipped)
        try chat.change("coach.question.ownTrade")
        #expect(chat.text.isEmpty)
    }

    @Test("A job in the person's own words is not replaced by the trade before, and is told as one to write again")
    func jobNotReplaced() async throws {
        let chat = newChat()
        await chat.load()
        chat.pick(Self.italian)
        let search = try #require(chat.trades)
        await waitUntil("the trades") { search.state != .reading }
        search.pick(try #require(search.rows.first))
        chat.write("Marta Galli")
        try await changeCV(of: chat, to: Self.french)
        chat.pickForQuestions(Self.french)
        chat.write("Magasinier")

        try await changeCV(of: chat, to: Self.english)
        #expect(chat.notice?.leavesOut == 0)
        #expect(chat.notice?.staying == [.init(language: Self.french.language, count: 1)])
        chat.changeAnyway()
        chat.pickForQuestions(Self.english)
        #expect(chat.trade == .key("coach.trades.notListed"))
        #expect(chat.reply(to: "coach.question.ownTrade") == .texts([.words("Magasinier")]))
    }

    @Test("Questions in the app's language follow it when it changes between two launches")
    func appChangesItsLanguage() async throws {
        let first = await chat(cv: Self.english, questions: Self.italian)
        first.write("Marta Galli")
        await first.settled()
        let next = newChat(app: Self.french)
        await next.load()
        #expect(next.questionsLanguage == Self.french.language && next.questionsLanguageInUse == Self.french)
        #expect(next.showsQuestionsLanguage && next.questionsLanguages == [Self.english, Self.french])
    }

    // MARK: The trade with no name in the new language

    @Test("A trade the new language does not have is asked in words, and its old name is said until it is answered")
    func leftJob() async throws {
        let chat = newChat()
        await chat.load()
        chat.pick(Self.italian)
        let search = try #require(chat.trades)
        await waitUntil("the trades") { search.state != .reading }
        search.pick(try #require(search.rows.first))
        chat.write("Marta Galli")
        guard case .pick(let names)? = chat.question?.input else { Issue.record("no names to pick"); return }
        chat.pick(try #require(names.first))

        try await changeCV(of: chat, to: Self.french)
        // The role is asked again at once: it is not told as left out
        #expect(chat.notice == nil && chat.status == .choosingQuestionsLanguage)
        chat.pickForQuestions(Self.italian)
        #expect(chat.question?.key == "coach.question.ownTrade" && chat.text.isEmpty)
        #expect(chat.questionFootnote == .writeJob(chosen: "Magazziniere/a", in: Self.french.language))
        #expect(chat.footnote == .write(in: Self.french.language))

        chat.write("Magasinier")
        #expect(chat.questionFootnote == .write(in: Self.french.language))
    }

    @Test("A name picked for a trade that has two names in the new language is asked again, and not told as left out")
    func nameAskedAgain() async throws {
        let chat = newChat()
        await chat.load()
        chat.pick(Self.english)
        chat.pickForQuestions(Self.italian)
        let search = try #require(chat.trades)
        await waitUntil("the trades") { search.state != .reading }
        search.pick(try #require(search.rows.first))
        chat.write("Marta Galli")
        guard case .pick(let names)? = chat.question?.input else { Issue.record("no name to pick"); return }
        chat.pick(try #require(names.first))

        try await changeCV(of: chat, to: Self.italian)
        #expect(chat.notice?.leavesOut == nil)
        #expect(chat.status == .asking && chat.trade == .words("Magazziniere/a"))
        guard case .pick(let asked)? = chat.question?.input else { Issue.record("the job is not asked again"); return }
        #expect(asked.map(\.text) == [.words("Magazziniere"), .words("Magazziniera")])
    }

    @Test("A job in the person's own words over a trade the new language does not have is told as left out")
    func ownWordsLeftOut() async throws {
        let trade = CoachStart.trade(Self.warehouse("Magazziniere/a"))
        var kept = coach.begin(
            from: trade, language: Self.italian.language.language, questions: Self.italian.language.language)
        kept = try coach.applying(.answer(.text("Marta Galli")), to: kept)
        kept = try coach.applying(.answer(.ownWords("Mulettista")), to: kept)
        coach.kept.withLock { $0 = kept }
        let chat = newChat()
        await chat.load()

        try await changeCV(of: chat, to: Self.french)
        #expect(chat.notice?.leavesOut == 1)
    }

    @Test("The options of a multiple pick are said in the chat's language, and an answer follows it when it changes")
    func optionsFollow() async throws {
        let chat = await chat(cv: Self.english, questions: Self.italian)
        chat.skip(to: "coach.question.qualities")
        chat.toggle(try #require(chat.picks.first))
        chat.sendPicks()
        guard case .texts(let texts)? = chat.reply(to: "coach.question.qualities"), case .key? = texts.first else {
            Issue.record("the pick is held by its key")
            return
        }
    }
}
