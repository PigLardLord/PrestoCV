import Foundation
import Testing
import TradeCVs

/// A small tiler's CV with no fault, whose parts a row replaces. Every line has three wordings.
enum CheckSample {
    static let list = NormList(
        market: .italy, list: "elenco-prova", date: "2026-12-01",
        entries: [NormEntry(id: "N-1", title: "Posa di piastrelle", url: "https://example.org/N-1")])

    static let summary = [
        SummaryBand(band: .junior, sentences: [
            TradeFixtures.line("s1", TradeFixtures.neutral(
                "Posa piastrelle da {anni} anni.", "Lavora come piastrellista da {anni} anni.",
                "Da {anni} anni riveste pavimenti e pareti.")),
        ]),
    ]

    static let role = TradeFixtures.line("r1", TradeFixtures.neutral(
        "Posa di pavimenti in gres", "Pavimentazione con lastre di gres", "Messa in opera di pavimenti in gres"))

    static let skill = TradeFixtures.line("k1", TradeFixtures.neutral(
        "Taglio preciso del marmo", "Rifinitura dei bordi in marmo", "Lavorazione del marmo con la mola"))

    /// `first` and two plain wordings after it, so that a row's line has three wordings and only `first` is under test.
    static func three(_ first: Forms) -> [Forms] {
        [first, .neutral("Stuccatura delle fughe"), .neutral("Sigillatura dei giunti")]
    }

    /// `first` and two plain German wordings after it.
    static func threeInGerman(_ first: String) -> [Forms] {
        [.neutral(first), .neutral("Verfugen der Wandflächen"), .neutral("Abdichten von Duschen")]
    }

    static func cv(
        market: Market = .italy, language: String = "it", summary: [SummaryBand] = summary, roles: [Line] = [role],
        skills: [Line] = [skill],
        norms: [NormRef] = [NormRef(list: "elenco-prova", id: "N-1", title: "Posa di piastrelle")]
    ) -> TradeCV {
        TradeCV(
            trade: "piastrellista", market: market, language: language,
            vocabulary: Vocabulary(slots: ["anni"], flags: ["patente"], roles: ["capocantiere"], employerTypes: ["impresa"]),
            summary: summary, roles: roles,
            skills: skills, norms: norms,
            provenance: TradeFixtures.provenance)
    }

