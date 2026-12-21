import Foundation
import Testing
import TradeCVs

/// The text the filler printed for a line, or nil when it left the line out.
func printed(_ id: String, in filled: FilledCV) -> String? {
    (filled.summary + filled.roles + filled.skills).first { $0.id == id }?.text
}

/// Answers, a line of the Italian bell polisher and what the filler prints for it.
struct FillRow: Sendable, CustomTestStringConvertible {
    let name: String
    let answers: TradeAnswers
    let line: String
    let printed: String?

    var testDescription: String { name }

    static let rows: [FillRow] = [
        FillRow(
            name: "a slot takes the answer's value", answers: TradeFixtures.answers(slots: ["materiale": "bronzo"]),
            line: "rc-materiale", printed: "Esperienza specifica sul bronzo"),
        FillRow(
            name: "a role the person held prints its line", answers: TradeFixtures.answers(roles: ["caposquadra"]),
            line: "rc-squadra", printed: "Guida di una piccola squadra di lucidatori"),
        FillRow(
            name: "a role the person did not hold leaves its line out", answers: TradeFixtures.answers(),
            line: "rc-squadra", printed: nil),
        FillRow(
            name: "a flag of the same name does not stand for the role", answers: TradeFixtures.answers(flags: ["caposquadra"]),
            line: "rc-squadra", printed: nil),
        FillRow(
            name: "a flag the person set prints its line", answers: TradeFixtures.answers(flags: ["lavoroInQuota"]),
            line: "rc-quota", printed: "Interventi sui campanili con imbracatura"),
        FillRow(
            name: "a negated condition prints its line when the person never had that employer",
            answers: TradeFixtures.answers(employerTypes: ["parrocchia"]),
            line: "rc-bottega", printed: "Lavoro in bottega su pezzi smontati"),
        FillRow(
            name: "a negated condition leaves its line out when the person had that employer",
            answers: TradeFixtures.answers(employerTypes: ["fonderia"]), line: "rc-bottega", printed: nil),
    ]
}

/// Answers, a line of the small trade and what the filler prints for it.
struct SmallRow: Sendable, CustomTestStringConvertible {
    let name: String
    let answers: TradeAnswers
    let line: String
    let printed: String?

    var testDescription: String { name }

    static let rows: [SmallRow] = [
        SmallRow(
            name: "a negated role prints its line when the person never held it", answers: TradeFixtures.answers(trade: "prova"),
            line: "n-role", printed: "Lavoro da operaio"),
        SmallRow(
            name: "a negated role leaves its line out when the person held it",
            answers: TradeFixtures.answers(trade: "prova", roles: ["caposquadra"]), line: "n-role", printed: nil),
        SmallRow(
            name: "a negated flag prints its line when the person did not set it", answers: TradeFixtures.answers(trade: "prova"),
            line: "n-flag", printed: "Lavoro a terra"),
        SmallRow(
            name: "a negated flag leaves its line out when the person set it",
            answers: TradeFixtures.answers(trade: "prova", flags: ["lavoroInQuota"]), line: "n-flag", printed: nil),
        SmallRow(
            name: "a slot inside a feminine wording takes the answer",
            answers: TradeFixtures.answers(trade: "prova", gender: .feminine, slots: ["anni": "4"]), line: "g-slot",
            printed: "Lucidatrice da 4 anni"),
        SmallRow(
            name: "a slot inside a masculine wording takes the answer",
            answers: TradeFixtures.answers(trade: "prova", gender: .masculine, slots: ["anni": "4"]), line: "g-slot",
            printed: "Lucidatore da 4 anni"),
        SmallRow(
            name: "a slot inside a gendered wording with no answer leaves the line out",
            answers: TradeFixtures.answers(trade: "prova", gender: .feminine), line: "g-slot", printed: nil),
        SmallRow(
            name: "an empty answer is no answer", answers: TradeFixtures.answers(trade: "prova", gender: .feminine, slots: ["anni": ""]),
            line: "g-slot", printed: nil),
        SmallRow(
            name: "an answer of spaces and line breaks is no answer",
            answers: TradeFixtures.answers(trade: "prova", gender: .masculine, slots: ["anni": " \n  "]), line: "g-slot", printed: nil),
        SmallRow(
            name: "a blank answer leaves out a summary sentence whose every wording needs it",
            answers: TradeFixtures.answers(trade: "prova", band: .junior, slots: ["anni": "  "]), line: "s1", printed: nil),
        SmallRow(
            name: "a band condition prints its line for that band",
            answers: TradeFixtures.answers(trade: "prova", band: .senior), line: "b-senior", printed: "Formazione dei nuovi colleghi"),
        SmallRow(
            name: "a band condition leaves its line out for another band",
            answers: TradeFixtures.answers(trade: "prova", band: .experienced), line: "b-senior", printed: nil),
        SmallRow(
            name: "a band condition leaves its line out when the band is unknown",
            answers: TradeFixtures.answers(trade: "prova"), line: "b-senior", printed: nil),
        SmallRow(
            name: "a negated band condition prints its line for another band",
            answers: TradeFixtures.answers(trade: "prova", band: .experienced), line: "b-not-junior",
            printed: "Organizzazione del proprio lavoro"),
        SmallRow(
            name: "a negated band condition leaves its line out for that band",
            answers: TradeFixtures.answers(trade: "prova", band: .junior), line: "b-not-junior", printed: nil),
        SmallRow(
            name: "a negated band condition leaves its line out when the band is unknown",
            answers: TradeFixtures.answers(trade: "prova"), line: "b-not-junior", printed: nil),
    ]
}

