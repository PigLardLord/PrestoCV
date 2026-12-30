import DiagnosticLoggingTestSupport
import Foundation
import PrestoCVCoachFiles
import PrestoCVWorkflowPorts
import Testing
import TradeCVs
import TradeCVsBundled
import TradeCoach

@Suite("The phrase bank the coach searches: the files the app bundles (#718)")
struct BundledCoachBanksTests {
    /// The bank of the app's own bundle.
    private let logger = RecordingLogger()
    private var bundled: BundledCoachBanks { BundledCoachBanks(banks: BundledPhraseBanks(), logger: logger) }

    @Test("Italy has sixteen trades, all common, each with ready lines and found by its own name")
    func italy() async throws {
        let search = TradeSearch(try #require(await bundled.files(of: .italy)).entries())
        #expect(search.common.count == 16)
        #expect(search.count == 16)
        for entry in search.common {
            let found = search.results(for: entry.names.shown)
            #expect(found.contains { $0.entry.trade == entry.trade }, "\(entry.names.shown)")
        }
        #expect(logger.entries("coach.banks.unreadable").isEmpty)
    }

    @Test("The lines of a CV come from the files of the search, each with the hash of its bytes",
          arguments: [Market.italy, .ireland, .unitedKingdom, .france])
    func namedFiles(market: Market) async throws {
        let named = await bundled.namedFiles(of: market)
        #expect(named.map(\.file) == (await bundled.files(of: market)))
        for file in named {
            let bytes = try #require(await BundledPhraseBanks().data(of: file.file.part, in: market))
            #expect(file.hash.hex == SHA256.hex(bytes))
        }
    }

    @Test("The other markets have no file, which is no fault",
          arguments: Market.allCases.filter { $0 != .italy && $0.languageTag != "en" })
    func otherMarkets(market: Market) async {
        #expect(await bundled.files(of: market) == [])
        #expect(logger.entries("coach.banks.unreadable").isEmpty)
    }

    @Test("A file that does not read is left out and logged by count, and the other is still given")
    func unreadable() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("coach-banks-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let curated = try #require(await BundledPhraseBanks().data(of: .curated, in: .italy))
        try curated.write(to: folder.appendingPathComponent("it-IT.curated.json"))
        try Data("[]".utf8).write(to: folder.appendingPathComponent("it-IT.open.json"))
        try Data("[]".utf8).write(to: folder.appendingPathComponent("fr-FR.curated.json"))
        let banks = BundledCoachBanks(banks: BundledPhraseBanks(root: folder), logger: logger)

        #expect(await banks.files(of: .italy)?.map(\.part) == [.curated])
        #expect(logger.entry("coach.banks.unreadable")?.fields.first?.value == .count(1))
        #expect(await banks.namedFiles(of: .italy).map(\.file.part) == [.curated])
        #expect(await banks.namedFiles(of: .france).isEmpty)
        #expect(await banks.files(of: .france) == nil, "A market whose one file does not read is not one with none")
        #expect(await banks.files(of: .germany) == [])
        #expect(logger.entries("coach.banks.unreadable").count == 4, "Each reading says it")
    }

    @Test("A bundle without the folder is a failure, not an empty market, and is logged")
    func missingFolder() async {
        let gone = FileManager.default.temporaryDirectory.appendingPathComponent("no-banks-\(UUID().uuidString)")
        let banks = BundledCoachBanks(banks: BundledPhraseBanks(root: gone), logger: logger)
        #expect(await banks.files(of: .italy) == nil)
        #expect(logger.entry("coach.banks.unreadable")?.fields.first?.value == .count(1))
    }
}
