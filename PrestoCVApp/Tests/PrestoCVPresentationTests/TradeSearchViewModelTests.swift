@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Synchronization
import Testing
import TradeCVs
import TradeCoach

/// The search of the trade a new chat starts from (#718), over the core's own index.
@MainActor
@Suite("The search of the trade")
struct TradeSearchViewModelTests {
    private static let entries = [
        TradeEntry(trade: "cook", names: TradeNames(shown: "Cuoco/a", aliases: ["Chef"]), isCurated: true),
        TradeEntry(trade: "nurse", names: TradeNames(shown: "Infermiere/a", aliases: []), isCurated: true,
                   needs: ["nursing-degree"]),
        TradeEntry(trade: "stoker", names: TradeNames(shown: "Fuochista", aliases: ["Cuocitore"])),
    ]
    private let finder = TradesFake(entries)

    /// A new chat at its search, once the trades are read.
    private func searching(
        _ finder: TradesFake
    ) async throws -> (coach: CoachFake, chat: CoachChatViewModel, search: TradeSearchViewModel) {
        let coach = CoachFake(trades: finder)
        let chat = coach.chat()
        await chat.load()
        let search = try #require(chat.trades)
        await waitUntil("the trades") { search.state != .reading }
        return (coach, chat, search)
    }

    private func type(_ text: String, in search: TradeSearchViewModel, until state: TradeSearchState) async {
        search.query = text
        await waitUntil("\(state) for \(text)") { search.state == state }
    }

    @Test("a new chat starts at the common trades, in the list's order")
    func common() async throws {
        let (_, chat, search) = try await searching(finder)
        #expect(chat.status == .choosingTrade)
        #expect(chat.question == nil)
        #expect(search.state == .common)
        #expect(search.rows.map(\.name) == ["Cuoco/a", "Infermiere/a"])
        #expect(search.ownWords == nil)
    }

    @Test("a chat left halfway never shows the search, also once its trades are read")
    func resumed() async throws {
        let coach = CoachFake(trades: finder)
        let first = coach.chat()
        await first.loadToTheQuestions()
        first.write("Marta Galli")
        await first.settled()

        let next = coach.chat()
        await next.load()

        #expect(next.status == .asking && next.trades == nil)
        await next.reading?.value
        #expect(next.status == .asking && next.trades == nil)
    }

    @Test("a chat that starts again after an unreadable session starts at the search")
    func startsAgain() async {
        let coach = CoachFake(trades: finder)
        coach.beginError.withLock { $0 = .unreadable }
        let chat = coach.chat()
        await chat.load()
        #expect(chat.status == .unreadable && chat.trades == nil)

        chat.startAgain()

        #expect(chat.status == .choosingTrade && chat.trades != nil)
    }

    @Test("the search stays as it is when the chat is loaded once more")
    func loadedTwice() async throws {
        let (_, chat, search) = try await searching(finder)
        await type("chef", in: search, until: .found)
        await chat.load()
        #expect(chat.trades === search && search.query == "chef")
    }

    @Test("another name shows only where it found the trade")
    func otherNames() async throws {
        let (_, _, search) = try await searching(finder)
        await type("cuoc", in: search, until: .found)
        #expect(search.rows.map(\.name) == ["Cuoco/a", "Fuochista"])
        #expect(search.rows.map(\.otherName) == [nil, "Cuocitore"])
    }

    @Test("a trade picked starts its questions, with its names for the role and then its qualification")
    func picks() async throws {
        let (coach, chat, search) = try await searching(finder)
        let row = try #require(search.rows.last)

        search.pick(row)
        search.goOnWithoutATrade()

        #expect(coach.starts.withLock { $0 } == [.trade(Self.entries[1])], "A second tap starts nothing")
        #expect(chat.status == .asking && chat.trades == nil)
        #expect(coach.saved.withLock { $0.isEmpty }, "Nothing is answered yet")
        chat.write("Marta Galli")
        guard case .pick(let options) = chat.question?.input else { Issue.record("no names to pick"); return }
        #expect(options.map(\.text) == [.words("Infermiere/a")])
        chat.pick(options[0])
        #expect(chat.question?.key == "coach.flag.nursing-degree")
    }

    @Test("with no match the text typed, without the spaces around it, is where the question on the work starts")
    func ownWords() async throws {
        let (_, chat, search) = try await searching(finder)
        await type("  addetto escape room ", in: search, until: .noMatch)
        #expect(search.rows.isEmpty)
        #expect(search.ownWords == "addetto escape room")

        search.goOnWithOwnWords()

        chat.write("Marta Galli")
        #expect(chat.question?.key == "coach.question.ownTrade")
        #expect(chat.text == "addetto escape room")
    }

    @Test("that no trade was found is told once, and again only after a search that found some")
    func tellsNoMatchOnce() async throws {
        let (_, _, search) = try await searching(finder)
        #expect(!search.announcesNoMatch)
        await type("xyz", in: search, until: .noMatch)
        #expect(search.announcesNoMatch)
        search.noMatchWasTold()

        let searches = finder.asked.withLock { $0.count }
        search.query = "xyzw"
        await waitUntil("the search of the next letter") { finder.asked.withLock { $0.count } > searches }
        await settle()
        #expect(search.state == .noMatch && !search.announcesNoMatch)

        await type("chef", in: search, until: .found)
        #expect(!search.announcesNoMatch)
        await type("xyz", in: search, until: .noMatch)
        #expect(search.announcesNoMatch)
        await type("chef", in: search, until: .found)
        #expect(!search.announcesNoMatch, "Trades found before it was told leave nothing to tell")
    }

