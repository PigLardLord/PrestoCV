import PrestoCVCoreTestSupport
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Testing
import TradeCVs
import TradeCoach

/// The question on what the job is called, for a trade with one name for everybody ("iOS developer"): a choice with one
/// option is no choice, so the name stands in the field, to send as it is or to change.
@MainActor
@Suite("A trade with one name in the coach's chat")
struct CoachOneNameTests {
    private nonisolated static let developer = TradeEntry(
        trade: "ios-developer", names: TradeNames(shown: "iOS developer", aliases: []), isCurated: true)
    private nonisolated static let sameForBoth = TradeEntry(
        trade: "electrician",
        names: TradeNames(
            shown: "Elettricista",
            gendered: GenderedName(masculine: "Elettricista", feminine: "Elettricista"), aliases: []),
        isCurated: true)
    private nonisolated static let twoNames = TradeEntry(
        trade: "warehouse-worker",
        names: TradeNames(
            shown: "Magazziniere/a",
            gendered: GenderedName(masculine: "Magazziniere", feminine: "Magazziniera"), aliases: []),
        isCurated: true)

    private let coach = CoachFake()

    /// A chat of that trade, at the question on what the job is called.
    private func chat(of trade: TradeEntry, or other: TradeEntry? = nil) async throws -> CoachChatViewModel {
        let chat = CoachChatViewModel(
            coach: coach, language: .preferred(["it"]),
            languages: [CoachLanguage(language: .preferred(["it"]), country: "IT")],
            makeTrades: { _ in TradesFake([trade, other].compactMap(\.self)) },
            words: { "\($1.tag)<\($0)>" }, ready: {}, clock: ManualClock(), pause: .seconds(1))
        await chat.load()
        let search = try #require(chat.trades)
        await waitUntil("the trades") { search.state != .reading }
        search.pick(try #require(search.rows.first { $0.name == trade.names.shown }))
        chat.write("Marta Galli")
        #expect(chat.question?.key == Self.key)
        return chat
    }

    private static let key = "coach.question.roleForm"

    private func role(in chat: CoachChatViewModel) throws -> CoachTurn {
        try #require(chat.turns.first { $0.question.key == Self.key })
    }

    private var kept: Answer? { coach.saved.withLock { $0.last?.session.answer(for: .roleForm) } }

    @Test("The only name stands in the field, to change or to send", arguments: [
        (developer, "iOS developer"), (sameForBoth, "Elettricista"),
    ])
    func nameInTheField(trade: TradeEntry, name: String) async throws {
        let chat = try await chat(of: trade)

        #expect(chat.question?.input == .field(.jobTitle))
        #expect(chat.text == name)
        #expect(chat.canSendText)
    }

    @Test("The name sent as it is stays the trade's name")
    func sentAsItIs() async throws {
        let chat = try await chat(of: Self.developer)

        chat.sendText()

        #expect(chat.reply(to: Self.key) == .texts([.words("iOS developer")]))
        #expect(chat.question?.key != Self.key && chat.problem == nil)
        await chat.settled()
        #expect(kept == .choice(.roleName(.shown)))
    }

    @Test("The name changed is the person's own, and opens again as they wrote it")
    func changed() async throws {
        let chat = try await chat(of: Self.developer)

        chat.write("Senior iOS Developer")

        #expect(chat.reply(to: Self.key) == .texts([.words("Senior iOS Developer")]))
        await chat.settled()
        #expect(kept == .ownWords("Senior iOS Developer"))
        chat.change(try role(in: chat))
        #expect(chat.isChanging && chat.text == "Senior iOS Developer")
        chat.write("iOS developer")
        await chat.settled()
        #expect(kept == .choice(.roleName(.shown)))
    }

    @Test("The name sent as it is opens again in the field")
    func openedAgain() async throws {
        let chat = try await chat(of: Self.developer)
        chat.sendText()

        chat.change(try role(in: chat))

        #expect(chat.isChanging && chat.question?.input == .field(.jobTitle) && chat.text == "iOS developer")
    }

    @Test("Spaces around the name change nothing")
    func spacesAround() async throws {
        let chat = try await chat(of: Self.developer)
        chat.write("  iOS developer ")
        await chat.settled()
        #expect(kept == .choice(.roleName(.shown)))
    }

    @Test("Another way to write the same name is the person's own")
    func otherCapitals() async throws {
        let chat = try await chat(of: Self.developer)
        chat.write("iOS Developer")
        await chat.settled()
        #expect(kept == .ownWords("iOS Developer"))
    }

    @Test("The field emptied has the name again once another answer was looked at")
    func emptied() async throws {
        let chat = try await chat(of: Self.developer)
        chat.text = " "

        chat.change(try #require(chat.turns.first))
        chat.cancelChange()

        #expect(chat.question?.key == Self.key && chat.text == "iOS developer")
    }

    @Test("The answer emptied counts as skipped, and the name is there again")
    func answerEmptied() async throws {
        let chat = try await chat(of: Self.developer)
        chat.write("Senior iOS Developer")

        chat.change(try role(in: chat))
        chat.write("")

        #expect(!chat.isChanging && chat.problem == nil)
        await chat.settled()
        #expect(kept == nil)
        chat.change(try role(in: chat))
        #expect(chat.text == "iOS developer")
    }

    @Test("What is half written in it waits while another answer is changed")
    func halfWritten() async throws {
        let chat = try await chat(of: Self.developer)
        chat.text = "Lead iOS"

        chat.change(try #require(chat.turns.first))
        chat.cancelChange()

        #expect(chat.question?.key == Self.key && chat.text == "Lead iOS")
    }

    @Test("Another trade starts from its own name, whatever was in the field for the one before",
          arguments: ["iOS developer", "Lead iOS"])
    func anotherTrade(written: String) async throws {
        let chat = try await chat(of: Self.developer, or: Self.sameForBoth)
        chat.text = written

        chat.changeTrade()
        let search = try #require(chat.trades)
        await waitUntil("the trades") { search.state != .reading }
        search.pick(try #require(search.rows.first { $0.name == "Elettricista" }))

        #expect(chat.question?.key == Self.key && chat.trade == .words("Elettricista"))
        #expect(chat.text == "Elettricista")
    }

    @Test("Another language starts from the name the trade has there")
    func anotherLanguage() async throws {
        let german = TradeEntry(
            trade: "ios-developer", names: TradeNames(shown: "iOS-Entwickler", aliases: []), isCurated: true)
        let italian = CoachLanguage(language: .preferred(["it"]), country: "IT")
        let other = CoachLanguage(language: .preferred(["de"]), country: "DE")
        let chat = CoachChatViewModel(
            coach: coach, language: .preferred(["it"]), languages: [italian, other],
            makeTrades: { TradesFake([$0.tag == "de" ? german : Self.developer]) },
            words: { "\($1.tag)<\($0)>" }, ready: {}, clock: ManualClock(), pause: .seconds(1))
        await chat.load()
        chat.pick(italian)
        let search = try #require(chat.trades)
        await waitUntil("the trades") { search.state != .reading }
        search.pick(try #require(search.rows.first))
        chat.write("Marta Galli")
        #expect(chat.text == "iOS developer")

        chat.changeLanguage()
        chat.pick(other)
        await chat.translating?.value
        if chat.notice != nil { chat.changeAnyway() }
        if chat.status == .choosingQuestionsLanguage { chat.pickForQuestions(italian) }

        #expect(chat.question?.key == Self.key && chat.text == "iOS-Entwickler")
    }

    @Test("Two names stay two answers to tap")
    func twoNames() async throws {
        let chat = try await chat(of: Self.twoNames)

        guard case .pick(let names)? = chat.question?.input else { Issue.record("no names to pick"); return }
        #expect(names.map(\.text) == [.words("Magazziniere"), .words("Magazziniera")])
        #expect(chat.text.isEmpty)
    }
}
