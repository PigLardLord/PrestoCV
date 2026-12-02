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
            name: "a slot no answer fills leaves its line out", answers: TradeFixtures.answers(),
            line: "rc-materiale", printed: nil),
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

@Suite("Filling a trade's CV for one person")
struct FillingTests {
    @Test("A line is printed only when the answers meet its conditions and fill its slots", arguments: FillRow.rows)
    func conditionsAndSlots(row: FillRow) {
        let filled = fill(TradeFixtures.italian, answers: row.answers, seed: "persona-1")

        #expect(printed(row.line, in: filled) == row.printed, "a line needs every condition met and every slot answered")
    }

    @Test("The wording follows the gender the person chose; with none, only a neutral wording is printed",
          arguments: GenderRow.rows)
    func gender(row: GenderRow) {
        let filled = fill(row.cv, answers: TradeFixtures.answers(gender: row.gender), seed: "persona-1")

        #expect(printed(row.line, in: filled) == row.printed, "a gendered wording is printed only for that gender")
    }

    @Test("Goals and qualities are the person's own: empty without an answer, as given with one")
    func goalsAndQualities() {
        let unanswered = fill(TradeFixtures.italian, answers: TradeFixtures.answers(), seed: "persona-1")
        let answered = fill(
            TradeFixtures.italian,
            answers: TradeFixtures.answers(goals: ["Restaurare campane storiche"], qualities: ["Pazienza"]),
            seed: "persona-1")

        #expect(unanswered.goals.isEmpty && unanswered.qualities.isEmpty, "the form never writes a goal or a quality")
        #expect(answered.goals == ["Restaurare campane storiche"], "the person's goals are printed as given")
        #expect(answered.qualities == ["Pazienza"], "the person's qualities are printed as given")
    }

    @Test("The summary is the sentences of the person's band; with no band it stays empty")
    func summaryOfTheBand() {
        let experienced = fill(
            TradeFixtures.italian, answers: TradeFixtures.answers(band: .experienced, slots: ["anni": "6"]),
            seed: "persona-1")
        let noBand = fill(TradeFixtures.italian, answers: TradeFixtures.answers(slots: ["anni": "6"]), seed: "persona-1")

        #expect(experienced.summary.map(\.id) == ["s-e1", "s-e2"], "the summary of the experienced band")
        #expect(noBand.summary.isEmpty, "no band, no summary")
    }

    @Test("The same seed gives the same CV, and the wording is picked by a stable hash, not by the process's hasher")
    func determinism() {
        let answers = TradeFixtures.answers(band: .experienced, slots: ["anni": "6"], employerTypes: ["fonderia"])

        let filled = fill(TradeFixtures.italian, answers: answers, seed: "persona-1")

        #expect(filled == fill(TradeFixtures.italian, answers: answers, seed: "persona-1"), "same seed, same CV")
        #expect(filled == FilledCV(
            trade: "lucidatore di campane", market: .italy,
            summary: [
                FilledLine(id: "s-e1", text: "Lucida campane da 6 anni."),
                FilledLine(id: "s-e2", text: "Sa leggere il metallo con lo sguardo."),
            ],
            roles: [
                FilledLine(id: "r1", text: "Lucidatura manuale del bronzo delle campane"),
                FilledLine(id: "r2", text: "Pulizia profonda dalle concrezioni"),
                FilledLine(id: "r3", text: "Ispezione visiva di crepe e usura"),
                FilledLine(id: "r4", text: "Applicazione di una cera protettiva a fine lavoro"),
                FilledLine(id: "rg-misto", text: "Rispetto delle patine originali"),
            ],
            skills: [
                FilledLine(id: "k1", text: "Pulitura con abrasivi a grana fine"),
                FilledLine(id: "k2", text: "Conoscenza delle leghe campanarie"),
                FilledLine(id: "k3", text: "Gestione ordinata degli attrezzi"),
                FilledLine(id: "k4", text: "Lucidatura a specchio dei bordi"),
            ],
            norms: [NormRef(list: "elenco-prova", id: "N-1", title: "Lucidatura di manufatti in bronzo")],
            goals: [], qualities: []), "the CV pinned for this seed: any other hash picks other wordings")
    }

    @Test("Six people with the same answers: every two of them share under half of their lines")
    func variety() throws {
        let answers = TradeFixtures.answers(band: .experienced, slots: ["anni": "6"], employerTypes: ["fonderia"])
        let people = ["persona-1", "persona-2", "persona-3", "persona-4", "persona-5", "persona-6"]

        let cvs = people.map { fill(TradeFixtures.italian, answers: answers, seed: $0) }

        let lines = cvs.map { Set(($0.summary + $0.roles + $0.skills).map { $0.id + "=" + $0.text }) }
        try #require(lines.allSatisfy { $0.count == 11 }, "each CV prints the same 11 lines, in its own wordings")
        var shares: [String] = []
        for first in people.indices {
            for second in people.indices where second > first {
                let shared = lines[first].intersection(lines[second]).count
                if shared * 2 >= 11 { shares.append("\(people[first]) and \(people[second]) share \(shared) of 11") }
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
            trade: "prova", market: .italy, language: "it",
            vocabulary: Vocabulary(slots: [], flags: [], roles: [], employerTypes: []), summary: [], roles: lines,
            skills: [], norms: [], provenance: TradeFixtures.provenance)

        let first = fill(cv, answers: TradeFixtures.answers(), seed: "persona-1")
        let second = fill(cv, answers: TradeFixtures.answers(), seed: "persona-5")

        #expect(first.roles.count == 8 && first.roles != second.roles, "ids that differ in one bit still read differently")
    }
}