/// The workplaces of a mechanic, and which of two lines they get (#864): `tyres-only`, which needs a tyre shop as their
/// one workplace, and `general`, the general mechanics, which a person whose one workplace is a tyre shop never did.
struct OnlyRow: Sendable, CustomTestStringConvertible {
    let name: String
    let employerTypes: Set<String>
    let printed: [String]

    var testDescription: String { name }

    static let cv = TradeFixtures.cv(roles: [
        TradeFixtures.line(
            "tyres-only", TradeFixtures.neutral("Cambio ed equilibratura degli pneumatici"),
            requires: [Requirement(.only, "tyre-shop", negated: false)]),
        TradeFixtures.line(
            "general", TradeFixtures.neutral("Sostituzione di frizione e cinghia di distribuzione"),
            requires: [Requirement(.only, "tyre-shop", negated: true)]),
    ])

    static let rows: [OnlyRow] = [
        OnlyRow(name: "only a tyre shop: the tyre shop's line, no general mechanics", employerTypes: ["tyre-shop"],
                printed: ["tyres-only"]),
        OnlyRow(name: "a dealer and a tyre shop: the general mechanics, and not the line of a tyre shop alone",
                employerTypes: ["dealer", "tyre-shop"], printed: ["general"]),
        OnlyRow(name: "no workplace: the general mechanics, as the generic draft keeps them", employerTypes: [],
                printed: ["general"]),
        OnlyRow(name: "only a dealer: the general mechanics", employerTypes: ["dealer"], printed: ["general"]),
        OnlyRow(name: "a tyre shop and a workplace outside the form, which still counts: the general mechanics",
                employerTypes: ["tyre-shop", "racing-team"], printed: ["general"]),
    ]
}

/// A CV, the gender a person chose, a line and the wording printed for it.
struct GenderRow: Sendable, CustomTestStringConvertible {
    let name: String
    let cv: TradeCV
    let gender: Gender?
    let line: String
    let printed: String?

    var testDescription: String { name }

    static let rows: [GenderRow] = [
        GenderRow(
            name: "Italian, feminine", cv: TradeFixtures.italian, gender: .feminine, line: "rg-attento",
            printed: "Lucidatrice attenta alle patine antiche"),
        GenderRow(
            name: "Italian, masculine", cv: TradeFixtures.italian, gender: .masculine, line: "rg-attento",
            printed: "Lucidatore attento alle patine antiche"),
        GenderRow(
            name: "Italian, no gender: a line with gendered wordings only is left out", cv: TradeFixtures.italian,
            gender: nil, line: "rg-attento", printed: nil),
        GenderRow(
            name: "Italian, no gender: the neutral wording", cv: TradeFixtures.italian, gender: nil, line: "rg-misto",
            printed: "Rispetto delle patine originali"),
        GenderRow(
            name: "French, feminine", cv: TradeFixtures.french, gender: .feminine, line: "rg-attentif",
            printed: "Polisseuse attentive aux patines anciennes"),
        GenderRow(
            name: "French, masculine", cv: TradeFixtures.french, gender: .masculine, line: "rg-attentif",
            printed: "Polisseur attentif aux patines anciennes"),
        GenderRow(
            name: "French, no gender: a line with gendered wordings only is left out", cv: TradeFixtures.french,
            gender: nil, line: "rg-attentif", printed: nil),
        GenderRow(
            name: "French, no gender: the neutral wording", cv: TradeFixtures.french, gender: nil, line: "rg-soin",
            printed: "Soin des patines d'origine"),
    ]
}

/// A trade, the gender a person gave and the name of the trade their CV is headed by.
struct TitleRow: Sendable, CustomTestStringConvertible {
    let name: String
    let cv: TradeCV
    let gender: Gender?
    let title: String

    var testDescription: String { name }

    static let rows: [TitleRow] = [
        TitleRow(name: "masculine", cv: TradeFixtures.italian, gender: .masculine, title: "Lucidatore di campane"),
        TitleRow(name: "feminine", cv: TradeFixtures.italian, gender: .feminine, title: "Lucidatrice di campane"),
        TitleRow(
            name: "no gender: the shown name", cv: TradeFixtures.italian, gender: nil,
            title: "Lucidatore/lucidatrice di campane"),
        TitleRow(
            name: "a trade whose name has no gender: the shown name", cv: TradeFixtures.small, gender: .feminine,
            title: "Prova"),
    ]
}

@Suite("Filling a trade's CV for one person")
struct FillingTests {
    @Test("A line is printed only when the answers meet its conditions and fill its slots", arguments: FillRow.rows)
    func conditionsAndSlots(row: FillRow) {
        let filled = fill(TradeFixtures.italian, answers: row.answers, seed: "persona-1", gaps: .kept)

        #expect(printed(row.line, in: filled) == row.printed, "a line needs every condition met and every slot answered")
    }

