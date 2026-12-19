import Testing
import TradeCVs

/// A cook in Italian whose lines have one wording each, so that a test reads the exact pieces of a line: a sentence
/// that names the place the person worked, one with their years and the place, one that also needs a flag, and one
/// with no slot.
enum GapFixtures {
    static let years = FilledLine.Slot.counted("years", one: "anno", other: "anni")
    static let employer = FilledLine.Slot.plain("employer")

    static func cv(roles: [Line]) -> TradeCV {
        TradeCV(
            trade: "cuoco", market: .italy, language: "it", names: TradeFixtures.names("Cuoco/a"),
            vocabulary: Vocabulary(
                slots: ["employer", "years"], flags: ["haccp"] + (1...7).map { "f\($0)" }, roles: [], employerTypes: [],
                acronyms: ["HACCP"]),
            summary: [], roles: roles, skills: [], norms: [], provenance: TradeFixtures.provenance)
    }

    static let cook = cv(roles: [
        TradeFixtures.line("place", TradeFixtures.neutral("Preparazione dei piatti presso {employer}")),
        TradeFixtures.line("both", TradeFixtures.neutral("Cucina da {years|anno|anni} presso {employer}")),
        TradeFixtures.line(
            "haccp", TradeFixtures.neutral("Piano HACCP applicato presso {employer}"),
            requires: [Requirement(.flag, "haccp", negated: false)]),
        TradeFixtures.line("plain", TradeFixtures.neutral("Pulizia della cucina a fine servizio")),
    ])

    static func answers(slots: [String: String] = [:], flags: Set<String> = []) -> TradeAnswers {
        TradeFixtures.answers(trade: "cuoco", slots: slots, flags: flags)
    }

    static func role(_ id: String, in filled: FilledCV) -> FilledLine? { filled.roles.first { $0.id == id } }
}

