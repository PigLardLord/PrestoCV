import Foundation
import Testing
import TradeCVs
import TradeCoach

@Suite("Searching the list of trades")
struct TradeSearchTests {
    func found(_ query: String, in list: [TradeEntry] = CoachFixtures.italianList) -> [String] {
        TradeSearch(list).results(for: query).map(\.entry.trade)
    }

    @Test("The start of a word finds the trade: cuoc finds the cook, and only the cook")
    func startOfAWord() {
        #expect(found("cuoc") == ["cook"])
    }

    @Test("Case does not matter: CUOCA finds the cook by its feminine name")
    func caseInsensitive() {
        #expect(found("CUOCA") == ["cook"])
        #expect(found("Cuoca") == ["cook"])
    }

    @Test("An alias finds its trade: chef and commis find the cook")
    func alias() {
        #expect(found("chef") == ["cook"])
        #expect(found("commis") == ["cook"])
        #expect(found("acconciatrice") == ["hairdresser"])
    }

    @Test("Both gendered names find the trade, as the shown name does")
    func genderedNames() {
        #expect(found("parrucchiera") == ["hairdresser"])
        #expect(found("manutentrice") == ["maintenance-technician"])
        #expect(found("elettromeccanica") == ["maintenance-technician"])
    }

    @Test("Accents do not matter: parrucchiere is found with or without an accent typed")
    func accentInTheQuery() {
        #expect(found("parrucchiere") == ["hairdresser"])
        #expect(found("parrucchière") == ["hairdresser"])
        #expect(found("PARRUCCHIÈRE") == ["hairdresser"])
    }

    @Test("Accents do not matter: a name with accents is found without them, and with a decomposed accent")
    func accentInTheName() {
        #expect(found("patiss", in: CoachFixtures.frenchList) == ["pastry-cook"])
        #expect(found("PÂTISS", in: CoachFixtures.frenchList) == ["pastry-cook"])
        #expect(found("electr", in: CoachFixtures.frenchList) == ["electrician"])
        #expect(found("e\u{301}lectr", in: CoachFixtures.frenchList) == ["electrician"])
    }

    @Test("Only the start of a word counts: a piece inside a word finds nothing")
    func insideAWord() {
        #expect(found("uoco").isEmpty)
        #expect(found("tricista").isEmpty)
    }

    @Test("Names that differ only in case or accents keep one order, and equal names go by the trade's id")
    func tiesHaveOneOrder() {
        let list = [("d", "caf\u{E9}"), ("c", "cafe"), ("b", "Cafe"), ("a", "cafe")].map {
            TradeEntry(trade: $0.0, names: TradeNames(shown: $0.1, aliases: []))
        }
        #expect(found("", in: list) == ["b", "a", "c", "d"])
        #expect(found("", in: list.reversed()) == ["b", "a", "c", "d"])
    }

    @Test("A search with no match gives an empty list")
    func noMatch() {
        #expect(found("astronauta").isEmpty)
    }

    @Test("Every word of a search must start a word of the trade's names, in any order")
    func severalWords() {
        #expect(found("di manutenzione") == ["maintenance-technician"])
        #expect(found("cuoco aiuto") == ["cook"])
        #expect(found("chef cuoco") == ["cook"])
        #expect(found("aiuto manutentore").isEmpty)
    }

    @Test("A slash, a hyphen or an apostrophe splits words, in the names and in the search")
    func separators() {
        #expect(found("a").contains("cook"), "Cuoco/a has the word a")
        #expect(found("manutentore/manutentrice") == ["maintenance-technician"])
    }

    @Test("The results are in the alphabetical order of the shown names")
    func alphabeticalResults() {
        #expect(found("a") == ["cook", "warehouse-worker", "maintenance-technician", "hairdresser"])
    }

    @Test("A trade found by its own name comes before one found by another name, whatever the alphabet says")
    func ownNamesFirst() {
        let list = [
            ("a", "Addetto alla cucina", ["Cuoco di mensa"]), ("c", "Cuoco/a", []), ("p", "Pizzaiolo", ["Cuoco"]),
        ].map { TradeEntry(trade: $0.0, names: TradeNames(shown: $0.1, aliases: $0.2)) }
        #expect(found("cuoco", in: list) == ["c", "a", "p"])
        #expect(found("cuoco mensa", in: list) == ["a"])
        #expect(found("", in: list) == ["a", "c", "p"])
    }

