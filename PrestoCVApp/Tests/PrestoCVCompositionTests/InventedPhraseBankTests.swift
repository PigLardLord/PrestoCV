#if DEBUG
import Foundation
import PrestoCVIntegration
import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Testing
import TradeCVs
import TradeCoach
@testable import PrestoCVComposition

/// The invented trades of the fixture (#718): they read as a bank's files do, and reach the coach's search.
@MainActor
@Suite("The invented phrase bank")
struct InventedPhraseBankTests {
    @Test("Its files read in every market, with common trades, another name and a qualification to ask for",
          arguments: Market.allCases)
    func reads(market: Market) async throws {
        let finder = FindTrade(banks: InventedPhraseBank(isHeld: false), market: market)

        guard case .common(let common) = await finder.find(nil) else { Issue.record("no common trade"); return }
        #expect(common.count > 10)
        let nurse = try #require(common.first { $0.trade == "nurse" })
        #expect(nurse.needs.allSatisfy { TokenKinds.standard.flags[$0] != nil } && !nurse.needs.isEmpty)
        guard case .matches(let chefs) = await finder.find("chef") else { Issue.record("no match"); return }
        #expect(chefs.map(\.otherName) == ["Chef"])
    }

    @Test("A composition's new chat searches the bank it was given")
    func reachesTheChat() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let counter = CompositionTests.CompileCounter()
        let composition = try CompositionTests.ready(await Composition.make(CompositionTests.inputs(
            paths, compileRules: CompositionTests.counting(counter), gate: .debug,
            makePhraseBanks: { _ in InventedPhraseBank(isHeld: false) })))
        let screens = composition.screens
        let shell = screens.makeShell(
            list: screens.makeCVList(untitled: "", barUntitled: "", barNewCV: "", numbered: { title, _ in title }),
            firstRun: screens.makeFirstRun(), copyTitle: { $0 }, fileNamePattern: { _ in "%@" },
            coachWords: { key, _ in key }, languageComesBefore: { $0.tag < $1.tag },
            clipboard: NoClipboard(), support: supportStub)
        #expect(shell.showCoach() == .left)
        let chat = try #require(shell.coach)

        await chat.load()

        #expect(chat.status == .choosingLanguage)
        chat.pick(try #require(chat.languages.first))
        let search = try #require(chat.trades)
        while search.state == .reading { await Task.yield() }
        #expect(search.state == .common)
        search.pick(try #require(search.rows.first { $0.name == "Nurse" }))
        #expect(chat.status == .asking)
    }
}
#endif
