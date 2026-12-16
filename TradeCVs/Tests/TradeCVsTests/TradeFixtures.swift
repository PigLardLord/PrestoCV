import TradeCVs

/// Two invented trades: a bell polisher in Italian and in French, two languages whose wordings have a gender.
enum TradeFixtures {
    static func line(_ id: String, _ forms: [Forms], requires: [Requirement] = []) -> Line {
        Line(id: id, forms: forms, requires: requires, origin: .written, source: "fixture")
    }

    static func neutral(_ texts: String...) -> [Forms] { texts.map { .neutral($0) } }

    static let provenance = Provenance(promptVersion: "fixture-1", date: "2026-12-07", inputsHash: "0")

    // MARK: Italian

    /// The bell polisher in Italian. Lines `r1`-`r4` and `k1`-`k4` are typical, with five wordings each; the `rc-`
    /// lines need an answer; the `rg-` lines have gendered wordings. Every line has three wordings or more, as the
    /// check asks; where a test pins the text printed for `persona-1`, that wording is the one its seed picks.
    static let italian = TradeCV(
        trade: "lucidatore di campane", market: .italy, language: "it",
        vocabulary: Vocabulary(
            slots: ["anni", "materiale"], flags: ["lavoroInQuota"], roles: ["caposquadra"],
            employerTypes: ["parrocchia", "fonderia"]),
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
                .neutral("Rispetto delle patine originali"),
                .gendered(
                    masculine: "Restauratore rispettoso delle patine originali",
                    feminine: "Restauratrice rispettosa delle patine originali"),
                .gendered(
                    masculine: "Restauratore che conserva le patine d'origine",
                    feminine: "Restauratrice che conserva le patine d'origine"),
            ]),
        ],
        skills: [
            line("k1", neutral(
                "Uso di spazzole e panni morbidi", "Impiego di paste abrasive leggere",
                "Scelta degli abrasivi più adatti", "Dosaggio corretto delle paste lucidanti",
                "Pulitura con abrasivi a grana fine")),
            line("k2", neutral(
                "Riconoscimento delle leghe di bronzo", "Lettura delle patine e dei segni del tempo",
                "Distinzione tra bronzo e ottone", "Conoscenza delle leghe campanarie",
                "Identificazione delle leghe campanarie")),
            line("k3", neutral(
                "Lavoro in sicurezza con attrezzi manuali", "Gestione ordinata degli attrezzi",
                "Manutenzione di spazzole e utensili", "Cura degli strumenti di bottega",
                "Ordine e pulizia del posto di lavoro")),
            line("k4", neutral(
                "Lucidatura a specchio dei bordi", "Finitura satinata delle superfici curve",
                "Ritocco delle zone opache", "Rifinitura dei profili decorati",
                "Brillantatura delle parti in rilievo")),
        ],
        norms: [NormRef(list: "elenco-prova", id: "N-1", title: "Lucidatura di manufatti in bronzo")],
        provenance: provenance)

    // MARK: French

    /// The bell polisher in French: one line with gendered wordings only, one with a neutral wording beside them. Every
    /// line has three wordings.
    static let french = TradeCV(
        trade: "polisseur de cloches", market: .france, language: "fr",
        vocabulary: Vocabulary(slots: ["annees"], flags: [], roles: [], employerTypes: []),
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
                .neutral("Soin des patines d'origine"),
                .gendered(
                    masculine: "Restaurateur soucieux des patines d'origine",
                    feminine: "Restauratrice soucieuse des patines d'origine"),
                .gendered(
                    masculine: "Restaurateur attaché aux patines d'origine",
                    feminine: "Restauratrice attachée aux patines d'origine"),
            ]),
        ],
        skills: [line("k1", neutral(
            "Choix des brosses et des chiffons", "Sélection des brosses adaptées",
            "Préparation des chiffons et des brosses"))],
        norms: [],
        provenance: provenance)

    // MARK: A small trade for conditions and slots

    /// Lines for the conditions and slots the bell polisher has no line for: a negated role, a negated flag, and a
    /// slot inside a gendered wording.
    static let small = TradeCV(
        trade: "prova", market: .italy, language: "it",
        vocabulary: Vocabulary(slots: ["anni"], flags: ["lavoroInQuota"], roles: ["caposquadra"], employerTypes: []),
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
        ],
        skills: [], norms: [], provenance: provenance)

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
