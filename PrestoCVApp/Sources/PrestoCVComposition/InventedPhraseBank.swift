#if DEBUG
import Foundation
import PrestoCVWorkflowPorts
import TradeCVs

/// A phrase bank of a few invented trades in English, for the tests of the coach's search and for a look at it in
/// any market (#718), or a bank whose read never ends or fails. It exists in Debug builds only
/// (`ReleaseHygieneTests`) and is chosen by the composition from a launch argument (`LaunchFixtures`).
struct InventedPhraseBank: PhraseBanks, PhraseBankReading {
    /// Whether the read never ends.
    let isHeld: Bool
    /// Whether it holds no trade, whatever the market.
    var isEmpty = false
    /// Whether its files cannot be read, whatever the market.
    var isUnreadable = false

    /// A day stands for never: no test waits for it.
    static let hold = Duration.seconds(86_400)

    @concurrent
    func files(of market: Market) async -> [PhraseBankFile]? {
        do {
            if isHeld { try await Task.sleep(for: Self.hold) }
            if isEmpty { return [] }
            if isUnreadable { return nil }
            return [
                try .decoded(from: Self.file("curated", of: market, trades: Self.curated)),
                try .decoded(from: Self.file("open", of: market, trades: Self.open)),
            ]
        } catch {
            return nil   // cut short, or a mistake here, which `InventedPhraseBankTests` finds
        }
    }

    /// Its trades are for the search: the page of the lines has a fixture of its own, `InventedReadyLines`.
    @concurrent
    func namedFiles(of market: Market) async -> [NamedBankFile] { [] }

    private static func file(_ part: String, of market: Market, trades: [String]) -> Data {
        Data("""
            {"schema": 1, "market": "\(market.rawValue)", "part": "\(part)", "minimumBuild": 1,
             "trades": [\(trades.joined(separator: ","))],
             "lines": [{"id": "l", "section": "duty", "texts": ["Kept the place tidy."], "source": "prestocv"}]}
            """.utf8)
    }

    /// Enough common trades to reach under the keyboard; the nurse needs a qualification.
    private static let curated = [
        trade("bricklayer", "Bricklayer", also: ["Mason"]),
        trade("carpenter", "Carpenter", also: ["Joiner"]),
        trade("cleaner", "Cleaner", also: ["Housekeeper"]),
        trade("cook", "Cook", also: ["Chef", "Kitchen hand"]),
        trade("electrician", "Electrician", also: ["Wireman"]),
        trade("hairdresser", "Hairdresser", also: ["Stylist"]),
        trade("nurse", "Nurse", also: ["Staff nurse"], needs: "nursing-degree"),
        trade("plumber", "Plumber", also: ["Pipe fitter"]),
        trade("receptionist", "Receptionist", also: ["Front desk clerk"]),
        trade("sales-assistant", "Sales assistant", also: ["Shop assistant"]),
        trade("waiter", "Waiter or waitress", also: ["Server"]),
        trade("warehouse-worker", "Warehouse worker", also: ["Picker and packer"]),
    ]

    private static let open = [
        trade("cooker-assembler", "Cooker assembler", also: ["Stove fitter"]),
        trade("stock-specialist", "Raw materials stock specialist", also: ["Warehouse stock clerk"]),
    ]

    private static func trade(_ id: String, _ name: String, also others: [String], needs: String? = nil) -> String {
        let aliases = others.map { "\"\($0)\"" }.joined(separator: ",")
        let need = needs.map { "\"needs\": \"\($0)\", \"qualifications\": [\"\($0)\"]" } ?? "\"qualifications\": []"
        return """
            {"id": "\(id)", "names": {"shown": "\(name)", "aliases": [\(aliases)]}, "occupations": [], \(need),
             "lines": ["l"]}
            """
    }
}
#endif
