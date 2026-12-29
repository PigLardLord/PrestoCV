import TradeCVs
import TradeCoach

/// The trades the coach's tests run on: the two pilot trades of #507 as their forms declare them (names and vocabulary;
/// a few lines, since the coach reads no line but to know whether a wording has a gender), a trade with one name for
/// both genders, and the trades the search needs.
enum CoachFixtures {
    /// The languages the app supports, as the questions offer them.
    static let languages = ["it", "de", "en", "es", "fr", "pt"]

    static let provenance = Provenance(promptVersion: "fixture-1", date: "2026-12-19", inputsHash: "0")

    static func line(_ id: String, _ forms: [Forms], requires: [Requirement] = []) -> Line {
        Line(id: id, forms: forms, requires: requires, core: false, origin: .written, source: "fixture")
    }

    static func summary(_ sentences: [Line]) -> [SummaryBand] {
        Band.allCases.map { SummaryBand(band: $0, sentences: sentences) }
    }

    // MARK: The pilot trades

    /// The maintenance technician of the pilot: three flags, one role, two employer types, and the slots the generic
    /// questions answer.
    static let maintenance = TradeCV(
        trade: "maintenance-technician", market: .italy, language: "it",
        names: TradeNames(
            shown: "Manutentore/manutentrice elettromeccanico/a",
            gendered: GenderedName(masculine: "Manutentore elettromeccanico", feminine: "Manutentrice elettromeccanica"),
            aliases: ["manutentore industriale", "manutentrice industriale", "tecnico di manutenzione",
                      "tecnica di manutenzione"]),
        vocabulary: Vocabulary(
            slots: ["years", "employer", "name"], flags: ["driving-licence", "plc", "work-at-height"], roles: ["on-call"],
            employerTypes: ["hospital", "factory"], acronyms: ["PLC", "DPI", "BT", "UTA"]),
        summary: summary([
            line("s1", [.gendered(
                masculine: "Manutentore elettromeccanico con {years|anno|anni} di esperienza.",
                feminine: "Manutentrice elettromeccanica con {years|anno|anni} di esperienza.")]),
        ]),
        roles: [line("r11", [.neutral("Reperibilità per gli interventi urgenti.")], requires: [Requirement(.role, "on-call", negated: false)])],
        skills: [], norms: [], provenance: provenance)

    /// The cook of the pilot: two flags, one role, three employer types. Its aliases are the pilot's, plus "chef", the
    /// other name of the trade that #846 searches by.
    static let cook = TradeCV(
        trade: "cook", market: .italy, language: "it",
        names: TradeNames(
            shown: "Cuoco/a", gendered: GenderedName(masculine: "Cuoco", feminine: "Cuoca"),
            aliases: ["aiuto cuoco", "aiuto cuoca", "commis di cucina", "chef"]),
        vocabulary: Vocabulary(
            slots: ["years", "employer", "name"], flags: ["driving-licence", "haccp"], roles: ["team-lead"],
            employerTypes: ["canteen", "restaurant", "hotel"], acronyms: ["HACCP", "FIFO"]),
        summary: summary([
            line("s1", [.gendered(
                masculine: "Cuoco con {years|anno|anni} di esperienza in cucina.",
                feminine: "Cuoca con {years|anno|anni} di esperienza in cucina.")]),
        ]),
        roles: [line("r3", [.neutral("Servizio alla carta: piatti espressi su comanda.")], requires: [Requirement(.had, "restaurant", negated: false)])],
        skills: [], norms: [], provenance: provenance)

    // MARK: Other trades

    /// A trade whose name fits both genders and whose lines are all neutral: the gender changes nothing in its CV.
    static let electrician = TradeCV(
        trade: "electrician", market: .italy, language: "it",
        names: TradeNames(shown: "Elettricista", aliases: ["installatore elettrico", "installatrice elettrica"]),
        vocabulary: Vocabulary(slots: ["years", "employer"], flags: ["driving-licence"], roles: [], employerTypes: [], acronyms: []),
        summary: summary([line("s1", [.neutral("Impianti elettrici civili da {years|anno|anni}.")])]),
        roles: [], skills: [], norms: [], provenance: provenance)

    /// A trade with one name for both genders, but a line with a masculine and a feminine wording.
    static let gilder = TradeCV(
        trade: "gilder", market: .italy, language: "it",
        names: TradeNames(shown: "Doratore/doratrice", aliases: []),
        vocabulary: Vocabulary(slots: ["years"], flags: [], roles: [], employerTypes: [], acronyms: []),
        summary: summary([line("s1", [.neutral("Doratura a foglia da {years|anno|anni}.")])]),
        roles: [line("r1", [.gendered(masculine: "Doratore attento alle superfici", feminine: "Doratrice attenta alle superfici")])],
        skills: [], norms: [], provenance: provenance)

    /// A trade whose vocabulary has tokens the coach has no metadata for: a flag and a slot it cannot ask.
    static let unknownTokens = TradeCV(
        trade: "bell-polisher", market: .italy, language: "it",
        names: TradeNames(shown: "Lucidatore/lucidatrice di campane", aliases: []),
        vocabulary: Vocabulary(
            slots: ["years", "metal"], flags: ["driving-licence", "bell-tower-access"], roles: [], employerTypes: [],
            acronyms: []),
        summary: summary([line("s1", [.neutral("Lucida campane da {years|anno|anni}.")])]),
        roles: [], skills: [], norms: [], provenance: provenance)

    // MARK: Search

    static func entry(_ trade: String, _ shown: String, _ gendered: GenderedName? = nil, aliases: [String] = []) -> TradeEntry {
        TradeEntry(trade: trade, names: TradeNames(shown: shown, gendered: gendered, aliases: aliases))
    }

    static let hairdresser = entry(
        "hairdresser", "Parrucchiere/a", GenderedName(masculine: "Parrucchiere", feminine: "Parrucchiera"),
        aliases: ["acconciatore", "acconciatrice"])

    /// The Italian list of the search tests, in no order.
    static let italianList: [TradeEntry] = [
        hairdresser, TradeEntry(maintenance), TradeEntry(cook), TradeEntry(electrician),
        entry("warehouse-worker", "Magazziniere/a", GenderedName(masculine: "Magazziniere", feminine: "Magazziniera")),
    ]

    /// A French list, whose names have accents.
    static let frenchList: [TradeEntry] = [
        entry("pastry-cook", "Pâtissier/pâtissière", GenderedName(masculine: "Pâtissier", feminine: "Pâtissière")),
        entry("electrician", "Électricien/électricienne", GenderedName(masculine: "Électricien", feminine: "Électricienne")),
        entry("cook", "Cuisinier/cuisinière", GenderedName(masculine: "Cuisinier", feminine: "Cuisinière"), aliases: ["commis de cuisine"]),
    ]
}
