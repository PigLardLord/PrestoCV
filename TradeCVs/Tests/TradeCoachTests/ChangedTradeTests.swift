import Testing
import TradeCVs
import TradeCoach

/// A session whose person picked a wrong trade and changes it from the chat (#718).
@Suite("Changing the trade of a session")
struct ChangedTradeTests {
    private static let carer = TradeEntry(
        trade: "carer", names: TradeNames(shown: "Assistente familiare", aliases: []),
        qualifications: ["bls-d", "driving-licence"])

    /// A nurse's session answered up to the start year: no degree, so the job named without it too.
    private func nurse() throws -> CoachSession {
        var session = CoachSession(script: Script(trade: ScriptTests.nurse, languages: CoachFixtures.languages))
        try session.walk(until: .startYear) { question in
            switch question.id {
            case .name: .text("Marta Galli")
            case .roleForm: .choice(.roleName(.feminine))
            case .flag("nursing-degree"): .no
            case .flag("bls-d"): .yes
            default: plainReply(question)
            }
        }
        return session
    }

    @Test("What the job is called is asked again; the answers both trades ask for stay, the others go")
    func changes() throws {
        let before = try nurse()
        #expect(before.answer(for: .roleWithout) != nil)

        let after = before.changed(
            to: Script(trade: Self.carer, languages: CoachFixtures.languages), thisYear: thisYear)

        #expect(after.script.trade == Self.carer)
        for id in [QuestionID.name, .flag("bls-d"), .years, .employer, .jobCity] {
            let given = try #require(before.answer(for: id), "\(id)")
            #expect(after.answer(for: id) == given, "\(id)")
        }
        for id in [QuestionID.roleForm, .roleWithout, .flag("nursing-degree")] {
            #expect(after.answer(for: id) == nil, "\(id)")
        }
        #expect(after.asked?.id == .roleForm)
        var walked = after
        try walked.answer(.choice(.roleName(.shown)))
        #expect(walked.asked?.id == .flag("driving-licence"), "The new trade's own question is asked")
    }

    @Test("A role that was skipped is asked again, in words when the new choice is no trade of the list")
    func skippedRole() throws {
        var before = CoachSession(script: Script(trade: ScriptTests.nurse, languages: CoachFixtures.languages))
        try before.walk(until: .years) { $0.id == .roleForm ? nil : plainReply($0) }

        let after = before.changed(
            to: .withoutForm(searchedFor: "Pizzaiolo", languages: CoachFixtures.languages), thisYear: thisYear)

        #expect(after.asked?.id == .roleForm)
        #expect(after.prefill(for: .roleForm) == .text("Pizzaiolo"))
    }

    @Test("The same trade in another language keeps what the job is called, under its name there", arguments: [
        TradeNames(shown: "Nurse", aliases: []),
        TradeNames(shown: "Nurse", gendered: GenderedName(masculine: "Nurse", feminine: "Nurse"), aliases: []),
    ])
    func sameTrade(names: TradeNames) throws {
        let before = try nurse()
        let english = TradeEntry(trade: ScriptTests.nurse.trade, names: names, qualifications: ["bls-d"])

        let after = before.changed(
            to: Script(trade: english, languages: CoachFixtures.languages), thisYear: thisYear)

        #expect(after.answer(for: .roleForm) == .choice(.roleName(.shown)))
        #expect(after.answer(for: .flag("bls-d")) == .yes)
        #expect(after.answer(for: .flag("nursing-degree")) == nil)
        #expect(after.asked?.id == before.asked?.id)
    }

    @Test("The job named without the qualification keeps its name too, where a man and a woman are called the same")
    func sameCloseTrade() throws {
        func nurse(orElse names: TradeNames) -> Script {
            Script(
                trade: TradeEntry(
                    trade: ScriptTests.nurse.trade, names: TradeNames(shown: "Nurse", aliases: []),
                    needs: ["nursing-degree"], qualifications: ["nursing-degree"], close: CloseTrade(names: names)),
                languages: CoachFixtures.languages)
        }
        let gendered = GenderedName(masculine: "Operatore", feminine: "Operatrice")
        var before = CoachSession(
            script: nurse(orElse: TradeNames(shown: "Operatore/trice", gendered: gendered, aliases: [])))
        try before.walk(until: .years) { question in
            switch question.id {
            case .roleForm: .choice(.roleName(.shown))
            case .flag("nursing-degree"): .no
            case .roleWithout: .choice(.roleName(.feminine))
            default: plainReply(question)
            }
        }
        let same = GenderedName(masculine: "Carer", feminine: "Carer")

        let after = before.changed(
            to: nurse(orElse: TradeNames(shown: "Carer", gendered: same, aliases: [])), thisYear: thisYear)

        #expect(after.answer(for: .roleWithout) == .choice(.roleName(.shown)))
    }

    @Test("Two scripts are of one trade by its id, or by the words typed when it is not in the list")
    func sameTradeOrNot() {
        func own(_ words: String) -> Script {
            .withoutForm(searchedFor: words, languages: CoachFixtures.languages)
        }
        let carer = Script(trade: Self.carer, languages: CoachFixtures.languages)
        #expect(carer.isOfTheSameTrade(as: Script(trade: Self.carer, languages: ["en"])))
        #expect(!carer.isOfTheSameTrade(as: Script(trade: ScriptTests.nurse, languages: CoachFixtures.languages)))
        #expect(own("Giostraio").isOfTheSameTrade(as: own("Giostraio")))
        #expect(!own("Giostraio").isOfTheSameTrade(as: own("Pizzaiolo")))
        #expect(!own("").isOfTheSameTrade(as: carer))
    }
}