    @Test("A match names the other name that found it, and none when the trade's own names hold the search")
    func otherName() {
        let cook = TradeEntry(trade: "cook", names: TradeNames(
            shown: "Cuoco/a", gendered: GenderedName(masculine: "Cuoco", feminine: "Cuoca"),
            aliases: ["Cuoco capo", "Addetto cucina", "Chef di partita", "Chef de cuisine"]))
        func other(_ query: String) -> [String?] { TradeSearch([cook]).results(for: query).map(\.otherName) }
        #expect(other("cuoca") == [nil])
        #expect(other("") == [nil])
        #expect(other("chef") == ["Chef di partita"])
        #expect(other("chef cuis") == ["Chef de cuisine"])
        #expect(other("cuoco partita") == ["Chef di partita"])
        #expect(other("cuoco gelato").isEmpty)
    }

    @Test("The order ignores accents: Électricien sorts among the E, before Pâtissier")
    func alphabeticalIgnoresAccents() {
        #expect(found("", in: CoachFixtures.frenchList) == ["cook", "electrician", "pastry-cook"])
    }

    @Test("An empty or blank search gives every trade, in alphabetical order")
    func emptySearch() {
        let all = ["cook", "electrician", "warehouse-worker", "maintenance-technician", "hairdresser"]
        #expect(found("") == all)
        #expect(found("  ") == all)
    }

    @Test("A trade's entry takes its id and names from its form")
    func entryFromForm() {
        let entry = TradeEntry(CoachFixtures.cook)
        #expect(entry.trade == "cook")
        #expect(entry.names == CoachFixtures.cook.names)
    }
}

@Suite("The list of trades from the files of a market")
struct TradeEntriesTests {
    private static let nurse = "http://data.europa.eu/esco/occupation/5dbb9cf0-b226-402c-a295-2f42ef05ff8b"

    private func file(_ part: String, _ trades: String) throws -> PhraseBankFile {
        try .decoded(from: Data("""
            {"schema": 1, "market": "it-IT", "part": "\(part)", "minimumBuild": 1, "trades": [\(trades)],
             "lines": [{"id": "l", "section": "duty", "texts": ["Lavoro."], "source": "29-1141.00"}]}
            """.utf8))
    }

    private func files() throws -> [PhraseBankFile] {
        let curated = try file("curated", """
            {"id": "nurse", "names": {"shown": "Infermiere/a", "masculine": "Infermiere", "feminine": "Infermiera",
             "aliases": ["Infermiere professionale"]}, "occupations": ["\(Self.nurse)"], "needs": "degree",
             "qualifications": ["degree"], "lines": ["l"]}
            """)
        let open = try file("open", """
            {"id": "o.florist", "names": {"shown": "Fiorista", "aliases": ["Fioraio"]}, "occupations": [],
             "qualifications": [], "lines": ["l"]},
            {"id": "o.nurse", "names": {"shown": "Infermiere generico", "masculine": "Curante", "feminine": "Curatrice",
             "aliases": ["infermiere professionale", "Infermiera", "Caposala"]}, "occupations": ["\(Self.nurse)"],
             "needs": "register", "qualifications": ["register"], "lines": ["l"]}
            """)
        return [open, curated]
    }

