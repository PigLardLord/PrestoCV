import Foundation
import Testing
import TradeCVPage

@Suite("The page command")
struct PageCommandTests {
    struct Missing: Error {}

    static let files: [String: Data] = [
        "cvs/maintenance.json": PageFixtures.cvJSON(),
        "cvs/other-market.json": Data(String(decoding: PageFixtures.cvJSON(trade: "cook"), as: UTF8.self)
            .replacingOccurrences(of: "it-IT", with: "de-DE").replacingOccurrences(of: "\"it\"", with: "\"de\"").utf8),
        "people/maintenance-technician/inv-a.json": Data(#"{"trade": "maintenance-technician", "band": "experienced", "slots": {"years": "6"}}"#.utf8),
        "people/maintenance-technician/inv-b.json": Data(#"{"trade": "maintenance-technician", "band": "junior", "slots": {"years": "2"}}"#.utf8),
        "norms/it.json": Data("""
            {"market": "it-IT", "list": "elenco-prova", "date": "2026-12-01",
             "entries": [{"id": "N-1", "title": "Manutenzione di impianti", "url": "https://example.org/N-1", "name": "Norma N-1"}]}
            """.utf8),
        "verdicts/one.json": Data("""
            [{"cv": "maintenance-technician", "market": "it-IT", "person": "inv-a", "line": "r1", "wording": 2, "verdict": "wrong", "reason": "not Italian practice"},
             {"cv": "maintenance-technician", "market": "it-IT", "person": "inv-a", "line": "k1", "wording": 0, "verdict": "fits", "reason": ""}]
            """.utf8),
        "broken/broken.json": Data("[{".utf8),
    ]

    static func run(_ arguments: [String], files: [String: Data] = PageCommandTests.files) -> PageCommand.Outcome {
        PageCommand.run(
            arguments,
            reading: { path in
                guard let data = files[path] else { throw Missing() }
                return data
            },
            listing: { folder in files.keys.filter { $0.hasPrefix(folder + "/") && $0.hasSuffix(".json") }.sorted() })
    }

    static let base = ["--cvs", "cvs", "--people", "people", "--market", "it-IT", "--out", "page.html", "--norms", "norms/it.json"]

    @Test("The page of a market holds the CVs of that market for the people of their trade, and is written where asked")
    func writesThePage() throws {
        let outcome = Self.run(Self.base)

        #expect(outcome.status == 0 && outcome.standardError.isEmpty && outcome.outputPath == "page.html")
        let page = try #require(outcome.page)
        #expect(page.contains("<h2>Mestiere maintenance-technician <span class=\"who\">inv-a</span></h2>"))
        #expect(page.contains("<h2>Mestiere maintenance-technician <span class=\"who\">inv-b</span></h2>"))
        #expect(!page.contains(">cook <"), "a CV of another market is not on the page")
        #expect(page.contains("href=\"https://example.org/N-1\""))
    }

    @Test("A people folder that matches no CV and a CV with no people are reported on stderr, and the run goes on")
    func unplacedOnStandardError() throws {
        var files = Self.files
        files["people/maintenence-technician/inv-z.json"] = Data(#"{"trade": "maintenance-technician", "band": "junior"}"#.utf8)
        files["people/maintenance-technician/inv-a.json"] = nil
        files["people/maintenance-technician/inv-b.json"] = nil

        let outcome = Self.run(Self.base, files: files)

        #expect(outcome.status == 0 && outcome.page != nil)
        #expect(outcome.standardError == """
            warning: maintenence-technician: people with no CV of it-IT, not on the page
            warning: maintenance-technician: a CV with no people, not on the page

            """)
    }

    @Test("A verdict that matches no line is reported on stderr, one that fits is not, and the run goes on")
    func unmatchedVerdictsOnStandardError() throws {
        var files = Self.files
        files["verdicts/two.json"] = Data("""
            [{"cv": "maintenance-technician", "market": "de-DE", "person": "inv-a", "line": "r1", "wording": 2, "verdict": "doubtful", "reason": "German"},
             {"cv": "maintenance-technician", "market": "it-IT", "person": "inv-q", "line": "r1", "wording": 2, "verdict": "fits", "reason": ""},
             {"cv": "maintenance-technician", "market": "it-IT", "person": "inv-a", "line": "r1", "wording": 1, "verdict": "wrong", "reason": "stale"}]
            """.utf8)

        let outcome = Self.run(Self.base + ["--verdicts", "verdicts"], files: files)

        #expect(outcome.status == 0 && outcome.page != nil)
        #expect(outcome.standardError == """
            warning: verdict doubtful on maintenance-technician de-DE inv-a r1 wording 2: German, matches no line of it-IT, not on the page
            warning: verdict wrong on maintenance-technician it-IT inv-a r1 wording 1: stale, matches no line of it-IT, not on the page

            """)
    }

    @Test("When nothing is left out of the page, nothing is written on stderr, with verdicts or without")
    func nothingUnplacedWritesNothing() {
        #expect(Self.run(Self.base).standardError == "")
        #expect(Self.run(Self.base + ["--verdicts", "verdicts"]).standardError == "")
    }

    @Test("With verdicts the page holds only the lines the second model doubted")
    func withVerdicts() throws {
        let outcome = Self.run(Self.base + ["--verdicts", "verdicts"])

        let page = try #require(outcome.page)
        #expect(page.contains("Second model: wrong. not Italian practice"))
        #expect(!page.contains("inv-b"), "a person with no doubted line is not shown")
        #expect(occurrences(of: "class=\"line\"", in: page) == 1)
    }

    @Test("A wrong command line is refused with the usage and status 2")
    func wrongArguments() {
        let wrong: [[String]] = [
            [], Array(Self.base.prefix(6)), Self.base + ["--colour", "red"], Self.base + ["--out", "again.html"],
            ["--cvs", "cvs", "--people", "people", "--market", "xx-XX", "--out", "p.html"], ["cvs"] + Self.base,
            Self.base + ["--verdicts"],
        ]
        for arguments in wrong {
            let outcome = Self.run(arguments)
            #expect(outcome.status == 2 && outcome.standardError == PageCommand.usage && outcome.page == nil, "\(arguments)")
        }
    }

    @Test("A file that cannot be read, a form that is refused and a verdict file that is broken stop the run, naming the file")
    func refusals() {
        var missing = Self.files
        missing["norms/it.json"] = nil
        var strict = Self.files
        strict["people/maintenance-technician/inv-a.json"] = Data(#"{"nickname": "x"}"#.utf8)

        #expect(Self.run(Self.base, files: missing).standardError.hasPrefix("error: norms/it.json: the file cannot be read"))
        #expect(Self.run(Self.base, files: strict).standardError
            == "error: people/maintenance-technician/inv-a.json: nickname: the form has no key nickname\n")
        let broken = Self.run(Self.base + ["--verdicts", "broken"])
        #expect(broken.status == 1 && broken.standardError.hasPrefix("error: broken/broken.json: the verdicts cannot be read"))
        let big = Self.run(Self.base, files: Self.files.merging(["norms/it.json": Data(count: PageCommand.maximumFileBytes + 1)]) { _, new in new })
        #expect(big.standardError == "error: norms/it.json: the file is larger than 8 MiB\n")
    }
}
