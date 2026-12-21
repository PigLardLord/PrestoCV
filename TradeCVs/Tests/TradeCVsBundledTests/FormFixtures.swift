import Foundation
import TradeCVs
import TradeCVsBundled

/// A trade's form as JSON, with the tokens the tests give it: the flags and employer types are what a coach asks.
enum FormFixture {
    static func json(
        trade: String, market: String = "it-IT", shown: String = "Cuoco/a", aliases: [String] = [], flags: [String] = [],
        employerTypes: [String] = [], slots: [String] = [], roles: [String] = []
    ) -> Data {
        func list(_ words: [String]) -> String { "[" + words.map { "\"\($0)\"" }.joined(separator: ",") + "]" }
        func band(_ band: String, id: String) -> String {
            """
            {"band": "\(band)", "sentences": [{"id": "\(id)", "forms": [{"neutral": "Lavora da anni"}], "requires": [], "origin": "written", "source": "pilot"}]}
            """
        }
        return Data("""
            {"schemaVersion": 2, "trade": "\(trade)", "market": "\(market)", "language": "\(market.prefix(2))",
             "names": {"shown": "\(shown)", "aliases": \(list(aliases))},
             "vocabulary": {"acronyms": [], "slots": \(list(slots)), "flags": \(list(flags)), "roles": \(list(roles)),
                            "employerTypes": \(list(employerTypes))},
             "summary": [\(band("junior", id: "s1")), \(band("experienced", id: "s2")), \(band("senior", id: "s3"))],
             "roles": [], "skills": [], "norms": [],
             "provenance": {"promptVersion": "p1", "date": "2026-12-07", "inputsHash": "abc"}}
            """.utf8)
    }
}

/// A folder of forms in the temporary folder: `Forms/<market>/<trade>.json`, removed when the value goes away.
final class FormsFolder: @unchecked Sendable {
    let root: URL
    private let base: URL

    init() throws {
        base = FileManager.default.temporaryDirectory.appendingPathComponent("forms-" + UUID().uuidString)
        root = base.appendingPathComponent("Forms")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: base) }

    /// Writes `data` as the file `name` under the root, such as `it-IT/cook.json`.
    @discardableResult
    func write(_ name: String, _ data: Data) throws -> FormsFolder {
        let file = root.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file)
        return self
    }

    @discardableResult
    func write(_ name: String, _ text: String) throws -> FormsFolder { try write(name, Data(text.utf8)) }

    /// A form of a trade of a market, as its file.
    @discardableResult
    func form(_ trade: String, market: String = "it-IT", shown: String = "Cuoco/a", aliases: [String] = [], flags: [String] = [],
              employerTypes: [String] = []) throws -> FormsFolder {
        try write("\(market)/\(trade).json", FormFixture.json(
            trade: trade, market: market, shown: shown, aliases: aliases, flags: flags, employerTypes: employerTypes))
    }
}
