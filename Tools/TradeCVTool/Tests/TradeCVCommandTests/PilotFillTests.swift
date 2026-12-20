import Foundation
import Testing
import TradeCVCommand

/// The two Italian pilot CVs of #507 (`Fixtures/forms`), the invented people of their trades (`Fixtures/people`), the
/// entry of the Italian EUR-Lex list that names the cook's one norm (`Fixtures/norms`, for the check `fill` runs
/// first), and what `trade-cv fill` printed for each person before the filler kept gaps (`Fixtures/filled`, #850).
/// Those outputs are the pilot's renders, made with `trade-cv fill <form> --answers <person> --seed <person's file
/// name> --norms <the list>`: only a change meant to change what the pilot prints may make them again.
enum PilotFiles {
    static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Fixtures")

    /// A fixture by its path under `Fixtures`.
    static func read(_ path: String) throws -> Data {
        try Data(contentsOf: folder.appendingPathComponent(path))
    }
}

/// One invented person of a pilot trade, by the file name that is also their seed.
struct PilotPerson: Sendable, CustomTestStringConvertible {
    let trade: String
    let id: String

    var testDescription: String { id }

    static let all: [PilotPerson] = ["cook", "maintenance-technician"].flatMap { trade in
        (1...12).map { PilotPerson(trade: trade, id: "invented-\(trade)-\(String(format: "%02d", $0))") }
    }
}

@Suite("The pilot's filled CVs")
struct PilotFillTests {
    @Test("Fill prints each pilot CV for each invented person of its trade byte for byte as before gaps were kept",
          arguments: PilotPerson.all)
    func pilotOutputIsUnchanged(person: PilotPerson) throws {
        let before = PilotFiles.folder.appendingPathComponent("filled/\(person.trade)/\(person.id).json")
        let printedBefore = try String(contentsOf: before, encoding: .utf8)

        let outcome = TradeCVCommand.run(
            ["fill", "forms/\(person.trade).it-IT.json", "--answers", "people/\(person.trade)/\(person.id).json",
             "--seed", person.id, "--norms", "norms/it-IT.eur-lex.json"],
            reading: PilotFiles.read)

        #expect(outcome.status == 0 && outcome.standardError.isEmpty, "the pilot CV passes: \(outcome.standardError)")
        #expect(outcome.standardOutput == printedBefore, "the pilot's render of \(person.id) is unchanged")
    }
}
