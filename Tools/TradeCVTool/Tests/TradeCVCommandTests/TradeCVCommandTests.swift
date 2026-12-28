import Foundation
import Testing
import TradeCVCommand

/// The files a run may read, by path: a small Italian tiler, its norm list and a person's answers. Each line of the
/// tiler has three wordings; the one a test pins for `persona-1` is the one its seed picks.
enum ToolFiles {
    /// One band of the summary: one sentence with three wordings.
    static func band(_ band: String, id: String) -> String {
        """
        {"band": "\(band)", "sentences": [{"id": "\(id)", "forms": [{"neutral": "Posa piastrelle da {anni} anni."},
          {"neutral": "Lavora come piastrellista da {anni} anni."},
          {"neutral": "Da {anni} anni riveste pavimenti e pareti."}],
          "requires": [], "origin": "model", "source": "model"}]}
        """
    }

    static func cv(role: String = #"{"neutral": "Posa di pavimenti in gres"}"#, extra: String = "") -> Data {
        Data("""
            {"schemaVersion": 2, "trade": "piastrellista", "market": "it-IT", "language": "it",
             "names": {"shown": "Piastrellista", "aliases": ["posatore", "posatrice"]},
             "vocabulary": {"slots": ["anni"], "flags": [], "roles": [], "employerTypes": [], "acronyms": []},
             "summary": [\(band("junior", id: "s1")), \(band("experienced", id: "s2")), \(band("senior", id: "s3"))],
             "roles": [{"id": "r1", "forms": [{"neutral": "Pavimentazione con lastre di gres"}, \(role),
                 {"neutral": "Messa in opera di pavimenti in gres"}], "requires": [], "origin": "model",
                 "source": "model"\(extra)},
               {"id": "r2", "forms": [{"masculine": "Posatore esperto", "feminine": "Posatrice esperta"},
                 {"masculine": "Posatore attento", "feminine": "Posatrice attenta"},
                 {"masculine": "Piastrellista scrupoloso", "feminine": "Piastrellista scrupolosa"}], "requires": [],
                "origin": "model", "source": "model"}],
             "skills": [{"id": "k1", "name": "Taglio delle piastrelle", "requires": [], "origin": "model", "source": "model"}],
             "norms": [{"list": "elenco-prova", "id": "N-1", "title": "Posa di piastrelle", "name": "Norma N-1", "requires": []}],
             "provenance": {"promptVersion": "p1", "date": "2026-12-07", "inputsHash": "abc"}}
            """.utf8)
    }

