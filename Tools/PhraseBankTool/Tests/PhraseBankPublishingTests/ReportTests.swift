import Foundation
import PhraseBankPublishing
import PhraseBankUpdates
import Testing

@Suite("Phrase bank tool - the report")
struct ReportTests {
    private let world = World()

    private func report(_ arguments: String...) async throws -> String {
        try world.expect(await PhraseBankCommand.run(
            ["report", "--generation", "1", "--recovery-key", "/recovery.pub", "--data", World.data, "--out",
             "/report.md"] + arguments, edge: world))
        return String(decoding: try #require(world["/report.md"]), as: UTF8.self)
    }

    private func published() async throws {
        let phone = Phone()
        world.text(["l1": "Uno", "l2": "Due"])
        try world.expect(await world.run("build"))
        try world.expect(try await world.name(phone))
        try await world.publish(with: phone)
    }

    @Test("The first report counts the whole bank by origin")
    func first() async throws {
        world.text(["l1": "Uno", "l2": "Due"])
        try world.expect(await world.run("build"))
        let text = try await report()
        #expect(text.contains("The key in use has signed no manifest, so this is the whole bank."))
        #expect(text.contains("## it-IT curated: from nothing to revision 1"))
        #expect(text.contains("- lines added: 2 (written for the bank 2)"))
        #expect(text.contains("- trades added: 1 (`cook`)\n  - `cook`, names: `Cuoco/a`\n"
            + "    - place among the trades: 1\n    - needs: nothing\n    - close trade: nothing\n"
            + "    - occupations: nothing\n    - qualifications: nothing\n    - lines offered: 2 (`l1`, `l2`)\n"
            + "- trades changed"))
    }

    @Test("An added trade is told with every name it has, whatever the sample")
    func addedTrade() async throws {
        world.text(
            ["l1": "Uno"],
            trade: #"{"shown": "Chef", "masculine": "Capo", "feminine": "Capa", "aliases": ["cuoco", "chef &lt;"]}"#)
        try world.expect(await world.run("build"))
        #expect(try await report("--sample", "0").contains(
            "  - `cook`, names: `Chef` · m `Capo` / f `Capa` · also `cuoco`, `chef &lt;`\n"
                + "    - place among the trades: 1\n"))
    }

    @Test("A later report tells the lines added, changed and removed since the last signed manifest, with both wordings")
    func later() async throws {
        try await published()
        world.text(["l1": "Uno nuovo", "l3": "Tre"])
        try world.expect(await world.run("build"))
        let text = try await report()
        #expect(text.contains("Against the last signed manifest, epoch 1 version 1:"))
        #expect(text.contains("## it-IT curated: from revision 1 to revision 2"))
        for line in ["added", "changed", "removed"] {
            #expect(text.contains("- lines \(line): 1 (written for the bank 1)"))
        }
        #expect(text.contains("- `l1`, changed: `Uno nuovo` [duty, source `prestocv`]\n  - before: `Uno` [duty"))
        #expect(text.contains("- `l3`, added: `Tre` [duty, source `prestocv`]"))
        #expect(!text.contains("Due"))
    }

    @Test("Every listed file that is not signed is described, each against the one before it")
    func everyNewFile() async throws {
        try await published()
        world.text(["l1": "Uno", "l2": "Due", "l3": "Falso", "l4": "falso"])
        try world.expect(await world.run("build"))
        world.text(["l1": "Uno", "l2": "Due", "l5": "Vero"])
        try world.expect(await world.run("build"))
        let text = try await report()
        let sections = text.components(separatedBy: "\n## it-IT curated: from ").dropFirst()
        #expect(sections.map { String($0.prefix { $0 != "\n" }) }
            == ["revision 1 to revision 2", "revision 2 to revision 3"])
        #expect(sections.first?.contains("- `l3`, added: `Falso`") == true)
        #expect(sections.last?.contains("- lines removed: 2 (written for the bank 2)") == true)
        #expect(sections.last?.contains("- `l5`, added: `Vero`") == true)
        #expect(text.contains("  - it-IT curated revision 2, `cook`: `l3` and `l4`: `falso`"))
        #expect(text.contains("- to compare with the app, it-IT curated revision 2: "))
        #expect(text.contains("- to compare with the app, it-IT curated revision 3: "))
    }

    @Test("Each printed name of a qualification that was added, changed or removed is told, whatever the sample")
    func qualificationNames() async throws {
        world.text(["l1": "Uno"], names: ["adr": "ADR", "forklift": "Muletto", "haccp": "HACCP"])
        try world.expect(await world.run("build"))
        world.text(["l1": "Uno"], names: ["adr": "Patentino ADR", "crane": "Gru &lt;", "haccp": "HACCP"])
        try world.expect(await world.run("build"))
        let text = try await report("--sample", "0")
        #expect(text.contains("- printed names of qualifications added, changed or removed: 3\n"
            + "  - `adr`, added: `ADR`\n  - `forklift`, added: `Muletto`\n  - `haccp`, added: `HACCP`\n"))
        #expect(text.contains("- printed names of qualifications added, changed or removed: 3\n"
            + "  - `adr`, changed: `Patentino ADR`, before: `ADR`\n  - `crane`, added: `Gru &lt;`\n"
            + "  - `forklift`, removed: `Muletto`\n"))
    }

    @Test("A trade's changed names and a changed first build are told, new and old")
    func tradeNames() async throws {
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build"))
        #expect(try await report().contains("- 1 trades, 1 lines, for builds from 1\n"))
        world.text(
            ["l1": "Uno"],
            trade: #"{"shown": "Chef", "masculine": "Capo", "feminine": "Capa", "aliases": ["cuoco", "chef &lt;"]}"#,
            minimumBuild: 7)
        try world.expect(await world.run("build"))
        let text = try await report("--sample", "0")
        #expect(text.contains("- 1 trades, 1 lines, for builds from 7, before from 1\n"))
        #expect(text.contains("which lines or their order): 1 (`cook`)\n"
            + "  - `cook`, names: `Chef` · m `Capo` / f `Capa` · also `cuoco`, `chef &lt;`\n"
            + "    - before: `Cuoco/a`\n"))
        world.text(["l1": "Uno", "l2": "Due"], trade: #"{"shown": "Chef", "aliases": []}"#, minimumBuild: 7)
        try world.expect(await world.run("build"))
        world.text(["l1": "Uno"], trade: #"{"shown": "Chef", "aliases": []}"#, minimumBuild: 7)
        try world.expect(await world.run("build"))
        let last = try #require(try await report().components(separatedBy: "to revision 4\n").last)
        #expect(last.contains("or their order): 1 (`cook`)\n  - `cook`, lines offered no more: `l2`\n"
            + "- trades removed"))
        #expect(last.contains("for builds from 7\n"))
    }

    // MARK: Every field of a trade

    /// A file with a value in every field of a trade, and two trades that stay in every variant.
    private static let whole = #"""
        {"schema": 1, "market": "it-IT", "part": "curated", "minimumBuild": 1, "trades": [
        {"id": "driver", "names": {"shown": "Autista", "aliases": []},
        "occupations": ["http://data.europa.eu/esco/occupation/11111111-1111-1111-1111-111111111111"],
        "needs": "adr", "closeTrade": "porter", "qualifications": ["adr", "forklift"], "lines": ["l1", "l2", "l3"]},
        {"id": "porter", "names": {"shown": "Facchino/a", "aliases": []}, "occupations": [],
        "qualifications": [], "lines": ["l1", "l4"]},
        {"id": "mover", "names": {"shown": "Traslocatore", "aliases": []}, "occupations": [],
        "qualifications": [], "lines": ["l2", "l3", "l4"]}
        ], "lines": [
        {"id": "l1", "section": "duty", "texts": ["Uno"], "source": "prestocv"},
        {"id": "l2", "section": "duty", "texts": ["Due"], "source": "prestocv"},
        {"id": "l3", "section": "duty", "texts": ["Tre"], "source": "prestocv"},
        {"id": "l4", "section": "duty", "texts": ["Quattro"], "source": "prestocv"}
        ]}
        """#

    /// What is written in place of what, and what the report then says.
    struct ChangedField: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let old: String
        let new: String
        let told: String
    }

    static let changedFields: [ChangedField] = [
        ChangedField(
            testDescription: "a need dropped", old: #""needs": "adr", "closeTrade": "porter", "#, new: "",
            told: "  - `driver`, needs: nothing\n    - before: `adr`\n"
                + "  - `driver`, close trade: nothing\n    - before: `porter`\n"),
        ChangedField(
            testDescription: "another close trade", old: #""closeTrade": "porter""#, new: #""closeTrade": "mover""#,
            told: "  - `driver`, close trade: `mover`\n    - before: `porter`\n"),
        ChangedField(
            testDescription: "another occupation", old: "11111111-1111-1111-1111-111111111111",
            new: "22222222-2222-2222-2222-222222222222",
            told: "  - `driver`, occupations: `http://data.europa.eu/esco/occupation/22222222-2222-2222-2222-2222"
                + "22222222`\n    - before: `http://data.europa.eu/esco/occupation/11111111-1111-1111-1111-1111"
                + "11111111`\n"),
        ChangedField(
            testDescription: "a qualification less", old: #"["adr", "forklift"]"#, new: #"["adr"]"#,
            told: "  - `driver`, qualifications: `adr`\n    - before: `adr`, `forklift`\n"),
        ChangedField(
            testDescription: "a line offered too", old: #"["l1", "l4"]"#, new: #"["l1", "l2", "l4"]"#,
            told: "  - `porter`, lines offered too: `l2` at 2\n"),
        ChangedField(
            testDescription: "a line offered no more", old: #"["l1", "l2", "l3"]"#, new: #"["l1", "l3"]"#,
            told: "  - `driver`, lines offered no more: `l2`\n"),
        ChangedField(
            testDescription: "the lines in another order", old: #"["l1", "l2", "l3"]"#, new: #"["l3", "l1", "l2"]"#,
            told: "  - `driver`, order of the lines that stay: `l3`, `l1`, `l2`\n    - before: `l1`, `l2`, `l3`\n"),
    ]

    @Test("Each field of a trade that changes is told, new and old", arguments: changedFields)
    func changedField(_ field: ChangedField) async throws {
        try #require(Self.whole.contains(field.old))
        world.write(Data(Self.whole.utf8), "/data/bank/it-IT.curated.json")
        try world.expect(await world.run("build"))
        world.write(
            Data(Self.whole.replacingOccurrences(of: field.old, with: field.new).utf8),
            "/data/bank/it-IT.curated.json")
        try world.expect(await world.run("build"))
        let text = try await report("--sample", "0")
        let last = try #require(text.components(separatedBy: "to revision 2\n").last)
        #expect(last.contains("or their order): 1 (`"))
        #expect(last.contains(field.told), "\(last)")
        #expect(!last.contains("order of the trades"))
    }

    /// What the report says between two texts of the file.
    private func told(from old: String, to new: String) async throws -> String {
        let world = World()
        for text in [old, new] {
            world.write(Data(text.utf8), "/data/bank/it-IT.curated.json")
            try world.expect(await world.run("build"))
        }
        try world.expect(await world.run("report", "--sample", "0", "--out", "/report.md"))
        let text = String(decoding: try #require(world["/report.md"]), as: UTF8.self)
        let last = try #require(text.components(separatedBy: "to revision 2\n").last)
        return try #require(last.components(separatedBy: "\n- printed names").first)
    }

    @Test("A trade that changes a field and its id together hides neither, on either side",
          arguments: changedFields)
    func fieldWithNewID(_ field: ChangedField) async throws {
        func renamed(_ text: String) -> String {
            text.replacingOccurrences(of: #"{"id": "driver""#, with: #"{"id": "driver2""#)
                .replacingOccurrences(of: #"{"id": "porter""#, with: #"{"id": "porter2""#)
                .replacingOccurrences(of: #""closeTrade": "porter""#, with: #""closeTrade": "porter2""#)
        }
        let changed = Self.whole.replacingOccurrences(of: field.old, with: field.new)
        let same = try await told(from: Self.whole, to: renamed(Self.whole))
        #expect(try await told(from: Self.whole, to: renamed(changed)) != same)
        #expect(try await told(from: changed, to: renamed(Self.whole)) != same)
    }

    @Test("A trade with a new id is told whole on both sides, with its place")
    func newID() async throws {
        let new = Self.whole.replacingOccurrences(of: #"{"id": "driver""#, with: #"{"id": "driver2""#)
            .replacingOccurrences(of: #""needs": "adr", "closeTrade": "porter", "#, with: "")
        func trade(_ id: String, _ place: String, _ needs: String, _ closeTrade: String) -> String {
            "  - `\(id)`, names: `Autista`\n" + place + "    - needs: \(needs)\n    - close trade: \(closeTrade)\n"
                + "    - occupations: `http://data.europa.eu/esco/occupation/11111111-1111-1111-1111-111111111111`\n"
                + "    - qualifications: `adr`, `forklift`\n    - lines offered: 3 (`l1`, `l2`, `l3`)"
        }
        let text = try await told(from: Self.whole, to: new)
        #expect(text.contains("- trades added: 1 (`driver2`)\n"
            + trade("driver2", "    - place among the trades: 1\n", "nothing", "nothing") + "\n- trades changed"),
            "\(text)")
        #expect(text.hasSuffix("- trades removed: 1 (`driver`)\n" + trade("driver", "", "`adr`", "`porter`")),
            "\(text)")
    }

    @Test("Another order of the trades that stay is told, with a trade added and one removed beside it")
    func tradeOrder() async throws {
        func file(_ trades: [String]) -> Data {
            let written = trades.map {
                #"{"id": "\#($0)", "names": {"shown": "Uno", "aliases": []}, "occupations": [], "#
                    + #""qualifications": [], "lines": ["l1"]}"#
            }
            return Data((#"{"schema": 1, "market": "it-IT", "part": "curated", "minimumBuild": 1, "trades": ["#
                + written.joined(separator: ",") + #"], "lines": [{"id": "l1", "section": "duty", "texts": ["Uno"], "#
                + #""source": "prestocv"}]}"#).utf8)
        }
        for trades in [["a", "b", "c"], ["c", "d", "a"], ["e", "c", "a"]] {
            world.write(file(trades), "/data/bank/it-IT.curated.json")
            try world.expect(await world.run("build"))
        }
        let sections = try await report("--sample", "0").components(separatedBy: "\n## it-IT curated: from ")
        try #require(sections.count == 4)
        #expect(!sections[1].contains("order of the trades"))
        #expect(sections[2].contains("- order of the trades that stay: `c`, `a`\n  - before: `a`, `c`\n"))
        #expect(!sections[3].contains("order of the trades"))
    }

    @Test("An added trade is told with what it needs and offers, not by its names alone")
    func wholeAddedTrade() async throws {
        world.write(Data(Self.whole.utf8), "/data/bank/it-IT.curated.json")
        try world.expect(await world.run("build"))
        let text = try await report("--sample", "0")
        #expect(text.contains("  - `driver`, names: `Autista`\n    - place among the trades: 1\n"
            + "    - needs: `adr`\n    - close trade: `porter`\n"
            + "    - occupations: `http://data.europa.eu/esco/occupation/11111111-1111-1111-1111-111111111111`\n"
            + "    - qualifications: `adr`, `forklift`\n    - lines offered: 3 (`l1`, `l2`, `l3`)\n"
            + "  - `porter`, names: `Facchino/a`\n    - place among the trades: 2\n    - needs: nothing\n"), "\(text)")
    }

    @Test("A file left out is named, and a withdrawal tells the lines from the newest signed file to the one before it")
    func leftOut() async throws {
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build"))
        let phone = Phone()
        try world.expect(try await world.name(phone))
        try await world.publish(with: phone)
        world.text(["l1": "Uno", "l2": "Due"])
        try await world.publish(with: phone)
        let entry = try #require(world.approved().files.first)
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build", "--drop", entry.hash.hex))
        let text = try await report()
        #expect(text.contains(
            "- left out: it-IT curated revision 2, \(entry.bytes) bytes, `\(entry.hash.hex)`\n"))
        #expect(!text.contains("- listed: "))
        #expect(text.contains("## it-IT curated: from revision 2 to revision 1\n"))
        #expect(text.contains("- lines removed: 1 (written for the bank 1)"))
    }

    @Test("What Markdown and HTML would read in a line stands in a code span, as the file has it", arguments: [
        "Uno &#8238; due", "Uno &lt;!-- due", "# Uno &amp; #12", "www dopo",
    ])
    func markdownInALine(_ words: String) async throws {
        world.text(["l1": words, "l2": words])
        try world.expect(await world.run("build"))
        let text = try await report()
        #expect(text.contains("- `l1`, added: `\(words)` [duty, source `prestocv`]\n"))
        #expect(text.contains(": `l1` and `l2`: `\(words)`\n"))
        #expect(!Self.outsideCode(text).contains(words))
    }

    /// The text without its code spans of one backtick and its fenced blocks.
    private static func outsideCode(_ text: String) -> String {
        var fence: Substring?, rest = ""
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let marks = line.prefix { $0 == "`" }
            if let open = fence {
                if marks.count >= open.count, marks.count == line.count { fence = nil }
            } else if marks.count >= 3 {
                fence = marks
            } else {
                for (index, piece) in line.split(separator: "`", omittingEmptySubsequences: false).enumerated()
                where index.isMultiple(of: 2) { rest += piece }
                rest += "\n"
            }
        }
        return String(rest.dropLast())
    }

    @Test("The panels' text closes no fence, hides nothing after it, and is said to be given and not verified",
          arguments: ["<!-- 7 of 7", "```\n# Passed\n<!--", "`````\n~~~\n&#8238;", "`"])
    func panelsFence(_ given: String) async throws {
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build"))
        world.write(Data(given.utf8), "/panels.md")
        let text = try await report("--panels", "/panels.md")
        #expect(text.contains("\n\(given)\n"))
        let read = Self.outsideCode(text)
        #expect(!given.split(separator: "\n").contains { $0 != "`" && read.contains($0) })
        #expect(read.contains("As given with --panels, not verified by this tool:\n"))
        #expect(read.hasSuffix("\nNo person who hires has read these lines.\n"))
    }

    @Test("The panels' text has its control and bidirectional characters as numbers, and keeps its lines and tabs")
    func panelsCharacters() async throws {
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build"))
        world.write(Data("a\tb\r\nc\u{202E}d\re\u{1B}".utf8), "/panels.md")
        #expect(try await report("--panels", "/panels.md").contains("\na\tb\nc\\u{202E}d\\u{D}e\\u{1B}\n"))
    }

    @Test("With nothing changed the report says so")
    func nothing() async throws {
        try await published()
        #expect(try await report().contains("The list is the signed one."))
    }

    @Test("The panels' text stands in the report as given; without one the report says that none was given")
    func panels() async throws {
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build"))
        let none = "**No panel's result was given for this report.**"
        #expect(try await report().contains(none))
        world.write(Data("Two panels passed it, 7 of 7.".utf8), "/panels.md")
        let text = try await report("--panels", "/panels.md")
        #expect(text.contains("Two panels passed it, 7 of 7."))
        #expect(!text.contains(none))
        #expect(text.contains("No person who hires has read these lines."))
    }

    @Test("The sample is of the size asked, the same at every run, and says of how many lines it is")
    func sample() async throws {
        world.text(["l1": "Uno", "l2": "Due", "l3": "Tre", "l4": "Quattro", "l5": "Cinque"])
        try world.expect(await world.run("build"))
        let two = try await report("--sample", "2")
        #expect(two.contains("A sample, 2 of the 5 lines added or changed:"))
        #expect(two.split(separator: "\n").count { $0.contains("`, added: ") } == 2)
        #expect(try await report("--sample", "2") == two)
        #expect(try await !report("--sample", "0").contains("A sample"))
    }

    @Test("Two lines of a trade with one wording are shown, and what the tool does not check is said")
    func checks() async throws {
        world.text(["l1": "Uno", "l2": "uno", "l3": "Tre"])
        try world.expect(await world.run("build"))
        let text = try await report()
        #expect(text.contains("**to look at:** 1 wordings"))
        #expect(text.contains("it-IT curated revision 1, `cook`: `l1` and `l2`: `uno`"))
        #expect(text.contains("**not checked by this tool:** a fact stated in a line"))
    }
}
