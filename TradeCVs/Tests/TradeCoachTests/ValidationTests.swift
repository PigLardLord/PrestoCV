import Testing
import TradeCVs
import TradeCoach

/// The checks of an answer, each with its typed code (coach analysis 2.2 and 5.2).
@Suite("Checking an answer")
struct ValidationTests {
    /// A cook's session asking `id`, after plain answers to the questions before it.
    func asking(_ id: QuestionID, _ reply: (Question) -> Answer? = plainReply) throws -> CoachSession {
        var session = CoachSession(CoachFixtures.cook)
        try session.walk(until: id, reply)
        try #require(session.asked?.id == id)
        return session
    }

    func refusal(_ answer: Answer, at id: QuestionID, thisYear year: Int = thisYear) throws -> SessionRefusal? {
        var session = try asking(id)
        let before = session
        do {
            try session.handle(.answer(answer), thisYear: year)
            return nil
        } catch {
            #expect(session == before, "a refused answer changes nothing")
            return error
        }
    }

    // MARK: Numbers and years

    @Test("The years are whole numbers from 0 to 60, spaces around them allowed")
    func years() throws {
        #expect(try refusal(.text("abc"), at: .years) == .invalid(.notANumber))
        #expect(try refusal(.text("-1"), at: .years) == .invalid(.notANumber))
        #expect(try refusal(.text("8,5"), at: .years) == .invalid(.notANumber))
        #expect(try refusal(.text("61"), at: .years) == .invalid(.numberOutOfRange(0...60)))
        #expect(try refusal(.text("0"), at: .years) == nil)
        #expect(try refusal(.text("60"), at: .years) == nil)
        #expect(try refusal(.text(" 8 "), at: .years) == nil)
    }

    @Test("A year has four digits, from 1900 to this year")
    func yearRange() throws {
        #expect(try refusal(.text("15"), at: .startYear) == .invalid(.notAYear))
        #expect(try refusal(.text("20155"), at: .startYear) == .invalid(.notAYear))
        #expect(try refusal(.text("duemila"), at: .startYear) == .invalid(.notAYear))
        #expect(try refusal(.text("1899"), at: .startYear) == .invalid(.yearOutOfRange(1900...2026)))
        #expect(try refusal(.text("2027"), at: .startYear) == .invalid(.yearOutOfRange(1900...2026)))
        #expect(try refusal(.text("1900"), at: .startYear) == nil)
        #expect(try refusal(.text("2026"), at: .startYear) == nil)
    }

    @Test("This year comes from the clock the caller passes, not from the device")
    func injectedClock() throws {
        #expect(try refusal(.text("2027"), at: .startYear, thisYear: 2027) == nil)
        #expect(try refusal(.text("2026"), at: .startYear, thisYear: 2025) == .invalid(.yearOutOfRange(1900...2025)))
    }

    @Test("Every year question checks its range: the end, the study year and an earlier job's years")
    func everyYearChecked() throws {
        #expect(try refusal(.text("2030"), at: .endYear) == .invalid(.yearOutOfRange(1900...2026)))
        #expect(try refusal(.text("2030"), at: .studyYear) == .invalid(.yearOutOfRange(1900...2026)))
        let earlier: (Question) -> Answer? = { $0.id == .earlierJobs ? .yes : plainReply($0) }
        var session = try asking(.earlierJob(1, .from), earlier)
        #expect(throws: SessionRefusal.invalid(.yearOutOfRange(1900...2026))) { try session.answer(.text("1850")) }
    }

