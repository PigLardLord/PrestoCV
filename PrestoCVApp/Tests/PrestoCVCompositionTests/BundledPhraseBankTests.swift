#if DEBUG
import DiagnosticLoggingTestSupport
import Foundation
import PrestoCVCoachFiles
import PrestoCVPresentation
import Testing
import TradeCVs
import TradeCVsBundled
@testable import PrestoCVComposition

/// The coach's search over the files the app bundles (#718), from the composition a launch makes to the chat's first
/// question. Debug builds only, as the composition offers the coach there without a store's answer.
@MainActor
@Suite("The bundled phrase bank in the coach's search")
struct BundledPhraseBankTests {
    /// A new chat of a composition over a bank, once its search has read it, on a phone set to `market`.
    private func search(
        in market: Market, over makePhraseBanks: @escaping Composition.MakePhraseBanks,
        _ body: (CoachChatViewModel, TradeSearchViewModel) async throws -> Void
    ) async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let counter = CompositionTests.CompileCounter()
        let composition = try CompositionTests.ready(await Composition.make(CompositionTests.inputs(
            paths, compileRules: CompositionTests.counting(counter), gate: .debug,
            appLanguage: .preferred([market.languageTag]), region: String(market.rawValue.suffix(2)),
            makePhraseBanks: makePhraseBanks)))
        let screens = composition.screens
        let shell = screens.makeShell(
            list: screens.makeCVList(untitled: "", barUntitled: "", barNewCV: "", numbered: { title, _ in title }),
            firstRun: screens.makeFirstRun(), copyTitle: { $0 }, fileNamePattern: { _ in "%@" },
            coachWords: { key, _ in key }, languageComesBefore: { $0.tag < $1.tag },
            support: supportStub)
        #expect(shell.showCoach() == .left)
        let chat = try #require(shell.coach)
        await chat.load()
        #expect(chat.status == .choosingLanguage)
        chat.pick(try #require(chat.languages.first))
        let search = try #require(chat.trades)
        while search.state == .reading { await Task.yield() }
        try await body(chat, search)
    }

    @Test("In Italy a new chat offers the sixteen trades, and one picked starts its questions")
    func italy() async throws {
        try await search(in: .italy, over: Composition.bundledPhraseBanks(logger:)) { chat, search in
            #expect(search.state == .common)
            #expect(search.rows.count == 16)
            search.pick(try #require(search.rows.first))
            #expect(chat.status == .asking)
        }
    }

    @Test("Where English is spoken a new chat offers the developers and the tester, and one picked starts its questions",
          arguments: Market.allCases.filter { $0.languageTag == "en" })
    func english(market: Market) async throws {
        try await search(in: market, over: Composition.bundledPhraseBanks(logger:)) { chat, search in
            #expect(search.state == .common)
            #expect(search.rows.count == 5)
            search.pick(try #require(search.rows.first))
            #expect(chat.status == .asking)
        }
    }

    @Test("In another market there is no trade to search, and the questions start by themselves",
          arguments: Market.allCases.filter { $0 != .italy && $0.languageTag != "en" })
    func otherMarkets(market: Market) async throws {
        try await search(in: market, over: Composition.bundledPhraseBanks(logger:)) { chat, _ in
            #expect(chat.status == .asking && chat.trades == nil)
            #expect(chat.question?.key == "coach.question.name")
        }
    }

    @Test("With a file that does not read, the person's own words start the questions all the same")
    func unreadable() async throws {
        let logger = RecordingLogger()
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("banks-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data("[]".utf8).write(to: folder.appendingPathComponent("it-IT.curated.json"))
        let banks = BundledCoachBanks(banks: BundledPhraseBanks(root: folder), logger: logger)
        try await search(in: .italy, over: { _ in banks }) { chat, search in
            try goesOnWithOwnWords(chat, search)
        }
        #expect(logger.entry("coach.banks.unreadable") != nil, "The file was there, and was read")
    }

    private func goesOnWithOwnWords(_ chat: CoachChatViewModel, _ search: TradeSearchViewModel) throws {
        #expect(search.state == .nothingToSearch)
        #expect(search.rows.isEmpty)
        search.query = "falegname"
        #expect(search.ownWords == "falegname")
        search.goOnWithOwnWords()
        #expect(chat.status == .asking)
    }
}
#endif
