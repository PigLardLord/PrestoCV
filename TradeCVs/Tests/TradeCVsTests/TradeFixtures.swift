import TradeCVs

/// Two invented trades: a bell polisher in Italian and in French, two languages whose wordings have a gender.
enum TradeFixtures {
    static func line(_ id: String, _ forms: [Forms], requires: [Requirement] = [], core: Bool = false) -> Line {
        Line(id: id, forms: forms, requires: requires, core: core, origin: .written, source: "fixture")
    }

    /// A skill: a line whose one neutral wording is its short name.
    static func skill(_ id: String, _ name: String, requires: [Requirement] = [], core: Bool = false) -> Line {
        line(id, [.neutral(name)], requires: requires, core: core)
    }

    static func names(_ shown: String, _ aliases: String...) -> TradeNames { TradeNames(shown: shown, aliases: aliases) }

    /// A norm of the test list `elenco-prova`, printed for everyone unless it requires something.
    static func norm(_ id: String, _ title: String, name: String, requires: [Requirement] = []) -> NormRef {
        NormRef(list: "elenco-prova", id: id, title: title, name: name, requires: requires)
    }

    static func neutral(_ texts: String...) -> [Forms] { texts.map { .neutral($0) } }

    static let provenance = Provenance(promptVersion: "fixture-1", date: "2026-12-07", inputsHash: "0")

    // MARK: Italian

