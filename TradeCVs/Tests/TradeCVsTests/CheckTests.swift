import Foundation
import Testing
import TradeCVs

/// A small tiler's CV with no fault, whose parts a row replaces. Every line has three wordings.
enum CheckSample {
    static let list = NormList(
        market: .italy, list: "elenco-prova", date: "2026-12-01",
        entries: [NormEntry(id: "N-1", title: "Posa di piastrelle", url: "https://example.org/N-1", name: "Norma N-1")])

    static let summary = [
        SummaryBand(band: .junior, sentences: [
            TradeFixtures.line("s1", TradeFixtures.neutral(
                "Posa piastrelle da {anni} anni.", "Lavora come piastrellista da {anni} anni.",
                "Da {anni} anni riveste pavimenti e pareti.")),
        ]),
    ]

    static let role = TradeFixtures.line("r1", TradeFixtures.neutral(
        "Posa di pavimenti in gres", "Pavimentazione con lastre di gres", "Messa in opera di pavimenti in gres"))

    static let skill = TradeFixtures.skill("k1", "Taglio del marmo")

    static let norm = TradeFixtures.norm("N-1", "Posa di piastrelle", name: "Norma N-1")

    /// `first` and two plain wordings after it, so that a row's line has three wordings and only `first` is under test.
    static func three(_ first: Forms) -> [Forms] {
        [first, .neutral("Stuccatura delle fughe"), .neutral("Sigillatura dei giunti")]
    }

    /// `first` and two plain German wordings after it.
    static func threeInGerman(_ first: String) -> [Forms] {
        [.neutral(first), .neutral("Verfugen der Wandflächen"), .neutral("Abdichten von Duschen")]
    }

    /// The gendered pair `first`, two plain pairs after it and three plain neutral wordings: three wordings for each
    /// reader, so that only `first` is under test.
    static func threeEach(_ first: Forms) -> [Forms] {
        [
            first, .gendered(masculine: "Stuccatore delle fughe", feminine: "Stuccatrice delle fughe"),
            .gendered(masculine: "Sigillatore dei giunti", feminine: "Sigillatrice dei giunti"),
            .neutral("Stuccatura delle fughe"), .neutral("Sigillatura dei giunti"), .neutral("Rifinitura dei bordi"),
        ]
    }

    static let names = TradeFixtures.names("Piastrellista", "posatore", "posatrice")

    /// The tiler's names with a name for a man and one for a woman.
    static func gendered(_ masculine: String, _ feminine: String) -> TradeNames {
        TradeNames(
            shown: "Posatore/posatrice", gendered: GenderedName(masculine: masculine, feminine: feminine),
            aliases: ["piastrellista"])
    }

    static func cv(
        market: Market = .italy, language: String = "it", names: TradeNames = names,
        roleNames: [String: RoleName] = [:], employerTypes: [String] = ["impresa"], summary: [SummaryBand] = summary,
        roles: [Line] = [role], skills: [Line] = [skill], norms: [NormRef] = [norm]
    ) -> TradeCV {
        TradeCV(
            trade: "piastrellista", market: market, language: language, names: names, roleNames: roleNames,
            vocabulary: Vocabulary(
                slots: ["anni"], flags: ["patente"], roles: ["capocantiere"], employerTypes: employerTypes,
                acronyms: ["DPI", "CQC"]),
            summary: summary, roles: roles,
            skills: skills, norms: norms,
            provenance: TradeFixtures.provenance)
    }

    /// The tiler with one more role, of `first` and two plain wordings.
    static func cv(adding id: String, _ first: Forms) -> TradeCV { cv(adding: TradeFixtures.line(id, three(first))) }

    /// The tiler with one more role.
    static func cv(adding line: Line) -> TradeCV { cv(roles: [role, line]) }

    /// Core lines of one wording each, as a core line reads the same in every CV, that share no more than one word of
    /// two with each other.
    static func coreRoles(_ count: Int) -> [Line] {
        let words = ["alfa", "beta", "gamma", "delta", "sigma", "omega", "kappa", "theta", "zeta"]
        return words.prefix(count).enumerated().map { index, word in
            TradeFixtures.line("c\(index)", TradeFixtures.neutral("Fase \(word)"), core: true)
        }
    }

    /// Core skills, each a short name of its own.
    static func coreSkills(_ count: Int) -> [Line] {
        let names = ["Marmo", "Granito", "Cotto", "Mosaico", "Resina", "Ardesia", "Travertino", "Porfido", "Clinker"]
        return names.prefix(count).enumerated().map { TradeFixtures.skill("k\($0.offset)", $0.element, core: true) }
    }

