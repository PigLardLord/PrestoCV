import Foundation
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

    static func answers(gender: Gender? = nil, slots: [String: String] = [:], flags: Set<String> = []) -> TradeAnswers {
        TradeFixtures.answers(trade: "cuoco", gender: gender, slots: slots, flags: flags)
    }

    /// Eight lines with no slot and no condition, as many as the roles print: each one prints whole for anyone.
    static let whole = (1...8).map { TradeFixtures.line("w\($0)", TradeFixtures.neutral("Compito numero \($0)")) }

    /// Seven lines that each need one of the flags `f1`-`f7`.
    static let flagged = (1...7).map {
        TradeFixtures.line(
            "a\($0)", TradeFixtures.neutral("Compito numero \($0)"),
            requires: [Requirement(.flag, "f\($0)", negated: false)])
    }

    static let seeds = (1...12).map { "persona-\($0)" }

    static func role(_ id: String, in filled: FilledCV) -> FilledLine? { filled.roles.first { $0.id == id } }
}

@Suite("Gaps: a line that only misses an answer is kept, with a gap where the answer goes")
struct GapTests {
    @Test("A cook who skipped the place they worked gets the sentence that names it, with a gap where the name goes")
    func skippedPlaceKeepsItsSentence() throws {
        let filled = fill(GapFixtures.cook, answers: GapFixtures.answers(), seed: "persona-1", gaps: .kept)

        let line = try #require(GapFixtures.role("place", in: filled), "the sentence is true of the cook: it stays")
        #expect(line.pieces == [.text("Preparazione dei piatti presso "), .gap(GapFixtures.employer)],
                "the words of the wording, then a gap that names the slot")
    }

    @Test("A line with two slots, one answered: the answer in its place and a gap in the other; the text joins them")
    func oneOfTwoSlotsAnswered() throws {
        let filled = fill(
            GapFixtures.cook, answers: GapFixtures.answers(slots: ["years": "4"]), seed: "persona-1", gaps: .kept)

        let line = try #require(GapFixtures.role("both", in: filled))
        #expect(line.pieces == [
            .text("Cucina da "), .answer(GapFixtures.years, value: "4"), .text(" presso "), .gap(GapFixtures.employer),
        ], "the answer keeps its slot's token beside the value")
        #expect(line.text == "Cucina da 4 anni presso ", "the answer with its noun, and nothing for the gap")
    }

    @Test("An empty or blank answer is no answer: the line keeps a gap where it goes", arguments: ["", " ", " \n\t "])
    func blankAnswerIsAGap(answer: String) throws {
        let answers = GapFixtures.answers(slots: ["employer": answer])

        let filled = fill(GapFixtures.cook, answers: answers, seed: "persona-1", gaps: .kept)

        let line = try #require(GapFixtures.role("place", in: filled))
        #expect(line.pieces == [.text("Preparazione dei piatti presso "), .gap(GapFixtures.employer)],
                "a blank answer is never printed")
    }

    @Test("A line whose condition fails is left out, even when its only other lack is a slot with no answer")
    func failedConditionLeavesTheLineOut() {
        let withoutTheFlag = fill(GapFixtures.cook, answers: GapFixtures.answers(), seed: "persona-1", gaps: .kept)
        let withTheFlag = fill(
            GapFixtures.cook, answers: GapFixtures.answers(flags: ["haccp"]), seed: "persona-1", gaps: .kept)

        #expect(GapFixtures.role("haccp", in: withoutTheFlag) == nil, "a flag the person did not set: not their line")
        #expect(GapFixtures.role("haccp", in: withTheFlag)?.pieces == [
            .text("Piano HACCP applicato presso "), .gap(GapFixtures.employer),
        ], "with the flag set, only the place is missing: the line is kept with its gap")
    }

    @Test("A number slot with no answer is a gap that keeps its nouns, so an answer put in it prints its noun")
    func numberGapKeepsItsNouns() throws {
        let answers = GapFixtures.answers(slots: ["employer": "Trattoria Invented"])

        let filled = fill(GapFixtures.cook, answers: answers, seed: "persona-1", gaps: .kept)

        let line = try #require(GapFixtures.role("both", in: filled))
        #expect(line.pieces == [
            .text("Cucina da "), .gap(GapFixtures.years), .text(" presso "),
            .answer(GapFixtures.employer, value: "Trattoria Invented"),
        ])
        #expect(FilledLine.Piece.answer(GapFixtures.years, value: "1").text == "1 anno", "the singular after one")
        #expect(FilledLine.Piece.answer(GapFixtures.years, value: "3").text == "3 anni", "the plural after any other")
        #expect(FilledLine.Piece.gap(GapFixtures.years).text.isEmpty, "a gap prints nothing")
    }

    @Test("A gap is no answer the person gave: among lines with a gap, one that holds an answer comes first")
    func aGapIsNoAnswer() {
        let cv = GapFixtures.cv(roles: [
            TradeFixtures.line("gap-only", TradeFixtures.neutral("Servizio presso {employer}")),
            TradeFixtures.line("partly", TradeFixtures.neutral("Da {years|anno|anni} presso {employer}")),
        ] + GapFixtures.flagged)
        let answers = GapFixtures.answers(slots: ["years": "3"], flags: Set((1...7).map { "f\($0)" }))

        let kept = GapFixtures.seeds.map { fill(cv, answers: answers, seed: $0, gaps: .kept).roles.map(\.id) }

        #expect(kept.allSatisfy { $0 == ["partly", "a1", "a2", "a3", "a4", "a5", "a6", "a7"] },
                "eight places: the years' line and the seven flags'; the line with only a gap gives way: \(kept)")
    }

    @Test("A line with only a gap comes after every line the person can print whole, whatever the seed picks")
    func gapOnlyComesAfterWholeLines() {
        let gapOnly = TradeFixtures.line("gap-only", TradeFixtures.neutral("Servizio presso {employer}"))
        let cv = GapFixtures.cv(roles: [gapOnly] + GapFixtures.whole)

        let kept = GapFixtures.seeds.map { fill(cv, answers: GapFixtures.answers(), seed: $0, gaps: .kept) }
        let dropped = GapFixtures.seeds.map { fill(cv, answers: GapFixtures.answers(), seed: $0, gaps: .dropped) }

        #expect(kept.allSatisfy { $0.roles.map(\.id) == GapFixtures.whole.map(\.id) },
                "eight places, eight whole lines: the line with a gap gives way: \(kept.map { $0.roles.map(\.id) })")
        #expect(kept == dropped, "the whole lines kept are those printed with gaps dropped")
    }

    @Test("A line with an answer and a gap comes after every line the person can print whole, one with no slot too")
    func answeredGapComesAfterWholeLines() {
        let cv = GapFixtures.cv(
            roles: [TradeFixtures.line("partly", TradeFixtures.neutral("Da {years|anno|anni} presso {employer}"))]
                + GapFixtures.whole)
        let answers = GapFixtures.answers(slots: ["years": "3"])

        let kept = GapFixtures.seeds.map { fill(cv, answers: answers, seed: $0, gaps: .kept).roles.map(\.id) }

        #expect(kept.allSatisfy { $0 == GapFixtures.whole.map(\.id) }, "an answer outranks no whole line: \(kept)")
    }

    @Test("A core line with no answer for its slot is kept in a full section before every other line, with its gap")
    func coreLineKeepsItsGap() throws {
        let cv = GapFixtures.cv(roles: GapFixtures.flagged + [
            TradeFixtures.line("plain", TradeFixtures.neutral("Pulizia della cucina a fine servizio")),
            TradeFixtures.line("core", TradeFixtures.neutral("Cucina presso {employer}"), core: true),
        ])
        let answers = GapFixtures.answers(flags: Set((1...7).map { "f\($0)" }))

        let kept = GapFixtures.seeds.map { fill(cv, answers: answers, seed: $0, gaps: .kept) }

        #expect(kept.allSatisfy { $0.roles.map(\.id) == GapFixtures.flagged.map(\.id) + ["core"] },
                "nine lines, eight places: the core line stays and the line that needs no answer gives way")
        let core = try #require(GapFixtures.role("core", in: kept[0]))
        #expect(core.pieces == [.text("Cucina presso "), .gap(GapFixtures.employer)])
    }

    @Test("A line whose wordings are one with a gap and one whole reads the whole one, whatever the seed picks")
    func wholeWordingBeforeAGap() {
        let cv = GapFixtures.cv(
            roles: [TradeFixtures.line("two", TradeFixtures.neutral("Cucina presso {employer}", "Cucina di linea"))])

        let lines = GapFixtures.seeds.map {
            GapFixtures.role("two", in: fill(cv, answers: GapFixtures.answers(), seed: $0, gaps: .kept))
        }

        #expect(lines.allSatisfy { $0?.wording == 1 && $0?.pieces == [.text("Cucina di linea")] }, "\(lines)")
    }

    @Test("A gendered wording with a gap gives way to a whole neutral one: the line reads as with gaps dropped")
    func wholeNeutralBeforeGappedGendered() {
        let cv = GapFixtures.cv(roles: [TradeFixtures.line("cook", [
            .gendered(masculine: "Cuoco presso {employer}", feminine: "Cuoca presso {employer}"),
            .neutral("Cucina di linea"),
        ])])
        let answers = GapFixtures.answers(gender: .feminine)

        let kept = GapFixtures.seeds.map { fill(cv, answers: answers, seed: $0, gaps: .kept) }
        let dropped = GapFixtures.seeds.map { fill(cv, answers: answers, seed: $0, gaps: .dropped) }

        let neutral = FilledLine(id: "cook", wording: 1, pieces: [.text("Cucina di linea")])
        #expect(kept.allSatisfy { $0.roles == [neutral] }, "the neutral wording, whole, not hers with a gap")
        #expect(kept == dropped, "a line that prints whole reads the same whether gaps are kept or dropped")
    }

    @Test("With no whole wording, the person reads the wording of their gender, with its gap")
    func gappedWordingInTheirGender() {
        let cv = GapFixtures.cv(roles: [TradeFixtures.line("cook", [
            .gendered(masculine: "Cuoco presso {employer}", feminine: "Cuoca presso {employer}"),
            .neutral("Cucina presso {employer}"),
        ])])

        let answers = GapFixtures.answers(gender: .feminine)

        let lines = GapFixtures.seeds.map { fill(cv, answers: answers, seed: $0, gaps: .kept).roles.first }

        #expect(lines.allSatisfy { $0?.pieces == [.text("Cuoca presso "), .gap(GapFixtures.employer)] }, "\(lines)")
    }

    @Test("A line with no gap is written as JSON as before: its id and its text, the answers in it")
    func wholeLineAsJSON() throws {
        let line = FilledLine(id: "both", wording: 0, pieces: [
            .text("Cucina da "), .answer(GapFixtures.years, value: "1"), .text(" presso Trattoria Invented"),
        ])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]

        let json = String(decoding: try encoder.encode(line), as: UTF8.self)

        #expect(json == #"{"id":"both","text":"Cucina da 1 anno presso Trattoria Invented"}"#)
    }

    @Test("A line with a gap is never written as JSON as if it were whole: writing it, or a CV that holds it, throws")
    func lineWithAGapIsNotWritten() {
        let line = FilledLine(id: "place", wording: 0, pieces: [.text("Cucina presso "), .gap(GapFixtures.employer)])
        let filled = fill(GapFixtures.cook, answers: GapFixtures.answers(), seed: "persona-1", gaps: .kept)

        #expect(throws: EncodingError.self) { try JSONEncoder().encode(line) }
        #expect(throws: EncodingError.self) { try JSONEncoder().encode(filled) }
    }

    @Test("With gaps dropped, a line that misses an answer is left out; the other lines are filled as with gaps kept")
    func droppedGapsLeaveTheLineOut() {
        let answers = GapFixtures.answers(slots: ["years": "4"], flags: ["haccp"])

        let kept = fill(GapFixtures.cook, answers: answers, seed: "persona-1", gaps: .kept)
        let dropped = fill(GapFixtures.cook, answers: answers, seed: "persona-1", gaps: .dropped)

        #expect(kept.roles.map(\.id) == ["place", "both", "haccp", "plain"], "kept: every line, three with a gap")
        #expect(dropped.roles == kept.roles.filter { $0.id == "plain" }, "dropped: only the line the answers complete")
    }

    @Test("With gaps dropped, a line whose slots are all answered is printed as with gaps kept")
    func droppedGapsKeepCompleteLines() {
        let answers = GapFixtures.answers(slots: ["years": "1", "employer": "Trattoria Invented"])

        let kept = fill(GapFixtures.cook, answers: answers, seed: "persona-1", gaps: .kept)
        let dropped = fill(GapFixtures.cook, answers: answers, seed: "persona-1", gaps: .dropped)

        #expect(dropped == kept, "no line misses an answer, so dropping gaps changes nothing")
        #expect(dropped.roles.map(\.text) == [
            "Preparazione dei piatti presso Trattoria Invented", "Cucina da 1 anno presso Trattoria Invented",
            "Pulizia della cucina a fine servizio",
        ])
    }
}
