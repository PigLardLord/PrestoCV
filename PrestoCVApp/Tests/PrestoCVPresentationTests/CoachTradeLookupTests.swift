@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Synchronization
import Testing
import TradeCVs
import TradeCoach

@MainActor
@Suite("What the coach's chat knows of the trades")
struct CoachTradeLookupTests {
    private static let cook = TradeEntry(
        trade: "cook", names: TradeNames(shown: "Cuoco/a", aliases: []), isCurated: true, qualifications: [])
    private static let italian = ExportLanguage.preferred(["it"])
    private static let english = ExportLanguage.preferred(["en"])

    private let italianTrades: TradesFake
    private let englishTrades: TradesFake
    private let made = Made()

    /// The languages a search was made for, in order.
    private final class Made {
        var tags: [String] = []
    }

    init() {
        italianTrades = TradesFake([Self.cook])
        englishTrades = TradesFake([])
    }

    /// Over the Italian trades, or `trades` in their place; English has none.
    private func lookup(_ trades: TradesFake? = nil) -> CoachTradeLookup {
        CoachTradeLookup(language: Self.italian) { language in
            made.tags.append(language.tag)
            return language == Self.italian ? trades ?? italianTrades : englishTrades
        }
    }

    /// Waits until a search is held at the gate.
    private static func oneHeld(at gate: Gate) async {
        while await gate.waiting == 0, !Task.isCancelled { await Task.yield() }
    }

    // MARK: The search in use

    @Test("the search is made when it is first needed, once for as long as the language stays")
    func oneFinder() {
        let lookup = lookup()
        #expect(made.tags == [])
        _ = lookup.finderInUse()
        lookup.use(Self.italian)
        _ = lookup.finderInUse()
        #expect(made.tags == ["it"])

        lookup.use(Self.english)
        _ = lookup.finderInUse()
        #expect(lookup.language == Self.english && made.tags == ["it", "en"])
    }

    // MARK: Reading

    @Test("trades read say that there are some, and the trade stands above the answers")
    func someTrades() async throws {
        let lookup = lookup()
        #expect(lookup.hasTrades == nil && !lookup.showsTrade)
        lookup.read()
        try await #require(lookup.reading).value
        #expect(lookup.hasTrades == true && lookup.showsTrade)
    }

    @Test("a bank with no trade says so, and the trade stays away; what was known of another language stays")
    func noTrades() async throws {
        let lookup = lookup()
        lookup.read()
        try await #require(lookup.reading).value
        lookup.use(Self.english)
        #expect(lookup.hasTrades == nil)
        lookup.read()
        try await #require(lookup.reading).value
        #expect(lookup.hasTrades == false && !lookup.showsTrade)
        lookup.use(Self.italian)
        #expect(lookup.hasTrades == true)
    }

    @Test("a bank that cannot be read may have trades")
    func unreadable() async throws {
        let lookup = lookup(TradesFake([], isUnreadable: true))
        lookup.read()
        try await #require(lookup.reading).value
        #expect(lookup.hasTrades == true)
    }

    @Test("a reading whose language is left teaches nothing", .timeLimit(.minutes(1)))
    func languageLeftWhileReading() async throws {
        let lookup = lookup()
        await italianTrades.gate.close()
        lookup.read()
        let reading = try #require(lookup.reading)
        await Self.oneHeld(at: italianTrades.gate)
        lookup.use(Self.english)
        await italianTrades.gate.open()
        await reading.value
        #expect(lookup.hasTrades == nil && !lookup.showsTrade)
    }

    // MARK: The trade above the answers

    @Test("after a search the trade stands above the answers without trades too, from the next decision on")
    func searched() {
        let lookup = lookup()
        lookup.learn(hasTrades: false)
        lookup.decideOnTheTrade()
        #expect(!lookup.showsTrade)
        lookup.searched()
        #expect(!lookup.showsTrade)
        lookup.decideOnTheTrade()
        #expect(lookup.showsTrade)
    }

    // MARK: Reading again after a refresh

    @Test("a bank read again teaches its new trades, and moves nothing above the answers by itself")
    func readAgain() async {
        let trades = TradesFake([])
        let lookup = lookup(trades)
        _ = lookup.finderInUse()
        lookup.learn(hasTrades: false)
        trades.give([Self.cook])
        await lookup.readAgain(evenIfNotRead: false, learnsIf: { true })
        #expect(trades.readings.withLock { $0 } == 1)
        #expect(lookup.hasTrades == true && !lookup.showsTrade)
    }