    /// The bell polisher in Italian. Lines `r1`-`r4` are typical, with five wordings each; the `rc-` lines need an
    /// answer; the `rg-` lines have gendered wordings. Every summary sentence and role has three wordings or more for
    /// each reader, as the check asks; where a test pins the text printed for `persona-1`, that wording is the one its
    /// seed picks. The
    /// twelve skills are short names, `k1` and `k2` the core, `k12` an acronym of the trade: more than a filled CV prints.
    /// The trade has a name for a man and one for a woman, which head the CV of a person who gave a gender.
    static let italian = TradeCV(
        trade: "lucidatore di campane", market: .italy, language: "it",
        names: TradeNames(
            shown: "Lucidatore/lucidatrice di campane",
            gendered: GenderedName(masculine: "Lucidatore di campane", feminine: "Lucidatrice di campane"),
            aliases: ["lucidatore", "lucidatrice", "campanaro"]),
        vocabulary: Vocabulary(
            slots: ["anni", "materiale"], flags: ["lavoroInQuota"], roles: ["caposquadra"],
            employerTypes: ["parrocchia", "fonderia"], acronyms: ["UV"]),
        summary: [
            SummaryBand(band: .junior, sentences: [
                line("s-j1", neutral(
                    "Lucida campane da {anni} anni sotto la guida di un esperto.",
                    "Da {anni} anni impara il mestiere in bottega.",
                    "Apprende da {anni} anni la cura del metallo antico.")),
            ]),
            SummaryBand(band: .experienced, sentences: [
                line("s-e1", neutral(
                    "Lucida campane da {anni} anni.",
                    "Da {anni} anni si occupa di campane antiche.",
                    "Lavora sulle campane da {anni} anni.",
                    "Si prende cura di campane da {anni} anni.")),
                line("s-e2", neutral(
                    "Conosce bene il bronzo e le sue patine.",
                    "Sa leggere il metallo con lo sguardo.",
                    "Tratta ogni pezzo con metodo e calma.",
                    "Lavora con mano sicura e senza fretta.")),
            ]),
            SummaryBand(band: .senior, sentences: [
                line("s-s1", neutral(
                    "Da {anni} anni segue il restauro di campane storiche.",
                    "Lucida e restaura campane da {anni} anni.",
                    "Restaura da {anni} anni bronzi di pregio.")),
            ]),
        ],
        roles: [
            line("r1", neutral(
                "Lucidatura a mano di campane in bronzo", "Pulitura manuale delle campane in bronzo",
                "Lucidatura manuale del bronzo delle campane", "Pulizia a mano delle superfici di bronzo",
                "Lucidatura delle campane con panni e paste")),
            line("r2", neutral(
                "Rimozione di ossidi e incrostazioni", "Asportazione delle incrostazioni con spazzole morbide",
                "Eliminazione dell'ossido con prodotti delicati", "Rimozione accurata delle incrostazioni verdi",
                "Pulizia profonda dalle concrezioni")),
            line("r3", neutral(
                "Controllo dello stato del metallo prima del lavoro", "Esame delle crepe e dell'usura del metallo",
                "Verifica dell'integrità del metallo prima di intervenire", "Ispezione visiva di crepe e usura",
                "Valutazione dei danni prima della pulitura")),
            line("r4", neutral(
                "Protezione finale con cere adatte al bronzo", "Stesura di cere protettive sulle superfici",
                "Applicazione di una cera protettiva a fine lavoro", "Protezione delle superfici con cere naturali",
                "Trattamento conservativo a lavoro finito")),
            line("rc-squadra", neutral(
                "Coordinamento di pochi colleghi", "Guida di una piccola squadra di lucidatori",
                "Organizzazione dei compiti di un piccolo gruppo"),
                 requires: [Requirement(.role, "caposquadra", negated: false)]),
            line("rc-quota", neutral(
                "Lavori in quota sui campanili", "Interventi sui campanili con imbracatura",
                "Accesso alla cella campanaria in sicurezza"),
                 requires: [Requirement(.flag, "lavoroInQuota", negated: false)]),
            line("rc-bottega", neutral(
                "Pulitura al banco di pezzi smontati", "Attività al banco su parti staccate",
                "Lavoro in bottega su pezzi smontati"),
                 requires: [Requirement(.had, "fonderia", negated: true)]),
            line("rc-materiale", neutral(
                "Pratica abituale sul {materiale}", "Familiarità con il {materiale}",
                "Esperienza specifica sul {materiale}")),
            line("rg-attento", [
                .gendered(
                    masculine: "Lucidatore esperto di patine antiche",
                    feminine: "Lucidatrice esperta di patine antiche"),
                .gendered(
                    masculine: "Lucidatore scrupoloso con le patine",
                    feminine: "Lucidatrice scrupolosa con le patine"),
                .gendered(
                    masculine: "Lucidatore attento alle patine antiche",
                    feminine: "Lucidatrice attenta alle patine antiche"),
            ]),
            line("rg-misto", [
                .neutral("Cura delle patine originali"),
                .neutral("Rispetto delle patine originali"),
                .neutral("Tutela delle patine d'origine"),
                .gendered(
                    masculine: "Restauratore che conserva le patine d'origine",
                    feminine: "Restauratrice che conserva le patine d'origine"),
                .gendered(
                    masculine: "Restauratore rispettoso delle patine originali",
                    feminine: "Restauratrice rispettosa delle patine originali"),
                .gendered(
                    masculine: "Restauratore che tutela le patine",
                    feminine: "Restauratrice che tutela le patine"),
            ]),
        ],
        skills: [
            skill("k1", "Paste abrasive", core: true), skill("k2", "Leghe campanarie", core: true),
            skill("k3", "Setole di nylon"), skill("k4", "Finitura a specchio"), skill("k5", "Lucidanti liquidi"),
            skill("k6", "Bronzi storici"), skill("k7", "Satinatura"), skill("k8", "Ritocco delle opacità"),
            skill("k9", "Profili decorati"), skill("k10", "Panni di lana"), skill("k11", "Ossidazioni"),
            skill("k12", "Lampade UV"),
        ],
        norms: [norm("N-1", "Lucidatura di manufatti in bronzo", name: "Norma N-1")],
        provenance: provenance)

    // MARK: French