    /// The tiler of `cv()` working for firms and for families, with `names` as the name of the job at a family.
    static func named(_ names: String) -> Data {
        Data(String(decoding: cv(), as: UTF8.self)
            .replacingOccurrences(of: #""employerTypes": []"#, with: #""employerTypes": ["impresa", "famiglia"]"#)
            .replacingOccurrences(of: #""names": "#, with: #""roleNames": {"famiglia": \#(names)}, "names": "#).utf8)
    }

    /// A file of the phrase bank with one trade: a line for everyone and one that needs a qualification.
    static func bank(source: String) -> Data {
        Data("""
            {"schema": 1, "market": "it-IT", "part": "curated", "minimumBuild": 1,
             "trades": [{"id": "tiler", "names": {"shown": "Piastrellista", "aliases": []}, "occupations": [],
                         "qualifications": ["scaffolding"], "lines": ["it.tiler.p1", "it.tiler.r1"]}],
             "lines": [{"id": "it.tiler.p1", "section": "profile", "texts": ["{years|anno|anni} di esperienza."],
                        "source": "prestocv"},
                       {"id": "it.tiler.r1", "section": "duty", "texts": ["Montaggio dei ponteggi."],
                        "needs": "scaffolding", "source": "\(source)"}]}
            """.utf8)
    }

    static let list = Data("""
        {"market": "it-IT", "list": "elenco-prova", "date": "2026-12-01", "entries": [{"id": "N-1", "title": "Posa di piastrelle", "url": "https://example.org/N-1", "name": "Norma N-1"}]}
        """.utf8)
    static let germanList = Data("""
        {"market": "de-DE", "list": "liste-probe", "date": "2026-12-01", "entries": [{"id": "N-2", "title": "Fliesenlegen", "url": "https://example.org/N-2", "name": "Norm N-2"}]}
        """.utf8)
    static let answers = Data("""
        {"trade": "piastrellista", "gender": "feminine", "band": "junior", "slots": {"anni": "3"}, "goals": ["Lavorare in grandi cantieri"],
         "qualities": ["Precisione"]}
        """.utf8)

    static let all: [String: Data] = [
        "cv.json": cv(),
        "fact.json": cv(role: #"{"neutral": "Posa di pavimenti Marazzi"}"#),
        "digit.json": cv(role: #"{"neutral": "Posa di 200 metri al giorno"}"#),
        "unknown-key.json": cv(extra: #", "note": "a key the form does not have""#),
        "named.json": named(#"{"shown": "Artigiano/artigiana", "masculine": "Artigiano", "feminine": "Artigiana"}"#),
        "named-as-the-trade.json": named(#"{"shown": "Piastrellista"}"#),
        "list.json": list,
        "german.json": germanList,
        "list-with-year.json": Data("""
            {"market": "it-IT", "list": "elenco-prova", "date": "2026-12-01",
             "entries": [{"id": "N-1", "title": "Posa di piastrelle", "url": "https://example.org/N-1", "year": 2020}]}
            """.utf8),
        "answers.json": answers,
        "family.json": Data(#"{"trade": "piastrellista", "gender": "feminine", "employerTypes": ["famiglia"]}"#.utf8),
        // A junior who skipped the years: the one summary sentence of the band needs them.
        "no-years.json": Data(#"{"trade": "piastrellista", "gender": "feminine", "band": "junior"}"#.utf8),
        "nickname.json": Data(#"{"nickname": "Ninni"}"#.utf8),
        "bank.json": bank(source: "prestocv"),
        "regulated.json": Data("""
            {"schema": 1, "market": "it-IT", "part": "curated", "minimumBuild": 1,
             "trades": [{"id": "nurse", "names": {"shown": "Infermiere/a", "aliases": []}, "occupations": [],
                         "needs": "nursing-degree", "qualifications": ["nursing-degree"], "lines": ["it.nurse.p1"]}],
             "lines": [{"id": "it.nurse.p1", "section": "profile", "texts": ["Esperienza in reparto."],
                        "source": "prestocv"}]}
            """.utf8),
        "nurse.json": Data(#"{"trade": "nurse"}"#.utf8),
        "tiler.json": Data(#"{"trade": "tiler", "flags": ["scaffolding"]}"#.utf8),
        "bank-unknown-source.json": bank(source: "https://example.org"),
    ]

    struct Missing: Error {
        let path: String
    }

    /// The reader a run gets: a file of `all`, or an error for any other path.
    static func read(_ path: String) throws -> Data {
        // A file one byte over the limit, as a stub: no run needs a real one.
        if path == "huge.json" { return Data(count: TradeCVCommand.maximumFileBytes + 1) }
        guard let data = all[path] else { throw Missing(path: path) }
        return data
    }
}

/// The text before the first colon of each line printed: the severity, place and kind of a fault, or the count line.
func heads(of output: String) -> [String] {
    output.split(separator: "\n").map { String($0.split(separator: ":", maxSplits: 1)[0]) }
}

/// Arguments, what the run prints on standard output (the heads of its lines), a text its standard error holds, and its
/// status.
struct CommandRow: Sendable, CustomTestStringConvertible {
    let name: String
    let arguments: [String]
    let heads: [String]
    let error: String
    let status: Int32

    var testDescription: String { name }

    static let rows: [CommandRow] = [
        CommandRow(
            name: "a CV with a warning only passes", arguments: ["check", "cv.json", "--norms", "list.json"],
            heads: ["warning roles.r2 onlyGendered", "errors 0, warnings 1"], error: "", status: 0),
        CommandRow(
            name: "a CV that states a fact is refused", arguments: ["check", "fact.json", "--norms", "list.json"],
            heads: ["error roles.r1 statesAFact", "warning roles.r2 onlyGendered", "errors 1, warnings 1"], error: "",
            status: 1),
        CommandRow(
            name: "without a list, the norm the CV names is on none", arguments: ["check", "cv.json"],
            heads: ["warning roles.r2 onlyGendered", "error norms[0] normNotOnList", "errors 1, warnings 1"], error: "",
            status: 1),
        CommandRow(
            name: "several lists after --norms", arguments: ["check", "cv.json", "--norms", "german.json", "list.json"],
            heads: ["warning roles.r2 onlyGendered", "errors 0, warnings 1"], error: "", status: 0),
        CommandRow(
            name: "a job named at a workplace as the trade is refused",
            arguments: ["check", "named-as-the-trade.json", "--norms", "list.json"],
            heads: ["error roleNames.famiglia sameAsTheTrade", "warning roles.r2 onlyGendered", "errors 1, warnings 1"],
            error: "", status: 1),
        CommandRow(
            name: "a CV the form refuses names the field", arguments: ["check", "unknown-key.json", "--norms", "list.json"],
            heads: [], error: "roles[0].note", status: 1),
        CommandRow(
            name: "a list the form refuses names the field", arguments: ["check", "cv.json", "--norms", "list-with-year.json"],
            heads: [], error: "entries[0].year", status: 1),
        CommandRow(
            name: "answers the form refuses name the field",
            arguments: ["fill", "cv.json", "--answers", "nickname.json", "--seed", "persona-1", "--norms", "list.json"], heads: [],
            error: "nickname", status: 1),
        CommandRow(
            name: "a file of the bank is counted by trade", arguments: ["bank", "bank.json"],
            heads: ["tiler", "it-IT curated"], error: "", status: 0),
        CommandRow(
            name: "a file of the bank the reader refuses names the field",
            arguments: ["bank", "bank-unknown-source.json"],
            heads: [], error: "lines[1].source", status: 1),
        CommandRow(
            name: "a file that cannot be read is named", arguments: ["check", "missing.json"], heads: [],
            error: "missing.json", status: 1),
        CommandRow(
            name: "fill refuses a CV that states a fact",
            arguments: ["fill", "fact.json", "--answers", "answers.json", "--seed", "persona-1", "--norms", "list.json"],
            heads: [], error: "error roles.r1 statesAFact", status: 1),
        CommandRow(
            name: "fill refuses a CV with a digit outside a slot",
            arguments: ["fill", "digit.json", "--answers", "answers.json", "--seed", "persona-1", "--norms", "list.json"],
            heads: [], error: "error roles.r1 statesAFact", status: 1),
        CommandRow(
            name: "fill with no list refuses the norm the CV names",
            arguments: ["fill", "cv.json", "--answers", "answers.json", "--seed", "persona-1"], heads: [],
            error: "error norms[0] normNotOnList", status: 1),
        CommandRow(
            name: "fill refuses a CV the form refuses",
            arguments: ["fill", "unknown-key.json", "--answers", "answers.json", "--seed", "persona-1", "--norms", "list.json"],
            heads: [], error: "roles[0].note", status: 1),
        CommandRow(
            name: "a file over the size limit is refused", arguments: ["check", "huge.json"], heads: [],
            error: "huge.json: the file is larger than 8 MiB", status: 1),
        CommandRow(
            name: "an empty seed", arguments: ["fill", "cv.json", "--answers", "answers.json", "--seed", ""], heads: [],
            error: "usage", status: 2),
        CommandRow(
            name: "a seed that is missing before the next option",
            arguments: ["fill", "cv.json", "--seed", "--answers", "answers.json"], heads: [], error: "usage", status: 2),
        CommandRow(
            name: "a value that starts with two dashes is an option name",
            arguments: ["check", "cv.json", "--norms", "--list.json"], heads: [], error: "usage", status: 2),
        CommandRow(
            name: "fill without a seed", arguments: ["fill", "cv.json", "--answers", "answers.json"], heads: [],
            error: "usage", status: 2),
        CommandRow(
            name: "--norms with no list", arguments: ["check", "cv.json", "--norms"], heads: [], error: "usage", status: 2),
        CommandRow(
            name: "an option of the other command", arguments: ["check", "cv.json", "--answers", "answers.json"], heads: [],
            error: "usage", status: 2),
        CommandRow(
            name: "an option given twice",
            arguments: ["fill", "cv.json", "--answers", "answers.json", "--seed", "a", "--seed", "b"], heads: [],
            error: "usage", status: 2),
        CommandRow(
            name: "--norms given to fill is kept for the check, never twice",
            arguments: ["fill", "cv.json", "--answers", "answers.json", "--seed", "a", "--norms", "list.json", "--norms", "list.json"],
            heads: [], error: "usage", status: 2),
        CommandRow(name: "an unknown command", arguments: ["print", "cv.json"], heads: [], error: "usage", status: 2),
        CommandRow(name: "no arguments", arguments: [], heads: [], error: "usage", status: 2),
    ]
}

@Suite("The trade-cv command")
struct TradeCVCommandTests {
    @Test("Each command prints its faults or its refusal and ends with its status", arguments: CommandRow.rows)
    func runs(row: CommandRow) {
        let outcome = TradeCVCommand.run(row.arguments, reading: ToolFiles.read)

        #expect(outcome.status == row.status, "0 passes, 1 refuses, 2 is a usage error")
        #expect(heads(of: outcome.standardOutput) == row.heads, "one line per fault, then the counts")
        #expect(row.error.isEmpty == outcome.standardError.isEmpty, "standard error holds only a refusal or the usage")
        // With Foundation, `contains("")` is false: an empty expected error is checked by the line above only.
        #expect(row.error.isEmpty || outcome.standardError.contains(row.error), "the refusal names what is wrong")
    }

    @Test("Fill prints the person's CV as JSON, keys sorted, one per line")
    func fills() {
        let outcome = TradeCVCommand.run(
            ["fill", "cv.json", "--answers", "answers.json", "--seed", "persona-1", "--norms", "list.json"],
            reading: ToolFiles.read)

        #expect(outcome.status == 0 && outcome.standardError.isEmpty)
        #expect(outcome.standardOutput == """
            {
              "goals" : [
                "Lavorare in grandi cantieri"
              ],
              "market" : "it-IT",
              "norms" : [
                {
                  "id" : "N-1",
                  "list" : "elenco-prova",
                  "name" : "Norma N-1",
                  "requires" : [

                  ],
                  "title" : "Posa di piastrelle"
                }
              ],
              "qualities" : [
                "Precisione"
              ],
              "role" : "Piastrellista",
              "roles" : [
                {
                  "id" : "r1",
                  "text" : "Posa di pavimenti in gres"
                },
                {
                  "id" : "r2",
                  "text" : "Posatrice attenta"
                }
              ],
              "skills" : [
                {
                  "id" : "k1",
                  "text" : "Taglio delle piastrelle"
                }
              ],
              "summary" : [
                {
                  "id" : "s1",
                  "text" : "Lavora come piastrellista da 3 anni."
                }
              ],
              "title" : "Piastrellista",
              "trade" : "piastrellista"
            }

            """, "the filled CV, headed by the trade's name, in the wordings this seed picks")
    }

    @Test("Fill names the job after the one workplace the person gave, where the trade names it otherwise")
    func fillNamesTheJob() throws {
        var printed: [[String: Any]] = []
        for answers in ["family.json", "answers.json"] {
            let outcome = TradeCVCommand.run(
                ["fill", "named.json", "--answers", answers, "--seed", "persona-1", "--norms", "list.json"],
                reading: ToolFiles.read)
            try #require(outcome.status == 0 && outcome.standardError.isEmpty, "\(outcome)")
            printed.append(try #require(
                try JSONSerialization.jsonObject(with: Data(outcome.standardOutput.utf8)) as? [String: Any]))
        }

        #expect(printed[0]["role"] as? String == "Artigiana", "a woman who worked for a family")
        #expect(printed[0]["title"] as? String == "Piastrellista", "the title stays the trade's")
        #expect(printed[1]["role"] as? String == "Piastrellista", "no workplace: the trade's name")
    }

    @Test("Fill leaves out a line whose slot has no answer: the CV it prints holds no gap")
    func fillDropsGaps() throws {
        let outcome = TradeCVCommand.run(
            ["fill", "cv.json", "--answers", "no-years.json", "--seed", "persona-1", "--norms", "list.json"],
            reading: ToolFiles.read)
        let printed = try #require(
            try JSONSerialization.jsonObject(with: Data(outcome.standardOutput.utf8)) as? [String: Any], "\(outcome)")

        #expect(outcome.status == 0 && outcome.standardError.isEmpty)
        #expect((printed["summary"] as? [Any])?.isEmpty == true, "the junior sentence needs the years: \(printed)")
        #expect((printed["roles"] as? [Any])?.count == 2, "the lines that need no answer are all printed")
    }
}

@Suite("The listing of a folder's JSON files")
struct JSONFilesTests {
    @Test("A JSON file is listed at any depth, a symbolic link to one and a file of another kind are not")
    func listsRegularJSONOnly() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("json-files-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let inner = root.appendingPathComponent("trade")
        try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: inner.appendingPathComponent("a.json"))
        try Data("x".utf8).write(to: root.appendingPathComponent("notes.txt"))
        let outside = FileManager.default.temporaryDirectory.appendingPathComponent("outside-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: outside) }
        try Data("{}".utf8).write(to: outside)
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("link.json"), withDestinationURL: outside)

        let listed = try JSONFiles.list(in: root.path)

        #expect(listed == [root.path + "/trade/a.json"])
    }

    @Test("A folder reached through a symbolic link is not entered, so its JSON files are not listed")
    func symbolicallyLinkedFolder() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("json-files-\(UUID().uuidString)")
        let elsewhere = FileManager.default.temporaryDirectory.appendingPathComponent("elsewhere-\(UUID().uuidString)")
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: elsewhere)
        }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: elsewhere.appendingPathComponent("b.json"))
        try Data("{}".utf8).write(to: root.appendingPathComponent("a.json"))
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("linked"), withDestinationURL: elsewhere)

        let listed = try JSONFiles.list(in: root.path)

        #expect(listed == [root.path + "/a.json"])
    }

    @Test("A folder that does not exist is an error")
    func missingFolder() {
        #expect(throws: (any Error).self) { try JSONFiles.list(in: "/nonexistent-\(UUID().uuidString)") }
    }
}

@Suite("The usage text")
struct UsageTests {
    @Test("It lists every command of the tool, page included")
    func listsPage() {
        #expect(TradeCVCommand.usage.contains("trade-cv page --cvs <dir> --people <dir> --market <code> --out <page.html>"))
    }
}

@Suite("trade-cv bank")
struct BankCommandTests {
    @Test("the counts hold the lines that need a qualification, and name the gaps")
    func countsEveryLine() {
        let outcome = TradeCVCommand.run(["bank", "bank.json"], reading: ToolFiles.read)
        #expect(outcome.standardOutput == "tiler: profile 1, duty 1, skill 0; gaps: years\nit-IT curated: 1 trades\n")
    }

    @Test("an option after the file is refused")
    func takesNoOption() {
        #expect(TradeCVCommand.run(["bank", "bank.json", "--norms", "list.json"], reading: ToolFiles.read).status == 2)
    }
}

@Suite("trade-cv offer")
struct OfferCommandTests {
    @Test("the lines are listed by section to be ticked, a gap as its token")
    func listsTheLines() {
        let outcome = TradeCVCommand.run(
            ["offer", "bank.json", "--answers", "tiler.json", "--seed", "a"], reading: ToolFiles.read)
        #expect(outcome.standardOutput == """
            tiler

            profile (1)
            [ ] {years} di esperienza.

            duty (1)
            [ ] Montaggio dei ponteggi.

            skill (0)

            """)
        #expect(outcome.status == 0)
    }

    @Test("the qualification the person lacks is named")
    func namesWhatIsMissing() {
        let outcome = TradeCVCommand.run(
            ["offer", "regulated.json", "--answers", "nurse.json", "--seed", "a"], reading: ToolFiles.read)
        #expect(outcome.standardOutput == """
            nurse, without nursing-degree

            profile (0)

            duty (0)

            skill (0)

            """)
    }

    @Test("a trade the bank does not have is named")
    func namesAnUnknownTrade() {
        let outcome = TradeCVCommand.run(
            ["offer", "bank.json", "--answers", "answers.json", "--seed", "a"], reading: ToolFiles.read)
        #expect(outcome.standardError == "error: bank.json: no trade piastrellista\n")
        #expect(outcome.status == 1)
    }

    @Test("the answers and the seed are required, and no other option is taken", arguments: [
        ["offer", "bank.json", "--seed", "a"], ["offer", "bank.json", "--answers", "tiler.json"],
        ["offer", "bank.json", "--answers", "tiler.json", "--seed", "a", "--norms", "list.json"],
    ])
    func options(_ arguments: [String]) {
        #expect(TradeCVCommand.run(arguments, reading: ToolFiles.read).status == 2)
    }
}
