import Foundation
import Testing
import TradeCVs

/// A small tiler's CV with no fault, whose parts a row replaces.
enum CheckSample {
    static let list = NormList(
        market: .italy, list: "elenco-prova", date: "2026-12-01",
        entries: [NormEntry(id: "N-1", title: "Posa di piastrelle", url: "https://example.org/N-1")])

    static let summary = [
        SummaryBand(band: .junior, sentences: [
            TradeFixtures.line("s1", TradeFixtures.neutral(
                "Posa piastrelle da {anni} anni.", "Lavora come piastrellista da {anni} anni.")),
        ]),
    ]

    static let role = TradeFixtures.line("r1", TradeFixtures.neutral("Posa di pavimenti in gres"))

    static func cv(
        market: Market = .italy, language: String = "it", summary: [SummaryBand] = summary, roles: [Line] = [role],
        norms: [NormRef] = [NormRef(list: "elenco-prova", id: "N-1", title: "Posa di piastrelle")]
    ) -> TradeCV {
        TradeCV(
            trade: "piastrellista", market: market, language: language,
            vocabulary: Vocabulary(slots: ["anni"], flags: ["patente"], roles: ["capocantiere"], employerTypes: ["impresa"]),
            summary: summary, roles: roles,
            skills: [TradeFixtures.line("k1", TradeFixtures.neutral("Taglio preciso del marmo"))], norms: norms,
            provenance: TradeFixtures.provenance)
    }

    /// The tiler with one more role.
    static func cv(adding line: Line) -> TradeCV { cv(roles: [role, line]) }

    /// The tiler of the Italian market, written in another language, with one more role.
    static func cv(language: String, adding line: Line) -> TradeCV { cv(language: language, roles: [role, line]) }
}

/// A CV, the norm lists it is checked against, and the kinds of the faults found.
struct CheckRow: Sendable, CustomTestStringConvertible {
    let name: String
    let cv: TradeCV
    let lists: [NormList]
    let kinds: [Fault.Kind]

    var testDescription: String { name }

    init(_ name: String, _ cv: TradeCV, lists: [NormList] = [CheckSample.list], kinds: [Fault.Kind]) {
        self.name = name
        self.cv = cv
        self.lists = lists
        self.kinds = kinds
    }