    @Test("Negated conditions, slots in gendered wordings and blank answers, with gaps dropped",
          arguments: SmallRow.rows)
    func smallTrade(row: SmallRow) {
        let filled = fill(TradeFixtures.small, answers: row.answers, seed: "persona-1", gaps: .dropped)

        #expect(printed(row.line, in: filled) == row.printed, "a blank answer fills no slot")
    }

    @Test("A section prints at most its limit: the core first, then the lines of the person's answers, then the seed's")
    func limitKeepsAnsweredAndCoreLines() {
        let plain = (1...10).map { TradeFixtures.line("p\($0)", TradeFixtures.neutral("Compito numero \($0)")) }
        let roles = Array(plain[0..<3]) + [TradeFixtures.line("core", TradeFixtures.neutral("Compito centrale"), core: true)]
            + Array(plain[3..<10])
            + [TradeFixtures.line("flag", TradeFixtures.neutral("Lavoro in quota"), requires: [Requirement(.flag, "lavoroInQuota", negated: false)]),
               TradeFixtures.line("slot", TradeFixtures.neutral("Mestiere da {anni} anni"))]
        let cv = TradeFixtures.cv(roles: roles)
        let answers = TradeFixtures.answers(trade: "prova", slots: ["anni": "5"], flags: ["lavoroInQuota"])
        let order = roles.map(\.id)

        let kept = (1...12).map { fill(cv, answers: answers, seed: "persona-\($0)", gaps: .kept).roles.map(\.id) }

        #expect(kept.allSatisfy { $0.count == 8 }, "eight duties of a job, never more: \(kept.map(\.count))")
        #expect(kept.allSatisfy { Set(["flag", "slot", "core"]).isSubset(of: $0) }, "answered and core lines always kept: \(kept)")
        #expect(kept.allSatisfy { $0 == order.filter($0.contains) }, "the kept lines keep the form's order: \(kept)")
        #expect(Set(kept).count > 1, "the seed picks which other lines a person keeps: \(kept)")
        let again = fill(cv, answers: answers, seed: "persona-1", gaps: .kept).roles.map(\.id)
        #expect(kept[0] == again, "the same seed keeps the same lines")
    }