    /// The tiler with one more role, of `first` and two plain wordings.
    static func cv(adding id: String, _ first: Forms) -> TradeCV { cv(adding: TradeFixtures.line(id, three(first))) }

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
            "refused: a digit", CheckSample.cv(adding: "r2", .neutral("Posa di 200 metri quadri al giorno")),
            kinds: [.statesAFact]),
        CheckRow(
            "refused: a capitalised word inside a sentence",
            CheckSample.cv(adding: "r2", .neutral("Cantieri seguiti per Edilnord")), kinds: [.statesAFact]),
        CheckRow(
            "kept: a capital that starts a sentence after a full stop", CheckSample.cv(summary: [
                SummaryBand(band: .junior, sentences: [
                    TradeFixtures.line("s1", TradeFixtures.neutral(
                        "Posa piastrelle da {anni} anni. Lavora con cura.", "Lavora come piastrellista da {anni} anni.",
                        "Da {anni} anni riveste pavimenti e pareti.")),
                ]),
            ]), kinds: []),
        CheckRow(
            "kept: a German noun, capitalised by the language", CheckSample.cv(
                market: .germany, language: "de",
                roles: [TradeFixtures.line("r1", CheckSample.threeInGerman("Verlegen von Fliesen im Bad"))], norms: []),
            lists: [], kinds: []),
        CheckRow(
            "refused: a capitalised word in a market's language, whatever the language written", CheckSample.cv(
                language: "de", adding: TradeFixtures.line("r2", CheckSample.three(.neutral("Lavoro per Fiat")))),
            kinds: [.statesAFact]),
        CheckRow(
            "refused: a name written with a capital after its first letter",
            CheckSample.cv(adding: "r2", .neutral("Lavoro con iPhone")), kinds: [.statesAFact]),
        CheckRow(
            "refused: a name with a capital after its first letter, in German too", CheckSample.cv(
                market: .germany, language: "de",
                roles: [TradeFixtures.line("r1", CheckSample.threeInGerman("Planen mit AutoCAD"))], norms: []),
            lists: [], kinds: [.statesAFact]),
        CheckRow(
            "kept: a German compound with a hyphen, each part read alone", CheckSample.cv(
                market: .germany, language: "de",
                roles: [TradeFixtures.line("r1", CheckSample.threeInGerman("Kunden per E-Mail beraten"))], norms: []),
            lists: [], kinds: []),
        CheckRow(
            "refused: a capitalised word after an apostrophe",
            CheckSample.cv(adding: "r2", .neutral("Posa per l'Azienda")), kinds: [.statesAFact]),
        CheckRow(
            "kept: a unit with a superscript, not a digit", CheckSample.cv(adding: "r2", .neutral("Superficie in m²")),
            kinds: []),
        // A repeated line
        CheckRow(
            "refused: a line that repeats most words of another",
            CheckSample.cv(adding: "r2", .neutral("Posa accurata di pavimenti in gres")), kinds: [.repeatsALine]),
        CheckRow(
            "kept: two lines that share a word",
            CheckSample.cv(adding: "r2", .neutral("Posa di rivestimenti nei bagni")), kinds: []),
        CheckRow(
            "kept: the wordings of one line share most of their words, as wordings of one duty do",
            CheckSample.cv(adding: TradeFixtures.line("r2", TradeFixtures.neutral(
                "Posa di rivestimenti nei bagni", "Posa accurata di rivestimenti nei bagni",
                "Posa di rivestimenti in bagni e cucine"))), kinds: []),
        CheckRow(
            "kept: sentences of two bands, never printed together, alike", CheckSample.cv(summary: CheckSample.summary + [
                SummaryBand(band: .senior, sentences: [
                    TradeFixtures.line("s2", TradeFixtures.neutral(
                        "Posa piastrelle da {anni} anni.", "Lavora come piastrellista da {anni} anni.",
                        "Da {anni} anni riveste pavimenti e pareti.")),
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
                .gendered(masculine: "Posatore attento", feminine: "Posatrice attenta"),
                .gendered(masculine: "Rivestitore esperto", feminine: "Rivestitrice esperta"),
            ])), kinds: [.onlyGendered]),
        CheckRow(
            "kept: gendered wordings beside a neutral one", CheckSample.cv(adding: TradeFixtures.line("r2", [
                .neutral("Lavoro preciso"), .gendered(masculine: "Piastrellista preciso", feminine: "Piastrellista precisa"),
                .neutral("Cura dei dettagli"),
            ])), kinds: []),
        // Tokens
        CheckRow(
            "refused: a condition on a flag the vocabulary does not declare", CheckSample.cv(adding: TradeFixtures.line(
                "r2", CheckSample.three(.neutral("Guida del furgone aziendale")),
                requires: [Requirement(.flag, "camion", negated: false)])), kinds: [.undeclaredToken]),
        CheckRow(
            "refused: a slot the vocabulary does not declare",
            CheckSample.cv(adding: "r2", .neutral("Rivestimento di {metri} al giorno")), kinds: [.undeclaredToken]),
        CheckRow(
            "refused: a brace left open", CheckSample.cv(adding: "r2", .neutral("Rivestimento di bagni da {anni")),
            kinds: [.undeclaredToken]),
        CheckRow(
            "kept: a declared condition, negated, and a declared slot", CheckSample.cv(adding: TradeFixtures.line(
                "r2", CheckSample.three(.neutral("Guida del furgone per {anni} anni")),
                requires: [Requirement(.flag, "patente", negated: true), Requirement(.had, "impresa", negated: false),
                           Requirement(.role, "capocantiere", negated: false)])), kinds: []),
        // The wordings of a line
        CheckRow(
            "refused: a summary sentence with one wording", CheckSample.cv(summary: [
                SummaryBand(band: .junior, sentences: [
                    TradeFixtures.line("s1", TradeFixtures.neutral("Posa piastrelle da {anni} anni.")),
                ]),
            ]), kinds: [.tooFewWordings]),
        CheckRow(
            "refused: a summary sentence with two wordings", CheckSample.cv(summary: [
                SummaryBand(band: .junior, sentences: [
                    TradeFixtures.line("s1", TradeFixtures.neutral(
                        "Posa piastrelle da {anni} anni.", "Lavora come piastrellista da {anni} anni.")),
                ]),
            ]), kinds: [.tooFewWordings]),
        CheckRow(
            "refused: a summary sentence whose three wordings are two texts", CheckSample.cv(summary: [
                SummaryBand(band: .junior, sentences: [
                    TradeFixtures.line("s1", TradeFixtures.neutral(
                        "Posa piastrelle da {anni} anni.", "Posa piastrelle da {anni} anni.",
                        "Lavora come piastrellista da {anni} anni.")),
                ]),
            ]), kinds: [.tooFewWordings]),
        CheckRow(
            "refused: a role with two wordings", CheckSample.cv(adding: TradeFixtures.line("r2", TradeFixtures.neutral(
                "Posa di rivestimenti nei bagni", "Rivestimento di bagni e docce"))), kinds: [.tooFewWordings]),
        CheckRow(
            "refused: a skill with one wording", CheckSample.cv(skills: [
                CheckSample.skill, TradeFixtures.line("k2", TradeFixtures.neutral("Lettura dei disegni di posa")),
            ]), kinds: [.tooFewWordings]),
        CheckRow(
            "refused: a role of a neutral wording and a gendered pair, which is one wording",
            CheckSample.cv(adding: TradeFixtures.line("r2", [
                .neutral("Lavoro preciso"), .gendered(masculine: "Piastrellista preciso", feminine: "Piastrellista precisa"),
            ])), kinds: [.tooFewWordings]),
        CheckRow(
            "kept: a summary sentence of a neutral wording and two gendered pairs", CheckSample.cv(summary: [
                SummaryBand(band: .junior, sentences: [
                    TradeFixtures.line("s1", [
                        .neutral("Posa piastrelle da {anni} anni."),
                        .gendered(masculine: "Piastrellista da {anni} anni", feminine: "Piastrellista da {anni} anni"),
                        .gendered(
                            masculine: "Posatore esperto da {anni} anni", feminine: "Posatrice esperta da {anni} anni"),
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

    @Test("A role or a skill with fewer than three wordings is named, with the count of its different wordings")
    func tooFewWordingsNamesTheLine() {
        let cv = CheckSample.cv(
            roles: [CheckSample.role, TradeFixtures.line("r2", [
                .neutral("Lavoro preciso"), .gendered(masculine: "Piastrellista preciso", feminine: "Piastrellista precisa"),
            ])],
            skills: [CheckSample.skill, TradeFixtures.line("k2", TradeFixtures.neutral("Lettura dei disegni di posa"))])

        let found = faults(of: cv, norms: [CheckSample.list])

        #expect(found.map { "\($0.place): \($0.reason)" } == [
            "roles.r2: the line needs three different wordings (a masculine and feminine pair is one), it has 2",
            "skills.k2: the line needs three different wordings (a masculine and feminine pair is one), it has 1",
        ])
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
}