    static let rows: [CheckRow] = [
        CheckRow("kept: the sample, its norm on the list", CheckSample.cv(), kinds: []),
        // A fact
        CheckRow(
            "refused: a digit", CheckSample.cv(adding: TradeFixtures.line("r2", TradeFixtures.neutral(
                "Posa di 200 metri quadri al giorno"))), kinds: [.statesAFact]),
        CheckRow(
            "refused: a capitalised word inside a sentence", CheckSample.cv(adding: TradeFixtures.line(
                "r2", TradeFixtures.neutral("Cantieri seguiti per Edilnord"))), kinds: [.statesAFact]),
        CheckRow(
            "kept: a capital that starts a sentence after a full stop", CheckSample.cv(summary: [
                SummaryBand(band: .junior, sentences: [
                    TradeFixtures.line("s1", TradeFixtures.neutral(
                        "Posa piastrelle da {anni} anni. Lavora con cura.", "Lavora come piastrellista da {anni} anni.")),
                ]),
            ]), kinds: []),
        CheckRow(
            "kept: a German noun, capitalised by the language", CheckSample.cv(
                market: .germany, language: "de",
                roles: [TradeFixtures.line("r1", TradeFixtures.neutral("Verlegen von Fliesen im Bad"))], norms: []),
            lists: [], kinds: []),
        CheckRow(
            "refused: a capitalised word in a market's language, whatever the language written", CheckSample.cv(
                language: "de", adding: TradeFixtures.line("r2", TradeFixtures.neutral("Lavoro per Fiat"))), kinds: [.statesAFact]),
        CheckRow(
            "refused: a name written with a capital after its first letter", CheckSample.cv(adding: TradeFixtures.line(
                "r2", TradeFixtures.neutral("Lavoro con iPhone"))), kinds: [.statesAFact]),
        CheckRow(
            "refused: a name with a capital after its first letter, in German too", CheckSample.cv(
                market: .germany, language: "de",
                roles: [TradeFixtures.line("r1", TradeFixtures.neutral("Planen mit AutoCAD"))], norms: []),
            lists: [], kinds: [.statesAFact]),
        CheckRow(
            "kept: a German compound with a hyphen, each part read alone", CheckSample.cv(
                market: .germany, language: "de",
                roles: [TradeFixtures.line("r1", TradeFixtures.neutral("Kunden per E-Mail beraten"))], norms: []),
            lists: [], kinds: []),
        CheckRow(
            "refused: a capitalised word after an apostrophe", CheckSample.cv(adding: TradeFixtures.line(
                "r2", TradeFixtures.neutral("Posa per l'Azienda"))), kinds: [.statesAFact]),
        CheckRow(
            "kept: a unit with a superscript, not a digit", CheckSample.cv(adding: TradeFixtures.line(
                "r2", TradeFixtures.neutral("Superficie in m²"))), kinds: []),
        // A repeated line
        CheckRow(
            "refused: a line that repeats most words of another", CheckSample.cv(adding: TradeFixtures.line(
                "r2", TradeFixtures.neutral("Posa accurata di pavimenti in gres"))), kinds: [.repeatsALine]),
        CheckRow(
            "kept: two lines that share a word", CheckSample.cv(adding: TradeFixtures.line(
                "r2", TradeFixtures.neutral("Posa di rivestimenti nei bagni"))), kinds: []),
        CheckRow(
            "kept: sentences of two bands, never printed together, alike", CheckSample.cv(summary: CheckSample.summary + [
                SummaryBand(band: .senior, sentences: [
                    TradeFixtures.line("s2", TradeFixtures.neutral(
                        "Posa piastrelle da {anni} anni.", "Lavora come piastrellista da {anni} anni.")),
                ]),
            ]), kinds: []),
        // A norm
        CheckRow(
            "refused: a norm the list does not have", CheckSample.cv(
                norms: [NormRef(list: "elenco-prova", id: "N-9", title: "Posa di piastrelle")]), kinds: [.normNotOnList]),
        CheckRow(
            "refused: a norm under another title", CheckSample.cv(
                norms: [NormRef(list: "elenco-prova", id: "N-1", title: "Posa di mosaici")]), kinds: [.normNotOnList]),
        CheckRow(
            "refused: a norm on another market's list", CheckSample.cv(
                norms: [NormRef(list: "elenco-prova", id: "N-2", title: "Fliesenlegen")]),
            lists: [CheckSample.list, NormList(
                market: .germany, list: "elenco-prova", date: "2026-12-01",
                entries: [NormEntry(id: "N-2", title: "Fliesenlegen", url: "https://example.org/N-2")])],
            kinds: [.normNotOnList]),
        // Gendered wordings
        CheckRow(
            "warned: a line with gendered wordings only", CheckSample.cv(adding: TradeFixtures.line("r2", [
                .gendered(masculine: "Piastrellista preciso", feminine: "Piastrellista precisa"),
            ])), kinds: [.onlyGendered]),
        CheckRow(
            "kept: gendered wordings beside a neutral one", CheckSample.cv(adding: TradeFixtures.line("r2", [
                .neutral("Lavoro preciso"), .gendered(masculine: "Piastrellista preciso", feminine: "Piastrellista precisa"),
            ])), kinds: []),
        // Tokens
        CheckRow(
            "refused: a condition on a flag the vocabulary does not declare", CheckSample.cv(adding: TradeFixtures.line(
                "r2", TradeFixtures.neutral("Guida del furgone aziendale"),
                requires: [Requirement(.flag, "camion", negated: false)])), kinds: [.undeclaredToken]),
        CheckRow(
            "refused: a slot the vocabulary does not declare", CheckSample.cv(adding: TradeFixtures.line(
                "r2", TradeFixtures.neutral("Rivestimento di {metri} al giorno"))), kinds: [.undeclaredToken]),
        CheckRow(
            "refused: a brace left open", CheckSample.cv(adding: TradeFixtures.line(
                "r2", TradeFixtures.neutral("Rivestimento di bagni da {anni"))), kinds: [.undeclaredToken]),
        CheckRow(
            "kept: a declared condition, negated, and a declared slot", CheckSample.cv(adding: TradeFixtures.line(
                "r2", TradeFixtures.neutral("Guida del furgone per {anni} anni"),
                requires: [Requirement(.flag, "patente", negated: true), Requirement(.had, "impresa", negated: false),
                           Requirement(.role, "capocantiere", negated: false)])), kinds: []),
        // Wordings of a summary sentence
        CheckRow(
            "refused: a summary sentence with one wording", CheckSample.cv(summary: [
                SummaryBand(band: .junior, sentences: [
                    TradeFixtures.line("s1", TradeFixtures.neutral("Posa piastrelle da {anni} anni.")),
                ]),
            ]), kinds: [.tooFewWordings]),
        CheckRow(
            "refused: a summary sentence whose two wordings are the same text", CheckSample.cv(summary: [
                SummaryBand(band: .junior, sentences: [
                    TradeFixtures.line("s1", TradeFixtures.neutral("Posa piastrelle da {anni} anni.", "Posa piastrelle da {anni} anni.")),
                ]),
            ]), kinds: [.tooFewWordings]),
        CheckRow(
            "kept: a summary sentence of two gendered wordings that differ", CheckSample.cv(summary: [
                SummaryBand(band: .junior, sentences: [
                    TradeFixtures.line("s1", [
                        .neutral("Posa piastrelle da {anni} anni."),
                        .gendered(masculine: "Piastrellista da {anni} anni", feminine: "Piastrellista da {anni} anni"),
                    ]),
                ]),
            ]), kinds: []),
    ]
}