    /// The bell polisher in French: one line with gendered wordings only, one with neutral wordings beside them. Every
    /// line has three wordings for each reader.
    static let french = TradeCV(
        trade: "polisseur de cloches", market: .france, language: "fr",
        names: names("Polisseur/polisseuse de cloches", "polisseur", "polisseuse"),
        vocabulary: Vocabulary(slots: ["annees"], flags: [], roles: [], employerTypes: [], acronyms: []),
        summary: [
            SummaryBand(band: .junior, sentences: [
                line("s-j1", neutral(
                    "Polit des cloches depuis {annees} ans.", "Depuis {annees} ans, entretient des cloches anciennes.",
                    "Travaille sur des cloches depuis {annees} ans.")),
            ]),
        ],
        roles: [
            line("rg-attentif", [
                .gendered(
                    masculine: "Polisseur soigneux des patines anciennes",
                    feminine: "Polisseuse soigneuse des patines anciennes"),
                .gendered(
                    masculine: "Polisseur respectueux des patines", feminine: "Polisseuse respectueuse des patines"),
                .gendered(
                    masculine: "Polisseur attentif aux patines anciennes",
                    feminine: "Polisseuse attentive aux patines anciennes"),
            ]),
            line("rg-soin", [
                .neutral("Respect des patines du bronze"),
                .neutral("Préservation des patines d'origine"),
                .neutral("Soin des patines d'origine"),
                .gendered(
                    masculine: "Restaurateur qui préserve les patines",
                    feminine: "Restauratrice qui préserve les patines"),
                .gendered(
                    masculine: "Restaurateur soucieux des patines d'origine",
                    feminine: "Restauratrice soucieuse des patines d'origine"),
                .gendered(
                    masculine: "Restaurateur attaché aux patines d'origine",
                    feminine: "Restauratrice attachée aux patines d'origine"),
            ]),
        ],
        skills: [skill("k1", "Choix des brosses")],
        norms: [],
        provenance: provenance)

    // MARK: A small trade for conditions and slots

    /// Lines for the conditions and slots the bell polisher has no line for: a negated role, a negated flag, and a
    /// slot inside a gendered wording.
    static let small = TradeCV(
        trade: "prova", market: .italy, language: "it", names: names("Prova"),
        vocabulary: Vocabulary(
            slots: ["anni"], flags: ["lavoroInQuota"], roles: ["caposquadra"], employerTypes: [], acronyms: []),
        summary: [
            SummaryBand(band: .junior, sentences: [line("s1", neutral("Da {anni} anni in bottega.", "Impara da {anni} anni."))]),
            SummaryBand(band: .experienced, sentences: [
                line("s2", neutral("Da {anni} anni in cantiere.", "Lavora da {anni} anni.")),
            ]),
            SummaryBand(band: .senior, sentences: [
                line("s3", neutral("Da {anni} anni guida il lavoro.", "Segue da {anni} anni i cantieri.")),
            ]),
        ],
        roles: [
            line("n-role", neutral("Lavoro da operaio"), requires: [Requirement(.role, "caposquadra", negated: true)]),
            line("n-flag", neutral("Lavoro a terra"), requires: [Requirement(.flag, "lavoroInQuota", negated: true)]),
            line("g-slot", [.gendered(masculine: "Lucidatore da {anni} anni", feminine: "Lucidatrice da {anni} anni")]),
            line("b-senior", neutral("Formazione dei nuovi colleghi"), requires: [Requirement(.band, "senior", negated: false)]),
            line("b-not-junior", neutral("Organizzazione del proprio lavoro"), requires: [Requirement(.band, "junior", negated: true)]),
        ],
        skills: [], norms: [], provenance: provenance)

    /// A CV of the trade `prova` with the vocabulary of `small` and only the given lines and norms.
    static func cv(
        summary: [SummaryBand] = [], roles: [Line] = [], skills: [Line] = [], norms: [NormRef] = []
    ) -> TradeCV {
        TradeCV(
            trade: "prova", market: .italy, language: "it", names: names("Prova"), vocabulary: small.vocabulary,
            summary: summary, roles: roles, skills: skills, norms: norms, provenance: provenance)
    }

    // MARK: Answers

    /// The trade of `italian`, the trade the answers are of unless a test says otherwise.
    static let italianTrade = "lucidatore di campane"

    static func answers(
        trade: String = TradeFixtures.italianTrade, gender: Gender? = nil, band: Band? = nil, slots: [String: String] = [:], flags: Set<String> = [],
        roles: Set<String> = [], employerTypes: Set<String> = [], goals: [String] = [], qualities: [String] = []
    ) -> TradeAnswers {
        TradeAnswers(
            trade: trade, gender: gender, band: band, slots: slots, flags: flags, roles: roles, employerTypes: employerTypes,
            goals: goals, qualities: qualities)
    }
}