    @Test("a trade that is not in the list starts the questions empty, whatever was typed")
    func notListed() async throws {
        let (coach, chat, search) = try await searching(finder)
        await type("cuoc", in: search, until: .found)
        search.goOnWithOwnWords()
        #expect(coach.starts.withLock { $0.isEmpty }, "The words found a trade")
        search.goOnWithoutATrade()
        #expect(coach.starts.withLock { $0 } == [.noTrade(searchedFor: "")])
        #expect(chat.status == .asking)
    }

    @Test("spaces and signs alone are nothing typed", arguments: ["   ", "\n", " - ", "«»"])
    func nothingTyped(text: String) async throws {
        let (_, _, search) = try await searching(finder)
        await type("xyz", in: search, until: .noMatch)
        await type(text, in: search, until: .common)
        #expect(search.ownWords == nil)
        #expect(finder.asked.withLock { $0 } == [nil, "xyz", nil])
    }

    @Test("with no trade at all the questions start by themselves, with no job proposed")
    func emptyBank() async throws {
        let (coach, chat, _) = try await searching(TradesFake([]))
        #expect(chat.status == .asking && chat.trades == nil)
        #expect(coach.starts.withLock { $0 } == [.noTrade(searchedFor: "")])
        #expect(chat.question?.key == "coach.question.name")
        chat.skip()
        #expect(chat.question?.key == "coach.question.ownTrade" && chat.text.isEmpty)
    }

    @Test("what was typed while an empty bank was read is proposed as the job")
    func typedBeforeAnEmptyBank() async throws {
        let empty = TradesFake([])
        await empty.gate.close()
        let coach = CoachFake(trades: empty)
        let chat = coach.chat()
        await chat.load()
        try #require(chat.trades).query = " Giostraio "
        await empty.gate.open()
        await waitUntil("the questions") { chat.status == .asking }
        #expect(coach.starts.withLock { $0 } == [.noTrade(searchedFor: "Giostraio")])
    }

    @Test("a way on taken before an empty bank is read starts the questions once")
    func goesOnBeforeAnEmptyBank() async throws {
        let empty = TradesFake([])
        await empty.gate.close()
        let coach = CoachFake(trades: empty)
        let chat = coach.chat()
        await chat.load()
        let search = try #require(chat.trades)
        search.goOnWithoutATrade()
        chat.write("Marta Galli")
        await empty.gate.open()
        await waitUntil("the read") { search.state != .reading }
        #expect(coach.starts.withLock { $0.count } == 1 && chat.turns.count == 1)
    }

    @Test("with a bank that could not be read the search stays, and what is typed goes on as the trade")
    func unreadableBank() async throws {
        let (coach, chat, search) = try await searching(TradesFake([], isUnreadable: true))
        #expect(chat.status == .choosingTrade)
        #expect(search.state == .nothingToSearch)
        #expect(search.rows.isEmpty && search.ownWords == nil)
        search.query = "Cuoco"
        #expect(search.ownWords == "Cuoco")
        search.goOnWithOwnWords()
        #expect(coach.starts.withLock { $0 } == [.noTrade(searchedFor: "Cuoco")])
        #expect(chat.status == .asking)
    }

    @Test("while the trades are read the person types and goes on, and only the newest text is searched after")
    func slowRead() async throws {
        await finder.gate.close()
        let coach = CoachFake(trades: finder)
        let chat = coach.chat()
        await chat.load()
        let search = try #require(chat.trades)
        await waitUntil("the read") { await finder.gate.waiting == 1 }
        for text in ["x", "xy", "xyz", "c", "ch", "chef"] { search.query = text }
        await settle()
        #expect(search.state == .reading && search.ownWords == nil)
        #expect(await finder.gate.waiting == 1, "One search at a time")

        await finder.gate.open()

        await waitUntil("the newest search") { search.state == .found }
        #expect(search.rows.map(\.name) == ["Cuoco/a"])
        #expect(finder.asked.withLock { $0 } == [nil, "chef"])
    }

    @Test("a chat can start with no trade before the trades are read")
    func goesOnWhileReading() async throws {
        await finder.gate.close()
        let chat = CoachFake(trades: finder).chat()
        await chat.loadToTheQuestions()
        #expect(chat.status == .asking)
        await finder.gate.open()
        await settle()
        #expect(chat.status == .asking && chat.trades == nil)
    }

    @Test("an older search that ends after a newer text never shows")
    func neverGoesBack() async throws {
        let (_, _, search) = try await searching(finder)
        await finder.gate.close()
        search.query = "infer"
        await waitUntil("the search") { await finder.gate.waiting == 1 }
        search.query = "chef"
        await finder.gate.releaseNewest()
        await waitUntil("the next search") { await finder.gate.waiting == 1 }
        #expect(search.state == .common, "What was shown stays until the newest search ends")
        #expect(search.rows.count == 2)

        await finder.gate.open()

        await waitUntil("the newest") { search.state == .found }
        #expect(search.rows.map(\.name) == ["Cuoco/a"])
    }
}