    @Test("A trade of both files is one entry, with the curated id and names, and every name of the other as an alias")
    func oneEntry() throws {
        let entries = try files().entries()
        #expect(entries.map(\.trade) == ["nurse", "o.florist"])
        #expect(entries.first?.names.shown == "Infermiere/a")
        #expect(entries.first?.names.gendered?.feminine == "Infermiera")
        #expect(entries.first?.names.aliases
            == ["Infermiere professionale", "Infermiere generico", "Curante", "Curatrice", "Caposala"])
        #expect(entries.last?.names.aliases == ["Fioraio"])
    }

    @Test("Any name of either file finds the trade, and its id is one the offer takes")
    func foundAndOffered() throws {
        let files = try files()
        let search = TradeSearch(files.entries())
        for name in ["infermiera", "caposala", "generico", "curatrice"] {
            #expect(search.results(for: name).map(\.entry.trade) == ["nurse"])
        }
        let answers = TradeAnswers(
            trade: "nurse", gender: nil, band: nil, slots: [:], flags: ["degree", "register"], roles: [],
            employerTypes: [], goals: [], qualities: [])
        #expect(files.offer(to: answers, seed: "a", knowing: [])?.trade.id == "nurse")
    }

    @Test("The same id is one trade with no occupation in common, and a trade that joins two gives its names to both")
    func joined() throws {
        func trade(
            _ id: String, _ name: String, _ occupations: [String], _ qualifications: String = ""
        ) -> String {
            let addresses = occupations.map {
                #""http://data.europa.eu/esco/occupation/\#($0)-b226-402c-a295-2f42ef05ff8b""#
            }
            return """
                {"id": "\(id)", "names": {"shown": "\(name)", "aliases": []}, "lines": ["l"],
                 "qualifications": [\(qualifications)],
                 "occupations": [\(addresses.joined(separator: ", "))]}
                """
        }
        let curated = [trade("baker", "Panettiere", ["1dbb9cf0"]), trade("pastry", "Pasticciere", ["2dbb9cf0"])]
        let open = [trade("o.both", "Fornaio", ["1dbb9cf0", "2dbb9cf0"], #""haccp""#), trade("baker", "Panificatore", [])]
        let entries = try [file("curated", curated.joined(separator: ",")), file("open", open.joined(separator: ","))]
            .entries()
        #expect(entries.map(\.trade) == ["baker", "pastry"])
        #expect(entries.map(\.names.aliases) == [["Fornaio", "Panificatore"], ["Fornaio"]])
        #expect(entries.map(\.qualifications) == [["haccp"], ["haccp"]])
    }

    @Test("What an entry asks and its close trade are what the offer reads: a need across a trade that joins two, too")
    func asksWhatTheOfferReads() throws {
        func trade(_ id: String, _ occupations: [String], needs: String = "", lines: String) -> String {
            let addresses = occupations.map {
                #""http://data.europa.eu/esco/occupation/\#($0)-b226-402c-a295-2f42ef05ff8b""#
            }
            return """
                {"id": "\(id)", "names": {"shown": "\(id)", "aliases": []}, \(needs)
                 "occupations": [\(addresses.joined(separator: ", "))], "lines": ["\(lines)"]}
                """
        }
        func file(_ part: String, _ trades: [String], _ lines: [String]) throws -> PhraseBankFile {
            let written = lines.map { #"{"id": "\#($0)", "section": "skill", "texts": ["\#($0)"], "source": "prestocv"}"# }
            return try PhraseBankFile.decoded(from: Data("""
                {"schema": 1, "market": "it-IT", "part": "\(part)", "minimumBuild": 1,
                 "trades": [\(trades.joined(separator: ","))], "lines": [\(written.joined(separator: ","))]}
                """.utf8))
        }
        let none = #""qualifications": [],"#
        let files = try [
            file("curated", [
                trade("van", ["1dbb9cf0"], needs: none, lines: "a"),
                trade("lorry", ["2dbb9cf0"], needs: #""needs": "cqc", "qualifications": ["cqc"],"#, lines: "a"),
            ], ["a"]),
            file("open", [
                trade("o-driver", ["1dbb9cf0", "2dbb9cf0"],
                      needs: #""needs": "licence", "closeTrade": "o-helper", "qualifications": ["licence"],"#, lines: "b"),
                trade("o-helper", [], needs: none, lines: "c"),
            ], ["b", "c"]),
        ]
        func offer(_ trade: String, _ flags: Set<String>) -> BankOffer? {
            files.offer(to: TradeAnswers(
                trade: trade, gender: nil, band: nil, slots: [:], flags: flags, roles: [], employerTypes: [],
                goals: [], qualities: []), seed: "a", knowing: [])
        }
        let entries = files.entries()
        #expect(entries.map(\.trade) == ["van", "lorry", "o-helper"])
        #expect(entries.first?.needs == ["licence"])
        #expect(entries.first?.qualifications == ["licence", "cqc"])
        #expect(offer("van", ["licence"])?.lines.map(\.line.id) == ["a"], "the open lines wait for the other's need")
        #expect(offer("van", ["licence", "cqc"])?.lines.map(\.line.id) == ["a", "b"])
        #expect(entries.map(\.close?.names?.shown) == ["o-helper", nil, nil])
        #expect(offer("van", [])?.trade.id == "o-helper")
        #expect(offer("lorry", []).map { $0.missing == "cqc" && $0.lines.isEmpty } == true, "its first need has no close")
        let lorry = try #require(entries.first { $0.trade == "lorry" })
        #expect(lorry.needs == ["cqc", "licence"])
        #expect(lorry.close == CloseTrade(names: nil), "one need leads nowhere, so no name is offered")
    }

    @Test("A close trade another file reserves is offered by no name, and its needs are asked")
    func reservedCloseTrade() throws {
        func trade(_ id: String, _ rest: String) -> String {
            #"{"id": "\#(id)", "names": {"shown": "\#(id)", "aliases": []}, "occupations": [], \#(rest), "lines": ["l"]}"#
        }
        let nurse = trade("nurse", #""needs": "degree", "closeTrade": "care", "qualifications": ["degree"]"#)
        let entries = try [
            file("curated", [nurse, trade("care", #""qualifications": []"#)].joined(separator: ",")),
            file("open", trade("care", #""needs": "aide-course", "qualifications": ["aide-course"]"#)),
        ].entries()
        #expect(entries.first?.close == CloseTrade(names: nil, qualifications: ["aide-course"]))
    }

    @Test("An entry has the printed names of its qualifications and its close trade's, the curated file's words first")
    func printedNames() throws {
        func file(_ part: String, _ names: String) throws -> PhraseBankFile {
            let trades = """
                {"id": "nurse", "names": {"shown": "Infermiere", "aliases": []}, "occupations": [], "needs": "degree",
                 "closeTrade": "helper", "qualifications": ["degree"], "lines": ["l"]},
                {"id": "helper", "names": {"shown": "Badante", "aliases": []}, "occupations": [],
                 "qualifications": ["first-aid"], "lines": ["l"]}
                """
            let text = """
                {"schema": 1, "market": "it-IT", "part": "\(part)", "minimumBuild": 1, "qualificationNames": {\(names)},
                 "trades": [\(trades)],
                 "lines": [{"id": "l", "section": "skill", "texts": ["Ascolto"], "source": "prestocv"}]}
                """
            return try PhraseBankFile.decoded(from: Data(text.utf8))
        }
        let entries = try [
            file("open", #""degree": "Titolo", "first-aid": "Primo soccorso""#),
            file("curated", #""degree": "Laurea""#),
        ].entries()
        #expect(entries.map(\.qualificationNames) == [
            ["degree": "Laurea", "first-aid": "Primo soccorso"], ["first-aid": "Primo soccorso"],
        ])
    }

    @Test("An entry has the names and the qualifications of its close trade, those of every file that holds it")
    func closeTrade() throws {
        func helper(_ id: String, _ name: String, _ qualification: String) -> String {
            """
            {"id": "\(id)", "names": {"shown": "\(name)", "aliases": []}, "qualifications": ["\(qualification)"],
             "occupations": ["\(Self.nurse)"], "lines": ["l"]}
            """
        }
        func nurse(_ id: String, close: String) -> String {
            """
            {"id": "\(id)", "names": {"shown": "Infermiere", "aliases": []}, "occupations": [], "needs": "degree",
             "closeTrade": "\(close)", "qualifications": ["degree"], "lines": ["l"]}
            """
        }
        let curated = [nurse("nurse", close: "helper"), helper("helper", "Assistente familiare", "care-course")]
        let open = [helper("o.helper", "Badante", "first-aid"), nurse("o.nurse", close: "o.helper")]
        let entries = try [file("open", open.joined(separator: ",")), file("curated", curated.joined(separator: ","))]
            .entries()
        #expect(entries.map(\.trade) == ["nurse", "helper", "o.nurse"])
        #expect(entries.map(\.close?.names?.shown) == ["Assistente familiare", nil, "Assistente familiare"])
        #expect(entries.map(\.close?.qualifications)
            == [["care-course", "first-aid"], nil, ["care-course", "first-aid"]])
    }

    @Test("An entry says whether it has curated lines, and every qualification any file asks for it")
    func curatedAndRegulated() throws {
        let entries = try files().entries()
        #expect(entries.map(\.isCurated) == [true, false])
        #expect(entries.map(\.needs) == [["degree", "register"], []])
    }

    @Test("An entry names every qualification of its files once, those the trade needs first")
    func everyQualification() throws {
        func nurse(_ part: String, needs: String, _ qualifications: String) throws -> PhraseBankFile {
            try file(part, """
                {"id": "nurse", "names": {"shown": "Infermiere", "aliases": []}, "occupations": [], "needs": "\(needs)",
                 "qualifications": [\(qualifications)], "lines": ["l"]}
                """)
        }
        let files = try [
            nurse("curated", needs: "degree", #""first-aid", "degree""#),
            nurse("open", needs: "register", #""first-aid", "radiology", "register""#),
        ]
        #expect(files.entries().map(\.qualifications) == [["degree", "register", "first-aid", "radiology"]])
    }

    @Test("A qualification both files ask for is named once")
    func sharedNeed() throws {
        let nurses = try ["curated", "open"].map { part in
            try file(part, """
                {"id": "\(part)-nurse", "names": {"shown": "Infermiere", "aliases": []}, "needs": "degree",
                 "occupations": ["\(Self.nurse)"], "qualifications": ["degree"], "lines": ["l"]}
                """)
        }
        #expect(nurses.entries().map(\.needs) == [["degree"]])
    }

    @Test("The common trades come in the order of the list, whatever the order of the file")
    func commonInOrder() {
        let names = ["Saldatore", "Cuoco", "Muratore"]
        let search = TradeSearch(names.map {
            TradeEntry(trade: $0, names: TradeNames(shown: $0, aliases: []), isCurated: true)
        })
        #expect(search.common.map(\.trade) == ["Cuoco", "Muratore", "Saldatore"])
    }

    @Test("The search says how many trades there are, and which are the common ones")
    func countAndCommon() throws {
        let search = TradeSearch(try files().entries())
        #expect(search.count == 2)
        #expect(search.common.map(\.trade) == ["nurse"])
    }

    @Test("No file gives no trade")
    func noFile() {
        #expect([PhraseBankFile]().entries().isEmpty)
    }
}
