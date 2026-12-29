import Foundation
@testable import PrestoCVIntegration
import PrestoCVWorkflowPorts
import Synchronization
import Testing
import TradeCVs
import TradeCoach

/// The search of the trades over the phrase bank (#718): the market's files, read once.
@Suite("The search over the phrase bank")
struct FindTradeTests {
    private final class Banks: PhraseBanks {
        private let files: Mutex<[PhraseBankFile]?>
        let asked = Mutex<[Market]>([])
        /// While it is true, a reading waits.
        let isHeld = Mutex(false)
        init(_ files: [PhraseBankFile]?) { self.files = Mutex(files) }
        func give(_ next: [PhraseBankFile]?) { files.withLock { $0 = next } }

        func files(of market: Market) async -> [PhraseBankFile]? {
            asked.withLock { $0.append(market) }
            repeat { await Task.yield() } while isHeld.withLock { $0 }
            return files.withLock { $0 }
        }
    }

    private static func file(_ part: String, id: String, name: String, alias: String) throws -> PhraseBankFile {
        try .decoded(from: Data("""
            {"schema": 1, "market": "it-IT", "part": "\(part)", "minimumBuild": 1,
             "trades": [{"id": "\(id)", "names": {"shown": "\(name)", "aliases": ["\(alias)"]}, "occupations": [],
                         "qualifications": [], "lines": ["l"]}],
             "lines": [{"id": "l", "section": "duty", "texts": ["Lavoro."], "source": "prestocv"}]}
            """.utf8))
    }

    private let banks: Banks

    init() throws {
        banks = Banks([
            try Self.file("open", id: "stoker", name: "Fuochista", alias: "Cuocitore"),
            try Self.file("curated", id: "cook", name: "Cuoco/a", alias: "Chef"),
        ])
    }

    @Test("with nothing typed it gives the trades with curated lines alone")
    func common() async {
        guard case .common(let trades) = await FindTrade(banks: banks, market: .italy).find(nil) else {
            Issue.record("no common trade"); return
        }
        #expect(trades.map(\.trade) == ["cook"])
    }

    @Test("it finds the trades of both files, with the other name that found each")
    func matches() async {
        let finder = FindTrade(banks: banks, market: .italy)
        guard case .matches(let trades) = await finder.find("cuoc") else { Issue.record("no match"); return }
        #expect(trades.map(\.entry.trade) == ["cook", "stoker"])
        #expect(trades.map(\.otherName) == [nil, "Cuocitore"])
        #expect(await finder.find("xyz") == .matches([]))
    }

    @Test("it gives the trade of an id, from either file")
    func byID() async {
        let finder = FindTrade(banks: banks, market: .italy)
        #expect(await finder.trade("stoker")?.names.shown == "Fuochista")
        #expect(await finder.trade("cook")?.isCurated == true)
        #expect(await finder.trade("cuoco") == nil)
    }

    @Test("it reads its market's files once, however many searches come together")
    func readsOnce() async {
        let finder = FindTrade(banks: banks, market: .germany)
        async let first = finder.find(nil)
        async let second = finder.find("chef")
        async let third = finder.find("cuoc")
        _ = await (first, second, third)
        #expect(banks.asked.withLock { $0 } == [.germany])
    }

    @Test("told to read again, it finds the bank's new trades and no longer the ones it lost; until then the old ones")
    func readsAgain() async throws {
        let finder = FindTrade(banks: banks, market: .italy)
        _ = await finder.find(nil)
        banks.give([try Self.file("curated", id: "baker", name: "Panettiere", alias: "Fornaio")])
        #expect(await finder.find("panettiere") == .matches([]))
        await finder.readAgain()
        guard case .common(let trades) = await finder.find(nil) else { Issue.record("no common trade"); return }
        #expect(trades.map(\.trade) == ["baker"])
        #expect(await finder.find("cuoco") == .matches([]))
    }

    @Test("read again, a bank that could not be read gives its trades, and one that has none any more has none")
    func readsAgainAfterAFailure() async throws {
        let failing = Banks(nil)
        let finder = FindTrade(banks: failing, market: .italy)
        #expect(await finder.find(nil) == .unreadable)
        failing.give([try Self.file("curated", id: "baker", name: "Panettiere", alias: "Fornaio")])
        await finder.readAgain()
        #expect(await finder.trade("baker") != nil)
        failing.give([])
        await finder.readAgain()
        #expect(await finder.find(nil) == .nothingToSearch)
    }

    @Test("while it reads again, a search is answered at once from what was read before")
    func searchesWhileReadingAgain() async throws {
        let finder = FindTrade(banks: banks, market: .italy)
        let answer = await finder.find(nil)
        let made = await finder.index
        banks.isHeld.withLock { $0 = true }
        let reading = Task { await finder.readAgain() }
        while banks.asked.withLock({ $0.count }) < 2 { await Task.yield() }

        // Before the search: over an index still being made it would wait for the reading held here
        let index = await finder.index
        if index != made { banks.isHeld.withLock { $0 = false } }
        #expect(index == made)
        #expect(await finder.find(nil) == answer)

        banks.isHeld.withLock { $0 = false }
        await reading.value
        #expect(await finder.index != made)
    }

    @Test("told to read again before its first search, it reads nothing until one comes")
    func readsAgainBeforeTheFirst() async {
        let finder = FindTrade(banks: banks, market: .italy)
        await finder.readAgain()
        #expect(banks.asked.withLock { $0 }.isEmpty)
    }

    @Test("a market with no file has nothing to search, typed or not")
    func empty() async {
        let finder = FindTrade(banks: Banks([]), market: .italy)
        #expect(await finder.find(nil) == .nothingToSearch)
        #expect(await finder.find("cuoco") == .nothingToSearch)
    }

    @Test("a market whose files could not be read is not one with no trade")
    func unreadable() async {
        let finder = FindTrade(banks: Banks(nil), market: .italy)
        #expect(await finder.find(nil) == .unreadable)
        #expect(await finder.find("cuoco") == .unreadable)
        #expect(await finder.trade("cook") == nil)
    }

    @Test("With no market, when none speaks the CV's language, there is nothing to search")
    func noMarket() async {
        #expect(await FindTrade(banks: InEveryMarket(), market: nil).find(nil) == .nothingToSearch)
    }

    /// Fails the test when it is read.
    private struct InEveryMarket: PhraseBanks {
        func files(of market: Market) async -> [PhraseBankFile]? {
            Issue.record("no market's files are read")
            return []
        }
    }
}