    @Test("a bank not read yet is read after a refresh only when asked; else what was known of it is forgotten")
    func readAgainNotRead() async {
        let lookup = lookup()
        lookup.learn(hasTrades: false)
        await lookup.readAgain(evenIfNotRead: false, learnsIf: { true })
        #expect(made.tags == [] && lookup.hasTrades == nil)
        await lookup.readAgain(evenIfNotRead: true, learnsIf: { true })
        #expect(made.tags == ["it"] && lookup.hasTrades == true)
    }

    @Test("a bank read again teaches nothing to a chat that does not need it")
    func readAgainNotNeeded() async {
        let lookup = lookup()
        await lookup.readAgain(evenIfNotRead: true, learnsIf: { false })
        #expect(italianTrades.readings.withLock { $0 } == 1)
        #expect(italianTrades.asked.withLock { $0 } == [] && lookup.hasTrades == nil)
    }

    @Test("a bank read again teaches nothing once its language is left", .timeLimit(.minutes(1)))
    func languageLeftWhileReadingAgain() async {
        let lookup = lookup()
        await italianTrades.gate.close()
        let again = Task { await lookup.readAgain(evenIfNotRead: true, learnsIf: { true }) }
        await Self.oneHeld(at: italianTrades.gate)
        lookup.use(Self.english)
        await italianTrades.gate.open()
        await again.value
        #expect(lookup.hasTrades == nil)
        lookup.use(Self.italian)
        #expect(lookup.hasTrades == nil)
    }

    // MARK: Looking

    @Test("a look tells whether there are trades, and learns it", arguments: [true, false])
    func look(hasTrades: Bool) async throws {
        let lookup = lookup(TradesFake(hasTrades ? [Self.cook] : []))
        var told: [Bool] = []
        lookup.look { told.append($0) }
        try await #require(lookup.looking).value
        #expect(told == [hasTrades] && lookup.hasTrades == hasTrades)
    }

    @Test("of two looks only the last one tells", .timeLimit(.minutes(1)))
    func lookTwice() async throws {
        let lookup = lookup()
        var told: [String] = []
        await italianTrades.gate.close()
        lookup.look { _ in told.append("first") }
        let first = try #require(lookup.looking)
        lookup.look { _ in told.append("second") }
        await italianTrades.gate.open()
        await first.value
        try await #require(lookup.looking).value
        #expect(told == ["second"])
    }

    @Test("a look for a trade tells it from the bank of the other language, and the one in use stays")
    func lookForATrade() async throws {
        let lookup = lookup()
        lookup.use(Self.english)
        var told: [CoachStart] = []
        lookup.look(for: "cook", in: Self.italian) { told.append($0) }
        try await #require(lookup.translating).value
        #expect(told == [.trade(Self.cook)])
        #expect(lookup.language == Self.english && lookup.hasTrades == nil)
        lookup.use(Self.italian)
        #expect(lookup.hasTrades == true)
    }

    @Test("a trade the other bank does not have, or none, starts from no words", arguments: ["cook", nil])
    func lookForAMissingTrade(trade: String?) async throws {
        let lookup = lookup()
        var told: [CoachStart] = []
        lookup.look(for: trade, in: Self.english) { told.append($0) }
        try await #require(lookup.translating).value
        #expect(told == [.noTrade(searchedFor: "")])
        lookup.use(Self.english)
        #expect(lookup.hasTrades == false)
    }

    @Test("once the person does something else no look tells or learns anything", .timeLimit(.minutes(1)))
    func stopped() async throws {
        let lookup = lookup()
        var told = 0
        await italianTrades.gate.close()
        await englishTrades.gate.close()
        lookup.look { _ in told += 1 }
        lookup.look(for: nil, in: Self.english) { _ in told += 1 }
        lookup.stopLooking()
        await italianTrades.gate.open()
        await englishTrades.gate.open()
        try await #require(lookup.looking).value
        try await #require(lookup.translating).value
        #expect(told == 0 && lookup.hasTrades == nil)
        lookup.use(Self.english)
        #expect(lookup.hasTrades == nil)
    }
}