    @Test("No core line is left out: when the answers call for more lines than fit, the core comes first")
    func coreIsKeptBeforeAnswers() {
        let answered = (1...9).map {
            TradeFixtures.line(
                "a\($0)", TradeFixtures.neutral("Compito numero \($0)"),
                requires: [Requirement(.flag, "f\($0)", negated: false)])
        }
        let roles = [TradeFixtures.line("first", TradeFixtures.neutral("Compito di base"), core: true)] + answered
            + [TradeFixtures.line("last", TradeFixtures.neutral("Compito di sicurezza"), core: true)]
        let cv = TradeFixtures.cv(roles: roles)
        let answers = TradeFixtures.answers(trade: "prova", flags: Set((1...9).map { "f\($0)" }))

        let kept = (1...12).map { fill(cv, answers: answers, seed: "persona-\($0)", gaps: .kept).roles.map(\.id) }

        #expect(kept.allSatisfy { $0.count == 8 }, "eight duties of a job, never more: \(kept.map(\.count))")
        #expect(kept.allSatisfy { $0.first == "first" && $0.last == "last" }, "both core lines, in form order: \(kept)")
        #expect(kept.allSatisfy { $0.dropFirst().dropLast() == ["a1", "a2", "a3", "a4", "a5", "a6"] },
                "the answered lines that fit are the first of the form: \(kept)")
    }

    @Test("A negated condition is no answer, and a negated band no duty of a level: the seed picks if they are kept")
    func negatedConditionsAreNotAnswers() {
        let plain = (1...9).map { TradeFixtures.line("p\($0)", TradeFixtures.neutral("Compito numero \($0)")) }
        let roles = plain + [
            TradeFixtures.line("negated", TradeFixtures.neutral("Lavoro da operaio"), requires: [Requirement(.role, "caposquadra", negated: true)]),
            Self.line("not-junior", "Lavoro autonomo", needs: Requirement(.band, "junior", negated: true)),
        ]
        let cv = TradeFixtures.cv(roles: roles)
        let answers = TradeFixtures.answers(trade: "prova", band: .experienced)

        let kept = (1...12).map { fill(cv, answers: answers, seed: "persona-\($0)", gaps: .kept).roles.map(\.id) }

        #expect(kept.contains { !$0.contains("negated") }, "a negated condition is no answer the person gave: \(kept)")
        #expect(kept.contains { !$0.contains("not-junior") }, "a negated band names no level of its own: \(kept)")
    }

    @Test("only:type is met when that type is the person's one workplace, !only:type by everyone else",
          arguments: OnlyRow.rows)
    func onlyWorkplace(row: OnlyRow) {
        let answers = TradeFixtures.answers(trade: "prova", employerTypes: row.employerTypes)

        let filled = fill(OnlyRow.cv, answers: answers, seed: "persona-1", gaps: .kept)

        #expect(filled.roles.map(\.id) == row.printed, "the workplaces \(row.employerTypes.sorted())")
    }

    @Test("A line on the person's one workplace is an answer they gave, kept before the seed's; its negation is none")
    func onlyWorkplaceIsAnAnswer() {
        let plain = (1...9).map { TradeFixtures.line("p\($0)", TradeFixtures.neutral("Compito numero \($0)")) }
        let roles = plain + [
            Self.line("only", "Equilibratura delle ruote", needs: Requirement(.only, "tyre-shop", negated: false)),
            Self.line("not-only", "Diagnosi dei guasti", needs: Requirement(.only, "dealer", negated: true)),
        ]
        let cv = TradeFixtures.cv(roles: roles)
        let answers = TradeFixtures.answers(trade: "prova", employerTypes: ["tyre-shop"])

        let kept = (1...12).map { fill(cv, answers: answers, seed: "persona-\($0)", gaps: .kept).roles.map(\.id) }

        #expect(kept.allSatisfy { $0.count == 8 && $0.contains("only") }, "the one workplace is an answer: \(kept)")
        #expect(kept.contains { !$0.contains("not-only") }, "not having only another workplace is no answer: \(kept)")
    }

    /// A filled line of words only, with no slot.
    private static func plain(_ id: String, _ wording: Int, _ text: String) -> FilledLine {
        FilledLine(id: id, wording: wording, pieces: [.text(text)])
    }

    /// A role that needs `requirement`, with one wording.
    private static func line(_ id: String, _ text: String, needs requirement: Requirement) -> Line {
        TradeFixtures.line(id, TradeFixtures.neutral(text), requires: [requirement])
    }

    @Test("A line of the person's band is kept after the core and the answered lines, before the lines the seed picks")
    func levelLinesComeBeforeTheSeedsPick() {
        let plain = (1...9).map { TradeFixtures.line("p\($0)", TradeFixtures.neutral("Compito numero \($0)")) }
        let level = Self.line(
            "level", "Analisi dei guasti ricorrenti", needs: Requirement(.band, "experienced", negated: false))
        let cv = TradeFixtures.cv(roles: Array(plain[0..<4]) + [level] + Array(plain[4...]))
        let answers = TradeFixtures.answers(trade: "prova", band: .experienced)

        let kept = (1...12).map { fill(cv, answers: answers, seed: "persona-\($0)", gaps: .kept).roles.map(\.id) }

        #expect(kept.allSatisfy { $0.count == 8 && $0.contains("level") }, "a duty of the level is kept: \(kept)")
        #expect(Set(kept).count > 1, "the seed still picks among the other lines: \(kept)")
    }

    @Test("The lines of the level come after the core and the answered lines, in the form's order")
    func levelLinesAfterCoreAndAnswers() {
        let answered = (1...7).map {
            Self.line("a\($0)", "Compito numero \($0)", needs: Requirement(.flag, "f\($0)", negated: false))
        }
        let level = (1...3).map {
            Self.line("l\($0)", "Dovere del livello \($0)", needs: Requirement(.band, "senior", negated: false))
        }
        let plain = (1...4).map { TradeFixtures.line("p\($0)", TradeFixtures.neutral("Lavoro comune \($0)")) }
        let core = TradeFixtures.line("core", TradeFixtures.neutral("Compito centrale"), core: true)
        let cv = TradeFixtures.cv(roles: plain + level + answered + [core])
        let kept = { (flags: Set<String>) in
            (1...12).map {
                let answers = TradeFixtures.answers(trade: "prova", band: .senior, flags: flags)
                return fill(cv, answers: answers, seed: "persona-\($0)", gaps: .kept).roles.map(\.id)
            }
        }

        let senior = kept(Set((1...5).map { "f\($0)" }))
        let crowded = kept(Set((1...7).map { "f\($0)" }))

        #expect(senior.allSatisfy { $0 == ["l1", "l2", "a1", "a2", "a3", "a4", "a5", "core"] },
                "core, answers, then the first lines of the level, printed in the form's order: \(senior)")
        #expect(crowded.allSatisfy { $0 == ["l1", "a1", "a2", "a3", "a4", "a5", "a6", "core"] },
                "one place is kept for a duty of the level, the answers take the rest: \(crowded)")
    }

    @Test("The summary prints at most three sentences and the skills at most eight, the core skills always among them")
    func summaryAndSkillLimits() {
        let sentences = (1...5).map { TradeFixtures.line("s\($0)", TradeFixtures.neutral("Frase numero \($0).")) }
        let cv = TradeFixtures.cv(summary: [SummaryBand(band: .senior, sentences: sentences)])
        let answers = TradeFixtures.answers(band: .senior)

        let summary = fill(
            cv, answers: TradeFixtures.answers(trade: "prova", band: .senior), seed: "persona-1", gaps: .kept).summary
        let skills = (1...12).map {
            fill(TradeFixtures.italian, answers: answers, seed: "persona-\($0)", gaps: .kept).skills.map(\.id)
        }

        #expect(summary.count == 3, "three summary sentences: \(summary.map(\.id))")
        #expect(skills.allSatisfy { $0.count == 8 && $0.starts(with: ["k1", "k2"]) }, "eight skills, the core first in the form: \(skills)")
    }

    @Test("A norm is printed only to the person who meets its conditions")
    func normsFollowTheirConditions() {
        let licence = TradeFixtures.norm("N-2", "Lavori in quota", name: "Norma N-2", requires: [Requirement(.flag, "lavoroInQuota", negated: false)])
        let everyone = TradeFixtures.norm("N-1", "Sicurezza in bottega", name: "Norma N-1")
        let cv = TradeFixtures.cv(norms: [everyone, licence])

        let without = fill(cv, answers: TradeFixtures.answers(trade: "prova"), seed: "persona-1", gaps: .kept)
        let with = fill(
            cv, answers: TradeFixtures.answers(trade: "prova", flags: ["lavoroInQuota"]),
            seed: "persona-1", gaps: .kept)

        #expect(without.norms.map(\.id) == ["N-1"])
        #expect(with.norms.map(\.id) == ["N-1", "N-2"])
    }

    @Test("A wording whose slot has no answer is not used, and the other wording of the line is")
    func blankSlotSkipsOnlyItsWording() {
        let cv = TradeCV(
            trade: "prova", market: .italy, language: "it", names: TradeFixtures.names("Prova"),
            vocabulary: Vocabulary(slots: ["materiale"], flags: [], roles: [], employerTypes: [], acronyms: []), summary: [],
            roles: [TradeFixtures.line("r1", TradeFixtures.neutral("Lavoro sul {materiale}", "Lavoro in bottega"))],
            skills: [], norms: [], provenance: TradeFixtures.provenance)

        let texts = (1...12).map { index in
            fill(
                cv, answers: TradeFixtures.answers(trade: "prova", slots: ["materiale": " "]),
                seed: "persona-\(index)", gaps: .kept).roles.first?.text
        }

        #expect(texts.allSatisfy { $0 == "Lavoro in bottega" }, "a blank slot leaves its wording out for every seed: \(texts)")
    }

    @Test("A CV whose summary has a band twice prints no summary: it never takes one of them")
    func duplicateBandPrintsNoSummary() {
        let band = SummaryBand(band: .junior, sentences: [TradeFixtures.line("s1", TradeFixtures.neutral("Da {anni} anni.", "Per {anni} anni."))])
        let cv = TradeCV(
            trade: "prova", market: .italy, language: "it", names: TradeFixtures.names("Prova"),
            vocabulary: Vocabulary(slots: ["anni"], flags: [], roles: [], employerTypes: [], acronyms: []), summary: [band, band],
            roles: [], skills: [], norms: [], provenance: TradeFixtures.provenance)

        let filled = fill(
            cv, answers: TradeFixtures.answers(trade: "prova", band: .junior, slots: ["anni": "3"]),
            seed: "persona-1", gaps: .kept)

        #expect(filled.summary.isEmpty, "two entries for one band: neither is the person's")
    }

    @Test("The seed and the line id are told apart, however the line id is written")
    func seedAndLineIdAreNotJoinedAmbiguously() {
        func picked(seed: String, id: String) -> String? {
            let cv = TradeCV(
                trade: "prova", market: .italy, language: "it", names: TradeFixtures.names("Prova"),
                vocabulary: Vocabulary(slots: [], flags: [], roles: [], employerTypes: [], acronyms: []), summary: [],
                roles: [TradeFixtures.line(id, (1...8).map { Forms.neutral("Forma \($0)") })], skills: [], norms: [],
                provenance: TradeFixtures.provenance)
            return fill(cv, answers: TradeFixtures.answers(trade: "prova"), seed: seed, gaps: .kept).roles.first?.text
        }

        let differing = (1...8).filter { index in
            picked(seed: "a\(index)\u{1F}b", id: "c") != picked(seed: "a\(index)", id: "b\u{1F}c")
        }

        #expect(!differing.isEmpty, "a seed that holds the separator must not read as another seed and line id")
    }

    @Test("The wording follows the gender the person chose; with none, only a neutral wording is printed",
          arguments: GenderRow.rows)
    func gender(row: GenderRow) {
        let filled = fill(
            row.cv, answers: TradeFixtures.answers(trade: row.cv.trade, gender: row.gender),
            seed: "persona-1", gaps: .kept)

        #expect(printed(row.line, in: filled) == row.printed, "a gendered wording is printed only for that gender")
    }

    @Test("The CV's title and the job's role name the trade in the person's gender, and by its shown name with none",
          arguments: TitleRow.rows)
    func titleAndRole(row: TitleRow) {
        let filled = fill(
            row.cv, answers: TradeFixtures.answers(trade: row.cv.trade, gender: row.gender),
            seed: "persona-1", gaps: .kept)

        #expect(filled.title == row.title, "a search for the trade's name finds every CV, with or without a gender")
        #expect(filled.role == row.title, "the job's role is the trade's name until the person gives their own")
    }

    @Test("Goals and qualities are the person's own: empty without an answer, as given with one")
    func goalsAndQualities() {
        let unanswered = fill(TradeFixtures.italian, answers: TradeFixtures.answers(), seed: "persona-1", gaps: .kept)
        let answered = fill(
            TradeFixtures.italian,
            answers: TradeFixtures.answers(goals: ["Restaurare campane storiche"], qualities: ["Pazienza"]),
            seed: "persona-1", gaps: .kept)

        #expect(unanswered.goals.isEmpty && unanswered.qualities.isEmpty, "the form never writes a goal or a quality")
        #expect(answered.goals == ["Restaurare campane storiche"], "the person's goals are printed as given")
        #expect(answered.qualities == ["Pazienza"], "the person's qualities are printed as given")
    }

    @Test("The summary is the sentences of the person's band; with no band it stays empty")
    func summaryOfTheBand() {
        let experienced = fill(
            TradeFixtures.italian, answers: TradeFixtures.answers(band: .experienced, slots: ["anni": "6"]),
            seed: "persona-1", gaps: .kept)
        let noBand = fill(
            TradeFixtures.italian, answers: TradeFixtures.answers(slots: ["anni": "6"]), seed: "persona-1", gaps: .kept)

        #expect(experienced.summary.map(\.id) == ["s-e1", "s-e2"], "the summary of the experienced band")
        #expect(noBand.summary.isEmpty, "no band, no summary")
    }

    @Test("The same seed gives the same CV, and the wording is picked by a stable hash, not by the process's hasher")
    func determinism() {
        let answers = TradeFixtures.answers(band: .experienced, slots: ["anni": "6"], employerTypes: ["fonderia"])

        let filled = fill(TradeFixtures.italian, answers: answers, seed: "persona-1", gaps: .kept)

        #expect(filled == fill(
            TradeFixtures.italian, answers: answers, seed: "persona-1", gaps: .kept), "same seed, same CV")
        #expect(filled == FilledCV(
            trade: "lucidatore di campane", market: .italy, title: "Lucidatore/lucidatrice di campane",
            role: "Lucidatore/lucidatrice di campane",
            summary: [
                FilledLine(id: "s-e1", wording: 2, pieces: [
                    .text("Lavora sulle campane da "), .answer(.plain("anni"), value: "6"), .text(" anni."),
                ]),
                Self.plain("s-e2", 2, "Tratta ogni pezzo con metodo e calma."),
            ],
            roles: [
                Self.plain("r1", 2, "Lucidatura manuale del bronzo delle campane"),
                Self.plain("r2", 2, "Eliminazione dell'ossido con prodotti delicati"),
                Self.plain("r3", 1, "Esame delle crepe e dell'usura del metallo"),
                Self.plain("r4", 2, "Applicazione di una cera protettiva a fine lavoro"),
                FilledLine(id: "rc-materiale", wording: 2, pieces: [
                    .text("Esperienza specifica sul "), .gap(.plain("materiale")),
                ]),
                Self.plain("rg-misto", 1, "Rispetto delle patine originali"),
            ],
            skills: [
                Self.plain("k1", 0, "Paste abrasive"), Self.plain("k2", 0, "Leghe campanarie"),
                Self.plain("k3", 0, "Setole di nylon"), Self.plain("k7", 0, "Satinatura"),
                Self.plain("k8", 0, "Ritocco delle opacità"), Self.plain("k10", 0, "Panni di lana"),
                Self.plain("k11", 0, "Ossidazioni"), Self.plain("k12", 0, "Lampade UV"),
            ],
            norms: [TradeFixtures.norm("N-1", "Lucidatura di manufatti in bronzo", name: "Norma N-1")],
            goals: [], qualities: [], anotherTrade: nil), "the CV pinned for this seed: any other hash picks other wordings and other skills")
    }

    @Test("Six people with the same answers: every two of them share under half of the sentences their CVs print")
    func variety() throws {
        let answers = TradeFixtures.answers(
            gender: .feminine, band: .experienced, slots: ["anni": "6"], employerTypes: ["fonderia"])
        let people = ["persona-1", "persona-2", "persona-3", "persona-4", "persona-5", "persona-6"]

        let cvs = people.map { fill(TradeFixtures.italian, answers: answers, seed: $0, gaps: .dropped) }

        // Skills are short names the whole trade shares, as two cooks both name HACCP: the sentences are what two CVs
        // must not repeat.
        let lines = cvs.map { Set(($0.summary + $0.roles).map { $0.id + "=" + $0.text }) }
        try #require(lines.allSatisfy { $0.count == 8 }, "each CV prints the same 8 sentences, in its own wordings")
        var shares: [String] = []
        for first in people.indices {
            for second in people.indices where second > first {
                let shared = lines[first].intersection(lines[second]).count
                if shared * 2 >= 8 { shares.append("\(people[first]) and \(people[second]) share \(shared) of 8") }
            }
        }
        #expect(shares.isEmpty, "two people read the same CV: \(shares)")
    }

    @Test("Two people whose ids differ in one character get different wordings, whatever the number of wordings",
          arguments: [2, 4, 8])
    func everyBitOfTheSeedCounts(wordings: Int) {
        let lines = (1...8).map { index in
            TradeFixtures.line("l\(index)", (1...wordings).map { Forms.neutral("Forma \($0) della riga \(index)") })
        }
        let cv = TradeCV(
            trade: "prova", market: .italy, language: "it", names: TradeFixtures.names("Prova"),
            vocabulary: Vocabulary(slots: [], flags: [], roles: [], employerTypes: [], acronyms: []), summary: [], roles: lines,
            skills: [], norms: [], provenance: TradeFixtures.provenance)

        let first = fill(cv, answers: TradeFixtures.answers(trade: "prova"), seed: "persona-1", gaps: .kept)
        let second = fill(cv, answers: TradeFixtures.answers(trade: "prova"), seed: "persona-5", gaps: .kept)

        #expect(first.roles.count == 8 && first.roles != second.roles, "ids that differ in one bit still read differently")
    }

    @Test("A line carries the place of the wording picked among its wordings, the wordings of another reader skipped")
    func wordingPlace() {
        let skipped = fill(TradeFixtures.italian, answers: TradeFixtures.answers(), seed: "persona-1", gaps: .kept)
        let line = (skipped.summary + skipped.roles + skipped.skills).first { $0.id == "rg-misto" }

        #expect(line == Self.plain("rg-misto", 1, "Rispetto delle patine originali"),
                "with no gender, the neutral wordings at places 0 to 2 are usable, and this seed picks place 1")

        let feminine = fill(
            TradeFixtures.italian, answers: TradeFixtures.answers(gender: .feminine), seed: "persona-1", gaps: .kept)
        let pair = (feminine.summary + feminine.roles + feminine.skills).first { $0.id == "rg-misto" }
        #expect(pair?.wording == 4, "the pairs at places 3 to 5 are hers, and this seed picks place 4")
        #expect(pair?.text == "Restauratrice rispettosa delle patine originali")
    }

    /// Three pairs that each need the slot `anni`.
    private static let pairsWithYears: [Forms] = [
        .gendered(masculine: "Operaio da {anni} anni", feminine: "Operaia da {anni} anni"),
        .gendered(masculine: "Operaio esperto da {anni} anni", feminine: "Operaia esperta da {anni} anni"),
        .gendered(masculine: "Operaio con {anni} anni di mestiere", feminine: "Operaia con {anni} anni di mestiere"),
    ]

    @Test("A person who gave a gender reads the pairs of a line that has some, one who gave none the neutral wordings")
    func genderedWordingsForAGender() {
        let cv = TradeFixtures.cv(roles: [TradeFixtures.line("first", [
            .neutral("Da {anni} anni nel mestiere"), .neutral("Nel mestiere da {anni} anni"),
            .neutral("{anni} anni di mestiere"),
        ] + Self.pairsWithYears)])
        func places(_ gender: Gender?) -> [Int] {
            (1...12).compactMap {
                fill(cv, answers: TradeFixtures.answers(trade: "prova", gender: gender, slots: ["anni": "4"]),
                     seed: "persona-\($0)", gaps: .kept).roles.first?.wording
            }
        }

        let feminine = places(.feminine), masculine = places(.masculine), none = places(nil)

        #expect(feminine.count == 12 && feminine.allSatisfy { (3...5).contains($0) }, "only her pairs: \(feminine)")
        #expect(masculine.count == 12 && masculine.allSatisfy { (3...5).contains($0) }, "only his pairs: \(masculine)")
        #expect(none.count == 12 && none.allSatisfy { (0...2).contains($0) }, "only the neutral wordings: \(none)")
        #expect(Set(feminine).count > 1 && Set(none).count > 1, "the seed still picks among each reader's wordings")
    }

    @Test("A person who gave a gender reads a neutral wording when no gendered one can be filled")
    func neutralWhenNoPairCanBeFilled() {
        let cv = TradeFixtures.cv(roles: [TradeFixtures.line("first", [
            .neutral("Lavoro nel mestiere"), .neutral("Pratica del mestiere"), .neutral("Mestiere svolto con cura"),
        ] + Self.pairsWithYears)])

        let places = (1...12).compactMap {
            fill(
                cv, answers: TradeFixtures.answers(trade: "prova", gender: .feminine),
                seed: "persona-\($0)", gaps: .kept)
                .roles.first?.wording
        }

        #expect(places.count == 12 && places.allSatisfy { (0...2).contains($0) }, "no answer for her pairs: \(places)")
    }

    /// A trade of one role, whose one wording has a number slot.
    private static let inTheWorkshop = TradeFixtures.cv(
        roles: [TradeFixtures.line("r1", TradeFixtures.neutral("Da {anni|anno|anni} in bottega"))])

    @Test("A number slot prints its noun after the answer: the singular after one, the plural otherwise",
          arguments: [("1", "Da 1 anno in bottega"), (" 1 ", "Da  1  anno in bottega"), ("2", "Da 2 anni in bottega"),
                      ("11", "Da 11 anni in bottega"), ("21", "Da 21 anni in bottega"), ("0", "Da 0 anni in bottega")])
    func numberSlotNoun(answer: String, printed: String) {
        let filled = fill(Self.inTheWorkshop, answers: TradeFixtures.answers(trade: "prova", slots: ["anni": answer]),
                          seed: "persona-1", gaps: .kept)

        #expect(filled.roles.map(\.text) == [printed])
    }

    @Test("With gaps dropped, a number slot with no answer leaves its wording out, as a plain slot does")
    func numberSlotWithNoAnswer() {
        let filled = fill(Self.inTheWorkshop, answers: TradeFixtures.answers(trade: "prova", slots: ["anni": " "]),
                          seed: "persona-1", gaps: .dropped)

        #expect(filled.roles.isEmpty)
    }

    // MARK: A person of another trade

    /// A cook's answers, which also overlap the bell polisher's form: the same years, material, flag, role and
    /// employer type as a polisher would give.
    static func cook(_ answers: TradeAnswers) -> TradeAnswers {
        TradeFixtures.answers(
            trade: "cuoco", gender: answers.gender, band: answers.band, slots: answers.slots, flags: answers.flags,
            roles: answers.roles, employerTypes: answers.employerTypes, goals: ["Aprire un locale"],
            qualities: ["Rapidita"])
    }

    static let overlapping = TradeFixtures.answers(
        gender: .feminine, band: .senior, slots: ["anni": "25", "materiale": "bronzo"], flags: ["lavoroInQuota"],
        roles: ["caposquadra"], employerTypes: ["fonderia"])

    @Test("A person of the trade with an answer outside the form keeps every line they qualify for")
    func sameTradeWithAnswersOutsideTheForm() {
        let inside = Self.overlapping
        let withGaps = TradeFixtures.answers(
            gender: .feminine, band: .senior, slots: ["anni": "25", "materiale": "bronzo", "piatto": "risotto", "vuoto": " "],
            flags: ["lavoroInQuota", "haccp"], roles: ["caposquadra", "sous-chef"],
            employerTypes: ["fonderia", "ristorante"])

        let plain = fill(TradeFixtures.italian, answers: inside, seed: "persona-1", gaps: .kept)
        let filled = fill(TradeFixtures.italian, answers: withGaps, seed: "persona-1", gaps: .kept)

        #expect(!withGaps.outside(TradeFixtures.italian.vocabulary).isEmpty, "the gap is still reported")
        #expect(!filled.summary.isEmpty && !filled.roles.isEmpty && !filled.skills.isEmpty && !filled.norms.isEmpty)
        #expect(filled == plain, "what is outside the form changes nothing that is printed")
        #expect(filled.anotherTrade == nil)
    }

    @Test("A person of the trade who answered nothing is filled as the trade's, and says nothing of another trade")
    func sameTradeWithNoAnswers() {
        let filled = fill(
            TradeFixtures.italian, answers: TradeFixtures.answers(band: .senior), seed: "persona-1", gaps: .kept)

        #expect(!filled.roles.isEmpty && !filled.norms.isEmpty)
        #expect(filled.anotherTrade == nil)
    }

    @Test("A person of another trade with empty answers gets no line, summary or norm")
    func anotherTradeWithEmptyAnswers() {
        let filled = fill(
            TradeFixtures.italian, answers: Self.cook(TradeFixtures.answers(band: .senior)),
            seed: "persona-12", gaps: .kept)

        #expect((filled.summary + filled.roles + filled.skills).isEmpty && filled.norms.isEmpty)
        #expect(filled.title == nil && filled.role == nil, "the trade's name is not theirs")
        #expect(filled.anotherTrade == "cuoco")
        #expect(filled.goals == ["Aprire un locale"] && filled.qualities == ["Rapidita"], "their own words stay")
    }

    @Test("A person of another trade whose answers all overlap the form gets no line, summary or norm either")
    func anotherTradeWithOverlappingAnswers() {
        for band in Band.allCases {
            let answers = Self.cook(TradeFixtures.answers(
                gender: .feminine, band: band, slots: Self.overlapping.slots, flags: Self.overlapping.flags,
                roles: Self.overlapping.roles, employerTypes: Self.overlapping.employerTypes))

            let filled = fill(TradeFixtures.italian, answers: answers, seed: "persona-12", gaps: .kept)

            #expect(answers.outside(TradeFixtures.italian.vocabulary).isEmpty, "nothing is outside the form")
            #expect((filled.summary + filled.roles + filled.skills).isEmpty, "\(band): no line of the CV's trade")
            #expect(filled.norms.isEmpty, "\(band): the trade's norms are not the person's")
            #expect(filled.anotherTrade == "cuoco")
        }
    }

    @Test("The trade is compared as spelled: a different spelling is another trade")
    func tradeIsComparedAsSpelled() {
        let answers = TradeFixtures.answers(trade: "Lucidatore di campane", band: .senior, slots: ["anni": "25"])

        let filled = fill(TradeFixtures.italian, answers: answers, seed: "persona-1", gaps: .kept)

        #expect(filled.roles.isEmpty && filled.anotherTrade == "Lucidatore di campane")
    }

    @Test("Answers with no trade are refused, with the path of the field")
    func answersNeedATrade() {
        let error = #expect(throws: FormError.self) { try TradeAnswers.decoded(from: Data(#"{"band": "senior"}"#.utf8)) }

        #expect(error?.path == "trade")
        #expect(error?.reason == "the field is missing")
    }

    @Test("A blank trade names no trade and is refused, with the path of the field", arguments: ["", " ", "\n\t "])
    func answersNeedANonBlankTrade(trade: String) throws {
        let json = try JSONSerialization.data(withJSONObject: ["trade": trade])

        let error = #expect(throws: FormError.self) { try TradeAnswers.decoded(from: json) }

        #expect(error?.path == "trade")
        #expect(error?.reason == "the trade is blank")
    }

    @Test("Answers that name their trade are read with it")
    func answersCarryTheirTrade() throws {
        let answers = try TradeAnswers.decoded(from: Data(#"{"trade": "cuoco"}"#.utf8))

        #expect(answers.trade == "cuoco")
    }
}