    /// A role on the person's one workplace, `only:type` or its negation, whose three wordings of kerbs laid in `place`
    /// share more than half their words with those of any other place (#864).
    static func kerbs(_ id: String, in place: String, only type: String, negated: Bool = false) -> Line {
        TradeFixtures.line(id, TradeFixtures.neutral(
            "Posa di cordoli stradali in \(place)", "Montaggio di cordoli stradali in \(place)",
            "Sistemazione di cordoli stradali in \(place)"), requires: [Requirement(.only, type, negated: negated)])
    }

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
            "no fact, but a second sentence: a capital that starts a sentence after a full stop", CheckSample.cv(summary: [
                SummaryBand(band: .junior, sentences: [
                    TradeFixtures.line("s1", TradeFixtures.neutral(
                        "Posa piastrelle da {anni} anni. Lavora con cura.", "Lavora come piastrellista da {anni} anni.",
                        "Da {anni} anni riveste pavimenti e pareti.")),
                ]),
            ]), kinds: [.notOneSentence]),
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
        // One sentence a line: the caps count lines
        CheckRow(
            "refused: a role of two sentences", CheckSample.cv(adding: "r2", .neutral("Stucca le fughe. Sigilla i giunti")),
            kinds: [.notOneSentence]),
        CheckRow(
            "refused: a second sentence after a question mark, in a gendered wording",
            CheckSample.cv(adding: TradeFixtures.line("r2", CheckSample.threeEach(.gendered(
                masculine: "Preciso nelle fughe? Sempre", feminine: "Precisa nelle fughe")))),
            kinds: [.notOneSentence]),
        CheckRow(
            "refused: a second sentence that starts with a slot", CheckSample.cv(summary: [
                SummaryBand(band: .junior, sentences: [
                    TradeFixtures.line("s1", TradeFixtures.neutral(
                        "Posa di piastrelle. {anni} anni di lavoro.", "Lavora come piastrellista da {anni} anni.",
                        "Da {anni} anni riveste pavimenti e pareti.")),
                ]),
            ]), kinds: [.notOneSentence]),
        CheckRow(
            "kept: an abbreviation before a word in lower case, and a full stop at the end",
            CheckSample.cv(adding: "r2", .neutral("Rivestimenti in cotto ecc. e mosaico.")), kinds: []),
        CheckRow(
            "refused: an abbreviation before a capitalised word, in German too: abbreviations are written in full",
            CheckSample.cv(
                market: .germany, language: "de",
                roles: [TradeFixtures.line("r1", CheckSample.threeInGerman("Verlegen von Fliesen, z. B. Mosaik"))],
                norms: []),
            lists: [], kinds: [.notOneSentence]),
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
        CheckRow(
            "kept: a duty for juniors and one for the others, never printed together, alike", CheckSample.cv(roles: [
                TradeFixtures.line("r1", TradeFixtures.neutral(
                    "Posa di pavimenti in gres con un tutor", "Pavimenti in gres posati in affiancamento",
                    "Posa affiancata di pavimenti in gres"), requires: [Requirement(.band, "junior", negated: false)]),
                TradeFixtures.line("r2", TradeFixtures.neutral(
                    "Posa di pavimenti in gres in autonomia", "Pavimenti in gres posati da solo",
                    "Posa autonoma di pavimenti in gres"), requires: [Requirement(.band, "junior", negated: true)]),
            ]), kinds: []),
        CheckRow(
            "kept: a junior sentence and a duty for seniors alike", CheckSample.cv(roles: [
                CheckSample.role, TradeFixtures.line("r2", TradeFixtures.neutral(
                    "Posa piastrelle da {anni} anni, guidando la squadra.", "Lavora come piastrellista da {anni} anni.",
                    "Da {anni} anni riveste pavimenti e pareti."), requires: [Requirement(.band, "senior", negated: false)]),
            ]), kinds: []),
        CheckRow(
            "kept: a duty for the site manager and one for the others alike", CheckSample.cv(roles: [
                CheckSample.role,
                TradeFixtures.line("r2", TradeFixtures.neutral(
                    "Stuccatura delle fughe guidando la squadra", "Fughe stuccate con la squadra",
                    "Stuccatura con la squadra"), requires: [Requirement(.role, "capocantiere", negated: false)]),
                TradeFixtures.line("r3", TradeFixtures.neutral(
                    "Stuccatura delle fughe aiutando la squadra", "Fughe stuccate per la squadra",
                    "Stuccatura per la squadra"), requires: [Requirement(.role, "capocantiere", negated: true)]),
            ]), kinds: []),
        CheckRow(
            "refused: a duty for juniors that repeats a junior sentence", CheckSample.cv(roles: [
                CheckSample.role, TradeFixtures.line("r2", TradeFixtures.neutral(
                    "Posa piastrelle da {anni} anni, con un tutor.", "Lavora come piastrellista da {anni} anni.",
                    "Da {anni} anni riveste pavimenti e pareti."), requires: [Requirement(.band, "junior", negated: false)]),
            ]), kinds: [.repeatsALine]),
        CheckRow(
            "refused: two duties of conditions one person can meet together, alike", CheckSample.cv(roles: [
                TradeFixtures.line("r1", CheckSample.role.forms, requires: [
                    Requirement(.band, "junior", negated: false), Requirement(.role, "capocantiere", negated: false),
                ]),
                TradeFixtures.line("r2", TradeFixtures.neutral(
                    "Posa accurata di pavimenti in gres", "Pavimentazione accurata con lastre di gres",
                    "Messa in opera accurata di pavimenti in gres"),
                    requires: [
                        Requirement(.role, "capocantiere", negated: false), Requirement(.band, "senior", negated: true),
                    ]),
            ]), kinds: [.repeatsALine]),
        // A norm
        CheckRow(
            "refused: a norm the list does not have", CheckSample.cv(
                norms: [TradeFixtures.norm("N-9", "Posa di piastrelle", name: "Norma N-1")]), kinds: [.normNotOnList]),
        CheckRow(
            "refused: a norm under another title", CheckSample.cv(
                norms: [TradeFixtures.norm("N-1", "Posa di mosaici", name: "Norma N-1")]), kinds: [.normNotOnList]),
        CheckRow(
            "refused: a norm on another market's list", CheckSample.cv(
                norms: [TradeFixtures.norm("N-2", "Fliesenlegen", name: "Norm N-2")]),
            lists: [CheckSample.list, NormList(
                market: .germany, list: "elenco-prova", date: "2026-12-01",
                entries: [NormEntry(id: "N-2", title: "Fliesenlegen", url: "https://example.org/N-2", name: "Norm N-2")])],
            kinds: [.normNotOnList]),
        CheckRow(
            "refused: a norm under another short name than its list's",
            CheckSample.cv(norms: [TradeFixtures.norm("N-1", "Posa di piastrelle", name: "Norma 1")]), kinds: [.normNotOnList]),
        CheckRow(
            "refused: a norm whose entry in the list has no short name", CheckSample.cv(),
            lists: [NormList(
                market: .italy, list: "elenco-prova", date: "2026-12-01",
                entries: [NormEntry(id: "N-1", title: "Posa di piastrelle", url: "https://example.org/N-1", name: nil)])],
            kinds: [.normNotOnList]),
        CheckRow(
            "refused: a norm on a condition the vocabulary does not declare", CheckSample.cv(norms: [TradeFixtures.norm(
                "N-1", "Posa di piastrelle", name: "Norma N-1", requires: [Requirement(.flag, "camion", negated: false)])]),
            kinds: [.undeclaredToken]),
        CheckRow(
            "kept: a norm on a declared condition", CheckSample.cv(norms: [TradeFixtures.norm(
                "N-1", "Posa di piastrelle", name: "Norma N-1", requires: [Requirement(.flag, "patente", negated: false)])]),
            kinds: []),
        // Gendered wordings
        CheckRow(
            "warned: a line with gendered wordings only", CheckSample.cv(adding: TradeFixtures.line("r2", [
                .gendered(masculine: "Piastrellista preciso", feminine: "Piastrellista precisa"),
                .gendered(masculine: "Posatore attento", feminine: "Posatrice attenta"),
                .gendered(masculine: "Rivestitore esperto", feminine: "Rivestitrice esperta"),
            ])), kinds: [.onlyGendered]),
        CheckRow(
            "kept: three gendered pairs beside three neutral wordings, three for each reader",
            CheckSample.cv(adding: TradeFixtures.line("r2", CheckSample.threeEach(
                .gendered(masculine: "Piastrellista preciso", feminine: "Piastrellista precisa")))), kinds: []),
        CheckRow(
            "refused: a gendered pair beside two neutral wordings, as a person with no gender reads only those two",
            CheckSample.cv(adding: TradeFixtures.line("r2", [
                .neutral("Lavoro preciso"), .gendered(masculine: "Piastrellista preciso", feminine: "Piastrellista precisa"),
                .neutral("Cura dei dettagli"),
            ])), kinds: [.tooFewWordings]),
        CheckRow(
            "refused: three neutral wordings beside two pairs, as a person who gave a gender reads only the pairs",
            CheckSample.cv(adding: TradeFixtures.line("r2", Array(CheckSample.threeEach(
                .gendered(masculine: "Piastrellista preciso", feminine: "Piastrellista precisa")).dropFirst()))),
            kinds: [.tooFewWordings]),
        CheckRow(
            "refused: three pairs that share one masculine text, as a man reads one wording",
            CheckSample.cv(adding: TradeFixtures.line("r2", [
                .gendered(masculine: "Piastrellista preciso", feminine: "Piastrellista precisa"),
                .gendered(masculine: "Piastrellista preciso", feminine: "Posatrice attenta"),
                .gendered(masculine: "Piastrellista preciso", feminine: "Rivestitrice esperta"),
                .neutral("Lavoro preciso"), .neutral("Cura dei dettagli"), .neutral("Posa accurata"),
            ])), kinds: [.tooFewWordings]),
        CheckRow(
            "refused: three pairs that share one feminine text, as a woman reads one wording",
            CheckSample.cv(adding: TradeFixtures.line("r2", [
                .gendered(masculine: "Piastrellista preciso", feminine: "Piastrellista precisa"),
                .gendered(masculine: "Posatore attento", feminine: "Piastrellista precisa"),
                .gendered(masculine: "Rivestitore esperto", feminine: "Piastrellista precisa"),
                .neutral("Lavoro preciso"), .neutral("Cura dei dettagli"), .neutral("Posa accurata"),
            ])), kinds: [.tooFewWordings]),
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
            "refused: a brace closed and never opened",
            CheckSample.cv(adding: "r2", .neutral("Rivestimento di bagni da anni}")),
            kinds: [.undeclaredToken]),
        // A number slot with its noun, singular after one
        CheckRow(
            "kept: a number slot with its noun in the singular and the plural",
            CheckSample.cv(adding: "r2", .neutral("Rivestimento di bagni da {anni|anno|anni}")), kinds: []),
        CheckRow(
            "refused: a number slot with one noun",
            CheckSample.cv(adding: "r2", .neutral("Rivestimento di bagni da {anni|anno}")), kinds: [.undeclaredToken]),
        CheckRow(
            "refused: a number slot with an empty noun",
            CheckSample.cv(adding: "r2", .neutral("Rivestimento di bagni da {anni|anno|}")), kinds: [.undeclaredToken]),
        CheckRow(
            "refused: a number slot whose noun is two words",
            CheckSample.cv(adding: "r2", .neutral("Rivestimento di bagni da {anni|un anno|anni}")),
            kinds: [.undeclaredToken]),
        CheckRow(
            "refused: a number slot the vocabulary does not declare",
            CheckSample.cv(adding: "r2", .neutral("Rivestimento di bagni da {mesi|mese|mesi}")),
            kinds: [.undeclaredToken]),
        CheckRow(
            "refused: a capitalised noun after a number, outside German",
            CheckSample.cv(adding: "r2", .neutral("Rivestimento di bagni da {anni|Anno|Anni}")), kinds: [.statesAFact]),
        CheckRow(
            "kept: a German noun after a number, capitalised by the language", CheckSample.cv(
                market: .germany, language: "de",
                roles: [TradeFixtures.line("r1", CheckSample.threeInGerman("Fliesenlegen seit {anni|Jahr|Jahren}"))],
                norms: []),
            lists: [], kinds: []),
        CheckRow(
            "refused: a noun after a number with a capital after its first letter, in German too", CheckSample.cv(
                market: .germany, language: "de",
                roles: [TradeFixtures.line("r1", CheckSample.threeInGerman("Fliesenlegen seit {anni|JAhr|Jahren}"))],
                norms: []),
            lists: [], kinds: [.statesAFact]),
        CheckRow(
            "kept: a declared condition, negated, and a declared slot", CheckSample.cv(adding: TradeFixtures.line(
                "r2", CheckSample.three(.neutral("Guida del furgone per {anni} anni")),
                requires: [Requirement(.flag, "patente", negated: true), Requirement(.had, "impresa", negated: false),
                           Requirement(.role, "capocantiere", negated: false)])), kinds: []),
        CheckRow(
            "refused: a condition on the one workplace, an employer type the vocabulary does not declare",
            CheckSample.cv(adding: TradeFixtures.line(
                "r2", CheckSample.three(.neutral("Posa di cordoli stradali")),
                requires: [Requirement(.only, "cantiere", negated: true)])), kinds: [.undeclaredToken]),
        CheckRow(
            "kept: a condition on the one workplace, a declared employer type",
            CheckSample.cv(adding: TradeFixtures.line(
                "r2", CheckSample.three(.neutral("Posa di cordoli stradali")),
                requires: [Requirement(.only, "impresa", negated: false)])), kinds: []),
        CheckRow(
            "kept: a line on the one workplace and a line on its negation, alike, as no person gets both",
            CheckSample.cv(roles: [
                CheckSample.role, CheckSample.kerbs("r2", in: "cantiere", only: "impresa"),
                CheckSample.kerbs("r3", in: "strada", only: "impresa", negated: true),
            ]), kinds: []),
        CheckRow(
            "kept: lines on two different one workplaces, alike, as a person has one", CheckSample.cv(
                employerTypes: ["impresa", "strade"], roles: [
                    CheckSample.role, CheckSample.kerbs("r2", in: "cantiere", only: "impresa"),
                    CheckSample.kerbs("r3", in: "strada", only: "strade"),
                ]), kinds: []),
        CheckRow(
            "refused: two lines on the same one workplace, alike", CheckSample.cv(roles: [
                CheckSample.role, CheckSample.kerbs("r2", in: "cantiere", only: "impresa"),
                CheckSample.kerbs("r3", in: "strada", only: "impresa"),
            ]), kinds: [.repeatsALine]),
        CheckRow(
            "refused: a line on one workplace and a line that negates another, alike, as one person gets both",
            CheckSample.cv(employerTypes: ["impresa", "strade"], roles: [
                CheckSample.role, CheckSample.kerbs("r2", in: "cantiere", only: "impresa"),
                CheckSample.kerbs("r3", in: "strada", only: "strade", negated: true),
            ]), kinds: [.repeatsALine]),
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
            "kept: a skill of one short name, beside a role of three wordings", CheckSample.cv(skills: [
                CheckSample.skill, TradeFixtures.skill("k2", "Lettura dei disegni"),
            ]), kinds: []),
        CheckRow(
            "refused: a skill with three wordings", CheckSample.cv(skills: [
                CheckSample.skill,
                TradeFixtures.line("k2", TradeFixtures.neutral("Lettura dei disegni", "Disegni di posa", "Lettura delle tavole")),
            ]), kinds: [.notAShortName]),
        CheckRow(
            "refused: a skill written as a sentence", CheckSample.cv(skills: [TradeFixtures.skill("k1", "Taglio del marmo.")]),
            kinds: [.notAShortName]),
        CheckRow(
            "refused: a skill written as a list", CheckSample.cv(skills: [TradeFixtures.skill("k1", "Marmo, granito")]),
            kinds: [.notAShortName]),
        CheckRow(
            "refused: a skill with a slot", CheckSample.cv(skills: [TradeFixtures.skill("k1", "Marmo da {anni} anni")]),
            kinds: [.notAShortName]),
        CheckRow(
            "refused: a skill longer than a chip", CheckSample.cv(skills: [
                TradeFixtures.skill("k1", "Taglio del marmo e del granito con la mola ad acqua"),
            ]), kinds: [.notAShortName]),
        CheckRow(
            "kept: a skill of 48 characters", CheckSample.cv(skills: [
                TradeFixtures.skill("k1", "Taglio del marmo e del granito con mola ad acqua"),
            ]), kinds: []),
        CheckRow(
            "kept: a skill that is a declared acronym", CheckSample.cv(skills: [CheckSample.skill, TradeFixtures.skill("k2", "DPI")]),
            kinds: []),
        // Acronyms
        CheckRow(
            "kept: a declared acronym inside a sentence", CheckSample.cv(adding: "r2", .neutral("Uso dei DPI in cantiere")),
            kinds: []),
        CheckRow(
            "refused: an acronym the vocabulary does not declare",
            CheckSample.cv(adding: "r2", .neutral("Uso del PLC in cantiere")), kinds: [.statesAFact]),
        CheckRow(
            "refused: a brand written in capitals, which no vocabulary declares",
            CheckSample.cv(adding: "r2", .neutral("Lavoro per FIAT")), kinds: [.statesAFact]),
        CheckRow(
            "refused: a declared acronym joined to other letters", CheckSample.cv(adding: "r2", .neutral("Uso dei DPIx")),
            kinds: [.statesAFact]),
        // A driving-licence category after the market's word for a driving licence (#857)
        CheckRow(
            "kept: a skill of a licence category after the licence word, beside a declared acronym",
            CheckSample.cv(skills: [CheckSample.skill, TradeFixtures.skill("k2", "Patente C e CQC merci")]), kinds: []),
        CheckRow(
            "kept: a category of two letters after the licence word",
            CheckSample.cv(adding: "r2", .neutral("Patente CE")), kinds: []),
        CheckRow(
            "kept: a category after the licence word in lower case, inside a sentence",
            CheckSample.cv(adding: "r2", .neutral("Guida di autotreni con patente CE")), kinds: []),
        CheckRow(
            "kept: two categories after the plural licence word, joined by «e»",
            CheckSample.cv(adding: "r2", .neutral("Patenti C e CE")), kinds: []),
        CheckRow(
            "kept: two categories joined by a comma, one with a digit",
            CheckSample.cv(adding: "r2", .neutral("Patente B, C1")), kinds: []),
        CheckRow(
            "kept: two categories with digits joined by a slash",
            CheckSample.cv(adding: "r2", .neutral("Patente C1/C1E")), kinds: []),
        CheckRow(
            "kept: two categories joined by a slash with spaces around it",
            CheckSample.cv(adding: "r2", .neutral("Patente C / CE")), kinds: []),
        CheckRow(
            "kept: a category before «e» that ends the line",
            CheckSample.cv(adding: "r2", .neutral("Patente C e")), kinds: []),
        CheckRow(
            "kept: a category before a comma that ends the line",
            CheckSample.cv(adding: "r2", .neutral("Patente B,")), kinds: []),
        CheckRow(
            "refused: a capitalised word joined to a category by «e»",
            CheckSample.cv(adding: "r2", .neutral("Patente C e Roma")), kinds: [.statesAFact]),
        CheckRow(
            "refused: a year after a category, not joined to it",
            CheckSample.cv(adding: "r2", .neutral("Patente C 2019")), kinds: [.statesAFact]),
        CheckRow(
            "refused: a year after a category with a digit, not joined to it",
            CheckSample.cv(adding: "r2", .neutral("Patente C1 2020")), kinds: [.statesAFact]),
        CheckRow(
            "refused: a category after a word for another permit",
            CheckSample.cv(adding: "r2", .neutral("Brevetto C")), kinds: [.statesAFact]),
        CheckRow(
            "refused: a category after a word that starts like the licence word",
            CheckSample.cv(adding: "r2", .neutral("Patentino C")), kinds: [.statesAFact]),
        CheckRow(
            "refused: a category after a word that shares the licence word's stem",
            CheckSample.cv(adding: "r2", .neutral("Patentata C")), kinds: [.statesAFact]),
        CheckRow(
            "refused: a category after another word than the licence's",
            CheckSample.cv(adding: "r2", .neutral("Categoria C")), kinds: [.statesAFact]),
        CheckRow(
            "refused: a category of two letters after another word than the licence's",
            CheckSample.cv(adding: "r2", .neutral("Classe CE")), kinds: [.statesAFact]),
        CheckRow(
            "refused: a category with a digit and no licence word",
            CheckSample.cv(adding: "r2", .neutral("C1 in corso")), kinds: [.statesAFact]),
        CheckRow(
            "refused: a letter after the licence word that is no category",
            CheckSample.cv(adding: "r2", .neutral("Patente Z")), kinds: [.statesAFact]),
        CheckRow(
            "refused: a letter and a digit after the licence word that are no category",
            CheckSample.cv(adding: "r2", .neutral("Patente C2")), kinds: [.statesAFact]),
        CheckRow(
            "refused: a category before the licence word",
            CheckSample.cv(adding: "r2", .neutral("Guida con la C in patente")), kinds: [.statesAFact]),
        CheckRow(
            "refused: a second category not joined to the first",
            CheckSample.cv(adding: "r2", .neutral("Patente C CE")), kinds: [.statesAFact]),
        CheckRow(
            "refused: a category after the Italian licence word in a market whose licence word is not declared",
            CheckSample.cv(
                market: .france, language: "fr",
                roles: [TradeFixtures.line("r1", CheckSample.three(.neutral("Patente C1")))], norms: []),
            lists: [], kinds: [.statesAFact]),
        // Bands
        CheckRow(
            "kept: a condition on a band, negated", CheckSample.cv(adding: TradeFixtures.line(
                "r2", CheckSample.three(.neutral("Guida dei colleghi in cantiere")),
                requires: [Requirement(.band, "junior", negated: true), Requirement(.band, "senior", negated: false)])),
            kinds: []),
        CheckRow(
            "refused: a condition on a band that is none of the three", CheckSample.cv(adding: TradeFixtures.line(
                "r2", CheckSample.three(.neutral("Guida dei colleghi in cantiere")),
                requires: [Requirement(.band, "esperto", negated: false)])), kinds: [.undeclaredToken]),
        // The names of the trade
        CheckRow(
            "kept: a shown name that starts with a capital and joins two forms with a slash",
            CheckSample.cv(names: TradeFixtures.names("Posatore/posatrice di piastrelle", "piastrellista")), kinds: []),
        CheckRow(
            "refused: a shown name with a brand in it", CheckSample.cv(names: TradeFixtures.names("Piastrellista Mapei")),
            kinds: [.statesAFact]),
        CheckRow(
            "refused: an alias with a digit", CheckSample.cv(names: TradeFixtures.names("Piastrellista", "posatore di 2 livello")),
            kinds: [.statesAFact]),
        CheckRow(
            "refused: an alias written as a list", CheckSample.cv(names: TradeFixtures.names("Piastrellista", "posatore, mosaicista")),
            kinds: [.notAShortName]),
        CheckRow(
            "kept: a name for a man and one for a woman, each starting with a capital",
            CheckSample.cv(names: CheckSample.gendered("Posatore di piastrelle", "Posatrice di piastrelle")),
            kinds: []),
        CheckRow(
            "refused: a masculine name with a brand in it",
            CheckSample.cv(names: CheckSample.gendered("Posatore Mapei", "Posatrice di piastrelle")),
            kinds: [.statesAFact]),
        CheckRow(
            "refused: a feminine name written as a list",
            CheckSample.cv(names: CheckSample.gendered("Posatore", "Posatrice, mosaicista")), kinds: [.notAShortName]),
        // The names of the job at a workplace
        CheckRow(
            "kept: a name of the job at an employer type of the vocabulary, other than the trade's",
            CheckSample.cv(roleNames: ["impresa": RoleName(shown: "Mosaicista")]), kinds: []),
        CheckRow(
            "kept: a job named as the trade for a person with no gender, and otherwise for a man and a woman",
            CheckSample.cv(roleNames: [
                "impresa": RoleName(
                    shown: "Piastrellista", gendered: GenderedName(masculine: "Mosaicista", feminine: "Mosaicista")),
            ]), kinds: []),
        CheckRow(
            "kept: a job named as the trade for a woman only",
            CheckSample.cv(names: CheckSample.gendered("Posatore", "Posatrice"), roleNames: [
                "impresa": RoleName(
                    shown: "Posatore/posatrice",
                    gendered: GenderedName(masculine: "Mosaicista", feminine: "Posatrice")),
            ]), kinds: []),
        CheckRow(
            "refused: a name of the job at a workplace the vocabulary does not declare",
            CheckSample.cv(roleNames: ["cantiere": RoleName(shown: "Mosaicista")]), kinds: [.undeclaredToken]),
        CheckRow(
            "refused: a blank name of the job", CheckSample.cv(roleNames: ["impresa": RoleName(shown: " ")]),
            kinds: [.notAShortName]),
        CheckRow(
            "refused: an empty feminine name of the job",
            CheckSample.cv(roleNames: [
                "impresa": RoleName(shown: "Mosaicista", gendered: GenderedName(masculine: "Mosaicista", feminine: "")),
            ]), kinds: [.notAShortName]),
        CheckRow(
            "refused: a name of the job with a brand in it",
            CheckSample.cv(roleNames: ["impresa": RoleName(shown: "Posatore Mapei")]), kinds: [.statesAFact]),
        CheckRow(
            "refused: a name of the job that is the trade's, which changes nothing",
            CheckSample.cv(roleNames: ["impresa": RoleName(shown: "Piastrellista")]), kinds: [.sameAsTheTrade]),
        CheckRow(
            "refused: names of the job that are the trade's for every reader, which change nothing",
            CheckSample.cv(names: CheckSample.gendered("Posatore", "Posatrice"), roleNames: [
                "impresa": RoleName(
                    shown: "Posatore/posatrice", gendered: GenderedName(masculine: "Posatore", feminine: "Posatrice")),
            ]), kinds: [.sameAsTheTrade]),
        // The core of the trade
        CheckRow(
            "refused: more core roles than a job prints", CheckSample.cv(roles: CheckSample.coreRoles(9)),
            kinds: [.tooManyCoreLines]),
        CheckRow("kept: as many core roles as a job prints", CheckSample.cv(roles: CheckSample.coreRoles(8)), kinds: []),
        CheckRow(
            "refused: core roles that fill a job's print and leave no place for a duty of a level",
            CheckSample.cv(roles: CheckSample.coreRoles(8) + [TradeFixtures.line(
                "level", CheckSample.three(.neutral("Coordinamento della squadra")),
                requires: [Requirement(.band, "senior", negated: false)])]),
            kinds: [.levelDutyDoesNotFit]),
        CheckRow(
            "kept: core roles that leave one place for a duty of a level",
            CheckSample.cv(roles: CheckSample.coreRoles(7) + [TradeFixtures.line(
                "level", CheckSample.three(.neutral("Coordinamento della squadra")),
                requires: [Requirement(.band, "senior", negated: false)])]),
            kinds: []),
        CheckRow(
            "refused: more core sentences in a band than a summary prints", CheckSample.cv(summary: [
                SummaryBand(band: .junior, sentences: CheckSample.coreRoles(4)),
            ]), kinds: [.tooManyCoreLines]),
        CheckRow(
            "refused: more core skills than a CV prints", CheckSample.cv(skills: CheckSample.coreSkills(9)),
            kinds: [.tooManyCoreLines]),
        CheckRow(
            "refused: a role of a neutral wording and a gendered pair, which is one wording",
            CheckSample.cv(adding: TradeFixtures.line("r2", [
                .neutral("Lavoro preciso"), .gendered(masculine: "Piastrellista preciso", feminine: "Piastrellista precisa"),
            ])), kinds: [.tooFewWordings]),
        CheckRow(
            "refused: a summary sentence of a neutral wording and two gendered pairs, one and two for its readers",
            CheckSample.cv(summary: [
                SummaryBand(band: .junior, sentences: [
                    TradeFixtures.line("s1", [
                        .neutral("Posa piastrelle da {anni} anni."),
                        .gendered(masculine: "Piastrellista da {anni} anni", feminine: "Piastrellista da {anni} anni"),
                        .gendered(
                            masculine: "Posatore esperto da {anni} anni", feminine: "Posatrice esperta da {anni} anni"),
                    ]),
                ]),
            ]), kinds: [.tooFewWordings]),
        // A core line reads the same in every CV: one wording for each reader
        CheckRow(
            "refused: a core role with three wordings", CheckSample.cv(roles: [
                CheckSample.role,
                TradeFixtures.line("r2", TradeFixtures.neutral(
                    "Stuccatura delle fughe", "Sigillatura dei giunti", "Rifinitura dei bordi"), core: true),
            ]), kinds: [.tooManyWordings]),
        CheckRow(
            "refused: a core role with two neutral wordings", CheckSample.cv(roles: [
                CheckSample.role,
                TradeFixtures.line(
                    "r2", TradeFixtures.neutral("Stuccatura delle fughe", "Sigillatura dei giunti"), core: true),
            ]), kinds: [.tooManyWordings]),
        CheckRow(
            "refused: a core role with one neutral wording and two gendered pairs", CheckSample.cv(roles: [
                CheckSample.role,
                TradeFixtures.line("r2", [
                    .neutral("Stuccatura delle fughe"),
                    .gendered(masculine: "Stuccatore delle fughe", feminine: "Stuccatrice delle fughe"),
                    .gendered(masculine: "Sigillatore dei giunti", feminine: "Sigillatrice dei giunti"),
                ], core: true),
            ]), kinds: [.tooManyWordings]),
        CheckRow(
            "kept: a core role of one neutral wording and one gendered pair, one for each reader",
            CheckSample.cv(roles: [
                CheckSample.role,
                TradeFixtures.line("r2", [
                    .neutral("Stuccatura delle fughe"),
                    .gendered(masculine: "Stuccatore delle fughe", feminine: "Stuccatrice delle fughe"),
                ], core: true),
            ]), kinds: []),
        CheckRow(
            "kept: a core summary sentence of one wording", CheckSample.cv(summary: [
                SummaryBand(band: .junior, sentences: [
                    TradeFixtures.line("s1", TradeFixtures.neutral("Posa piastrelle da {anni|anno|anni}."), core: true),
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

    @Test("Each category of Directive 2006/126/EC is no fact after the licence word", arguments: [
        "AM", "A1", "A2", "A", "B1", "B", "BE", "C1", "C1E", "C", "CE", "D1", "D1E", "D", "DE",
    ])
    func acceptsACategory(category: String) {
        let found = faults(of: CheckSample.cv(adding: "r2", .neutral("Patente \(category)")), norms: [CheckSample.list])

        #expect(found.isEmpty, "\(found.map { "\($0.place): \($0.reason)" })")
    }

    @Test(
        "Letters, or letters and digits, that the directive does not list stay a fact after the licence word",
        arguments: ["E", "B2", "CE1", "AB", "M"])
    func refusesWhatIsNoCategory(written: String) {
        let found = faults(of: CheckSample.cv(adding: "r2", .neutral("Patente \(written)")), norms: [CheckSample.list])

        #expect(found.map(\.kind) == [.statesAFact], "\(found.map { "\($0.place): \($0.reason)" })")
    }

    @Test("The two fixtures pass, with a warning for each line that has gendered wordings only")
    func theFixturesPass() {
        let italian = faults(of: TradeFixtures.italian, norms: [NormList(
            market: .italy, list: "elenco-prova", date: "2026-12-01",
            entries: [NormEntry(
                id: "N-1", title: "Lucidatura di manufatti in bronzo", url: "https://example.org/N-1", name: "Norma N-1")])])
        let french = faults(of: TradeFixtures.french, norms: [])

        #expect(italian.map { "\($0.place) \($0.kind)" } == ["roles.rg-attento onlyGendered"], "\(italian)")
        #expect(french.map { "\($0.place) \($0.kind)" } == ["roles.rg-attentif onlyGendered"], "\(french)")
        #expect((italian + french).allSatisfy { $0.isWarning }, "a line with gendered wordings only is a warning")
    }

    @Test("Too few wordings for a reader, over one in a core line, and a skill that is no short name: each with why")
    func tooFewWordingsNamesTheLine() {
        let cv = CheckSample.cv(
            roles: [
                CheckSample.role,
                TradeFixtures.line("r2", [
                    .neutral("Lavoro preciso"),
                    .gendered(masculine: "Piastrellista preciso", feminine: "Piastrellista precisa"),
                ]),
                TradeFixtures.line(
                    "r3", TradeFixtures.neutral("Stuccatura delle fughe", "Sigillatura dei giunti"), core: true),
            ],
            skills: [
                CheckSample.skill, TradeFixtures.line("k2", TradeFixtures.neutral("Disegni di posa", "Tavole di posa")),
                TradeFixtures.skill("k3", "Pose a spina, a correre"),
            ])

        let found = faults(of: cv, norms: [CheckSample.list])

        #expect(found.map { "\($0.place): \($0.reason)" } == [
            "roles.r2: the line needs three different wordings for each reader, neutral ones and, when it has any, "
                + "masculine and feminine pairs: it has 1 neutral and 1 pair, 1 masculine and 1 feminine texts",
            "roles.r3: a core line reads the same in every CV, one wording for each reader: it has 2 neutral and 0 "
                + "pairs, 0 masculine and 0 feminine texts",
            "skills.k2: a skill is one neutral short name, it has 2 wordings or a gendered one",
            "skills.k3: \"Pose a spina, a correre\" reads as a sentence or a list: a short name names one thing, with no . , ; "
                + "or :",
        ])
    }

    @Test("A fact names the acronyms as the way to accept a word of the trade, and a norm names its list's short name")
    func reasonsSayWhatToDo() {
        let cv = CheckSample.cv(
            roles: [CheckSample.role, TradeFixtures.line("r2", CheckSample.three(.neutral("Uso del PLC in cantiere")))],
            norms: [TradeFixtures.norm("N-1", "Posa di piastrelle", name: "Norma 1")])

        let found = faults(of: cv, norms: [CheckSample.list])

        #expect(found.map { "\($0.place): \($0.reason)" } == [
            "roles.r2: \"PLC\" in \"Uso del PLC in cantiere\" is a fact only the person can state: make it a slot, or "
                + "declare it among the acronyms if it is one of the trade's",
            "norms[0]: N-1 is named \"Norma 1\", and the list names it \"Norma N-1\"",
        ])
    }

    @Test("The names of the job at each workplace are checked as the trade's names are, and each fault says why")
    func roleNamesSayWhy() {
        let cv = CheckSample.cv(roleNames: [
            "impresa": RoleName(shown: "Piastrellista"),
            "cantiere": RoleName(
                shown: "Mosaicista",
                gendered: GenderedName(masculine: "Mosaicista Mapei", feminine: "Mosaicista, posatrice")),
        ])

        let found = faults(of: cv, norms: [CheckSample.list])

        #expect(found.map { "\($0.place) \($0.kind): \($0.reason)" } == [
            "roleNames.cantiere undeclaredToken: the employer type cantiere is not in the vocabulary",
            "roleNames.cantiere.masculine statesAFact: \"Mapei\" in \"Mosaicista Mapei\" is a fact only the person can "
                + "state: make it a slot, or declare it among the acronyms if it is one of the trade's",
            "roleNames.cantiere.feminine notAShortName: \"Mosaicista, posatrice\" reads as a sentence or a list: a "
                + "short name names one thing, with no . , ; or :",
            "roleNames.impresa sameAsTheTrade: the job is named as the trade for every reader, which changes nothing: "
                + "leave the employer type out of roleNames",
        ], "the employer types in order, and for each its key, then its names, then what it changes")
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
