import Foundation
import PrestoCVIntegration
import PrestoCVWorkflowPorts
import Synchronization
import Testing
import TradeCVs
import TradeCoach

/// The search of the trades over the phrase bank (#718): the market's files, read once.
@Suite("The search over the phrase bank")
struct FindTradeTests {
    private final class Banks: PhraseBanks {
        let files: [PhraseBankFile]?
        let asked = Mutex<[Market]>([])
        init(_ files: [PhraseBankFile]?) { self.files = files }

        func files(of market: Market) async -> [PhraseBankFile]? {
            asked.withLock { $0.append(market) }
            await Task.yield()
            return files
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