    @Test("The end year may equal the start year, never come before it")
    func endNotBeforeStart() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.reach(.startYear, answering: .text("2015"))
        try session.walk(until: .endYear)
        #expect(throws: SessionRefusal.invalid(.endBeforeStart)) { try session.answer(.text("2014")) }
        try session.answer(.text("2015"))
        #expect(session.answer(for: .endYear) == .text("2015"))
    }

    @Test("An earlier job's end may not come before its start")
    func earlierJobEndNotBeforeStart() throws {
        let earlier: (Question) -> Answer? = { $0.id == .earlierJobs ? .yes : plainReply($0) }
        var session = try asking(.earlierJob(1, .from), earlier)
        try session.answer(.text("2010"))
        #expect(throws: SessionRefusal.invalid(.endBeforeStart)) { try session.answer(.text("2009")) }
        try session.answer(.text("2012"))
        #expect(session.asked?.id == .anotherJob(1))
    }

    // MARK: Picks

    @Test("At most three qualities, picked or written")
    func atMostThreeQualities() throws {
        let four: Answer = .picks([
            .option(.quality("precision"), label: "Precisione"), .option(.quality("autonomy"), label: "Autonomia"),
            .ownWords("Pazienza"), .ownWords("Puntualità"),
        ])
        #expect(try refusal(four, at: .qualities) == .invalid(.tooManyPicks(max: 3)))
        let three: Answer = .picks([
            .option(.quality("precision"), label: "Precisione"), .ownWords("Pazienza"), .ownWords("Puntualità"),
        ])
        #expect(try refusal(three, at: .qualities) == nil)
    }

    @Test("A pick must be one of the question's options")
    func pickAmongOptions() throws {
        #expect(try refusal(.choice(.employerType("hospital")), at: .employerType) == .invalid(.notAnOption))
        #expect(try refusal(.choice(.gender(.feminine)), at: .roleForm) == .invalid(.notAnOption))
        #expect(try refusal(.picks([.option(.quality("speed"), label: "Velocità")]), at: .qualities) == .invalid(.notAnOption))
        #expect(try refusal(.choice(.employerType("hotel")), at: .employerType) == nil)
    }

    @Test("Own words are taken only where the question allows them")
    func ownWordsWhereAllowed() throws {
        #expect(try refusal(.ownWords("Agriturismo"), at: .employerType) == .invalid(.ownWordsNotAllowed))
        #expect(try refusal(.ownWords("Capo partita"), at: .roleForm) == nil)
        #expect(try refusal(.picks([.ownWords("Rumeno")]), at: .languages) == nil)
    }

    @Test("The same pick twice is refused, an option and own words alike, ignoring case and accents")
    func repeatedPicks() throws {
        let sameOption: Answer = .picks([
            .option(.quality("precision"), label: "Precisione"), .option(.quality("precision"), label: "Precisione"),
        ])
        let sameWords: Answer = .picks([.option(.quality("precision"), label: "Precisione"), .ownWords("precisióne")])
        #expect(try refusal(sameOption, at: .qualities) == .invalid(.repeatedPick))
        #expect(try refusal(sameWords, at: .qualities) == .invalid(.repeatedPick))
    }

    @Test("A pick with no words is refused")
    func blankPick() throws {
        #expect(try refusal(.picks([.ownWords("  ")]), at: .qualities) == .invalid(.blankPick))
        #expect(try refusal(.picks([.option(.quality("precision"), label: "")]), at: .qualities) == .invalid(.blankPick))
    }

    @Test("An answer of another kind than the question's is refused")
    func wrongKind() throws {
        #expect(try refusal(.yes, at: .name) == .invalid(.wrongKind))
        #expect(try refusal(.text("sì"), at: .stillThere) == .invalid(.wrongKind))
        #expect(try refusal(.picks([]), at: .goals) == .invalid(.wrongKind))
        #expect(try refusal(.text("Cuoco"), at: .roleForm) == .invalid(.wrongKind))
    }

    // MARK: Events out of place

    @Test("Finishing is refused while a question is open or being changed, and every event is refused after it")
    func finishRefusals() throws {
        var session = CoachSession(CoachFixtures.cook)
        #expect(throws: SessionRefusal.questionsLeft) { try session.handle(.finish, thisYear: thisYear) }
        try session.walk()
        try session.handle(.edit(.name), thisYear: thisYear)
        #expect(throws: SessionRefusal.stillEditing) { try session.handle(.finish, thisYear: thisYear) }
        try session.handle(.cancelEdit, thisYear: thisYear)
        #expect(throws: SessionRefusal.nothingAsked) { try session.skip() }
        try session.handle(.finish, thisYear: thisYear)
        #expect(throws: SessionRefusal.ended) { try session.handle(.edit(.name), thisYear: thisYear) }
        #expect(throws: SessionRefusal.ended) { try session.handle(.finish, thisYear: thisYear) }
    }
}