@Suite("Gaps: a line that only misses an answer is kept, with a gap where the answer goes")
struct GapTests {
    @Test("A cook who skipped the place they worked gets the sentence that names it, with a gap where the name goes")
    func skippedPlaceKeepsItsSentence() throws {
        let filled = fill(GapFixtures.cook, answers: GapFixtures.answers(), seed: "persona-1")

        let line = try #require(GapFixtures.role("place", in: filled), "the sentence is true of the cook: it stays")
        #expect(line.pieces == [.text("Preparazione dei piatti presso "), .gap(GapFixtures.employer)],
                "the words of the wording, then a gap that names the slot")
    }

    @Test("A line with two slots, one answered: the answer in its place and a gap in the other; the text joins them")
    func oneOfTwoSlotsAnswered() throws {
        let filled = fill(GapFixtures.cook, answers: GapFixtures.answers(slots: ["years": "4"]), seed: "persona-1")

        let line = try #require(GapFixtures.role("both", in: filled))
        #expect(line.pieces == [
            .text("Cucina da "), .answer(GapFixtures.years, value: "4"), .text(" presso "), .gap(GapFixtures.employer),
        ], "the answer keeps its slot's token beside the value")
        #expect(line.text == "Cucina da 4 anni presso ", "the answer with its noun, and nothing for the gap")
    }

    @Test("An empty or blank answer is no answer: the line keeps a gap where it goes", arguments: ["", " ", " \n\t "])
    func blankAnswerIsAGap(answer: String) throws {
        let answers = GapFixtures.answers(slots: ["employer": answer])

        let filled = fill(GapFixtures.cook, answers: answers, seed: "persona-1")

        let line = try #require(GapFixtures.role("place", in: filled))
        #expect(line.pieces == [.text("Preparazione dei piatti presso "), .gap(GapFixtures.employer)],
                "a blank answer is never printed")
    }

    @Test("A line whose condition fails is left out, even when its only other lack is a slot with no answer")
    func failedConditionLeavesTheLineOut() {
        let withoutTheFlag = fill(GapFixtures.cook, answers: GapFixtures.answers(), seed: "persona-1")
        let withTheFlag = fill(GapFixtures.cook, answers: GapFixtures.answers(flags: ["haccp"]), seed: "persona-1")

        #expect(GapFixtures.role("haccp", in: withoutTheFlag) == nil, "a flag the person did not set: not their line")
        #expect(GapFixtures.role("haccp", in: withTheFlag)?.pieces == [
            .text("Piano HACCP applicato presso "), .gap(GapFixtures.employer),
        ], "with the flag set, only the place is missing: the line is kept with its gap")
    }

    @Test("A number slot with no answer is a gap that keeps its nouns, so an answer put in it prints its noun")
    func numberGapKeepsItsNouns() throws {
        let answers = GapFixtures.answers(slots: ["employer": "Trattoria Invented"])

        let filled = fill(GapFixtures.cook, answers: answers, seed: "persona-1")

        let line = try #require(GapFixtures.role("both", in: filled))
        #expect(line.pieces == [
            .text("Cucina da "), .gap(GapFixtures.years), .text(" presso "),
            .answer(GapFixtures.employer, value: "Trattoria Invented"),
        ])
        #expect(FilledLine.Piece.answer(GapFixtures.years, value: "1").text == "1 anno", "the singular after one")
        #expect(FilledLine.Piece.answer(GapFixtures.years, value: "3").text == "3 anni", "the plural after any other")
        #expect(FilledLine.Piece.gap(GapFixtures.years).text.isEmpty, "a gap prints nothing")
    }

    @Test("A gap is no answer the person gave: a line kept for an answer comes before a line that has only a gap")
    func aGapIsNoAnswer() {
        let answered = (1...7).map {
            TradeFixtures.line(
                "a\($0)", TradeFixtures.neutral("Compito numero \($0)"),
                requires: [Requirement(.flag, "f\($0)", negated: false)])
        }
        let cv = GapFixtures.cv(roles: [
            TradeFixtures.line("gap-only", TradeFixtures.neutral("Servizio presso {employer}")),
            TradeFixtures.line("partly", TradeFixtures.neutral("Da {years|anno|anni} presso {employer}")),
        ] + answered)
        let answers = GapFixtures.answers(slots: ["years": "3"], flags: Set((1...7).map { "f\($0)" }))

        let kept = (1...12).map { fill(cv, answers: answers, seed: "persona-\($0)").roles.map(\.id) }

        #expect(kept.allSatisfy { $0 == ["partly", "a1", "a2", "a3", "a4", "a5", "a6", "a7"] },
                "eight places: the years' line and the seven flags'; the line with only a gap gives way: \(kept)")
    }

    @Test("With gaps dropped, a line that misses an answer is left out; the other lines are filled as with gaps kept")
    func droppedGapsLeaveTheLineOut() {
        let answers = GapFixtures.answers(slots: ["years": "4"], flags: ["haccp"])

        let kept = fill(GapFixtures.cook, answers: answers, seed: "persona-1")
        let dropped = fill(GapFixtures.cook, answers: answers, seed: "persona-1", gaps: .dropped)

        #expect(kept.roles.map(\.id) == ["place", "both", "haccp", "plain"], "kept: every line, three with a gap")
        #expect(dropped.roles == kept.roles.filter { $0.id == "plain" }, "dropped: only the line the answers complete")
    }

    @Test("With gaps dropped, a line whose slots are all answered is printed as with gaps kept")
    func droppedGapsKeepCompleteLines() {
        let answers = GapFixtures.answers(slots: ["years": "1", "employer": "Trattoria Invented"])

        let kept = fill(GapFixtures.cook, answers: answers, seed: "persona-1")
        let dropped = fill(GapFixtures.cook, answers: answers, seed: "persona-1", gaps: .dropped)

        #expect(dropped == kept, "no line misses an answer, so dropping gaps changes nothing")
        #expect(dropped.roles.map(\.text) == [
            "Preparazione dei piatti presso Trattoria Invented", "Cucina da 1 anno presso Trattoria Invented",
            "Pulizia della cucina a fine servizio",
        ])
    }
}