@Suite("Checking a trade's CV before it ships")
struct CheckTests {
    @Test("Each kind of fault is found, and a CV without it passes", arguments: CheckRow.rows)
    func findsTheFault(row: CheckRow) {
        let found = faults(of: row.cv, norms: row.lists)

        #expect(found.map(\.kind) == row.kinds, "\(found.map { "\($0.place): \($0.reason)" })")
    }

    @Test("The two fixtures pass, with a warning for each line that has gendered wordings only")
    func theFixturesPass() {
        let italian = faults(of: TradeFixtures.italian, norms: [NormList(
            market: .italy, list: "elenco-prova", date: "2026-12-01",
            entries: [NormEntry(id: "N-1", title: "Lucidatura di manufatti in bronzo", url: "https://example.org/N-1")])])
        let french = faults(of: TradeFixtures.french, norms: [])

        #expect(italian.map { "\($0.place) \($0.kind)" } == ["roles.rg-attento onlyGendered"], "\(italian)")
        #expect(french.map { "\($0.place) \($0.kind)" } == ["roles.rg-attentif onlyGendered"], "\(french)")
        #expect((italian + french).allSatisfy { $0.isWarning }, "a line with gendered wordings only is a warning")
    }

    @Test("A norm list with a key it does not have is refused, with the path of the key")
    func refusesAList() {
        let json = Data("""
            {"market": "it-IT", "list": "elenco-prova", "date": "2026-12-01",
             "entries": [{"id": "N-1", "title": "Posa di piastrelle", "url": "https://example.org/N-1", "year": 2020}]}
            """.utf8)

        let error = #expect(throws: FormError.self) { try NormList.decoded(from: json) }
        #expect(error?.path == "entries[0].year", "the refusal names the key")
    }

    @Test("A norm list may carry the address of its official list, and has none otherwise")
    func readsTheAddress() throws {
        let with = Data("""
            {"market": "it-IT", "list": "elenco-prova", "date": "2026-12-01", "url": "https://example.org/elenco",
             "entries": []}
            """.utf8)
        let without = Data(#"{"market": "it-IT", "list": "elenco-prova", "date": "2026-12-01", "entries": []}"#.utf8)

        #expect(try NormList.decoded(from: with).url == "https://example.org/elenco")
        #expect(try NormList.decoded(from: without).url == nil)
    }
}
