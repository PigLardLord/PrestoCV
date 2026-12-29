import Testing
import TradeCVs
import TradeCoach

/// A session closed halfway is kept as its answers and skips, and resumed from them, after a restart or an app update
/// that changed the trade's form (#874).
@Suite("Resuming a session from what was kept")
struct ResumeTests {
    /// The maintenance technician's session, answered up to the degree, with the start year skipped.
    func halfway() throws -> CoachSession {
        var session = CoachSession(CoachFixtures.maintenance)
        try session.walk(until: .degree) { question in
            question.id == .startYear ? nil : ResultTests.maintenanceAnswers[question.id] ?? plainReply(question)
        }
        return session
    }

    func resumed(_ session: CoachSession, over script: Script? = nil,
                 adding extra: [QuestionID: Answer] = [:]) -> CoachSession {
        CoachSession(script: script ?? session.script, answers: session.answers.merging(extra) { kept, _ in kept },
                     skipped: session.skipped, thisYear: thisYear)
    }

    @Test("A session resumed from its answers and skips is the same session, at the same question")
    func sameSession() throws {
        let session = try halfway()
        #expect(session.skipped == [.startYear])
        #expect(session.answers[.employer] == .text("Ospedale Maggiore"))
        let again = resumed(session)
        #expect(again == session)
        #expect(again.asked?.id == .degree)
        #expect(again.history == session.history)
    }

    @Test("A finished walk resumed gives the same result")
    func sameResult() throws {
        var session = CoachSession(CoachFixtures.maintenance)
        try session.walk { ResultTests.maintenanceAnswers[$0.id] }
        let result = try #require(session.result)
        #expect(resumed(session).result == result)
    }

    @Test("An answer to a question the script does not ask is ignored")
    func unknownQuestionIgnored() throws {
        let session = try halfway()
        let again = resumed(session, adding: [.flag("crane"): .yes, .slot("machines"): .text("Gru"),
                                              .earlierJob(9, .role): .text("Gruista")])
        #expect(again == session)
    }

    @Test("A saved answer its question no longer takes is dropped, and the question is asked again")
    func answerNoLongerTaken() throws {
        var session = try halfway()
        try session.handle(.edit(.employerType), thisYear: thisYear)
        try session.answer(.choice(.employerType("factory")))
        var answers = session.answers
        answers[.employerType] = .choice(.employerType("shipyard"))
        let again = CoachSession(script: session.script, answers: answers, skipped: session.skipped, thisYear: thisYear)
        #expect(again.answer(for: .employerType) == nil)
        #expect(again.asked?.id == .employerType)
        #expect(again.answer(for: .degree) == session.answer(for: .degree))
    }

    @Test("A year after this year, kept by a clock that ran ahead, is dropped and asked again")
    func yearChecked() throws {
        let session = try halfway()
        var answers = session.answers
        answers[.earlierJob(1, .from)] = .text("2031")
        let again = CoachSession(script: session.script, answers: answers, skipped: session.skipped, thisYear: thisYear)
        #expect(again.answer(for: .earlierJob(1, .from)) == nil)
        #expect(again.asked?.id == .earlierJob(1, .from))
    }

    @Test("An answer a changed answer hid is dropped on resume, while a live session keeps it until it finishes")
    func hiddenAnswerDropped() throws {
        var live = CoachSession(CoachFixtures.maintenance)
        try live.walk(until: .degree) { question in
            switch question.id {
            case .stillThere: .no
            case .endYear: .text("2019")
            default: ResultTests.maintenanceAnswers[question.id] ?? plainReply(question)
            }
        }
        try live.handle(.edit(.stillThere), thisYear: thisYear)
        try live.answer(.yes)
        #expect(live.answer(for: .endYear) == .text("2019"), "the end year is hidden, not lost")
        var again = resumed(live)
        #expect(again.answer(for: .endYear) == nil, "only the answers on the path are resumed")
        #expect(again.asked?.id == .degree)
        // Ci lavori ancora back to No: the live session shows its end year again, the resumed one asks it
        try live.handle(.edit(.stillThere), thisYear: thisYear)
        try live.answer(.no)
        try again.handle(.edit(.stillThere), thisYear: thisYear)
        try again.answer(.no)
        #expect(live.asked?.id == .degree)
        #expect(again.asked?.id == .endYear)
    }

    @Test("A saved answer longer than one text of the CV is dropped and asked again")
    func limitsChecked() throws {
        let session = try halfway()
        var answers = session.answers
        answers[.name] = .text(String(repeating: "a", count: AnswerLimits.maxCharacters + 1))
        let again = CoachSession(script: session.script, answers: answers, skipped: session.skipped, thisYear: thisYear)
        #expect(again.answer(for: .name) == nil)
        #expect(again.asked?.id == .name)
        #expect(again.answer(for: .employer) == session.answer(for: .employer))
    }

    @Test("A trade no longer bundled resumes as no trade, with every answer its questions still take")
    func tradeNoLongerBundled() throws {
        let session = try halfway()
        let again = resumed(session, over: Script.withoutForm(searchedFor: "", languages: CoachFixtures.languages))
        #expect(again.script.form == nil)
        for id in [QuestionID.name, .years, .employer, .jobCity, .earlierJobs, .earlierJob(1, .role)] {
            #expect(again.answer(for: id) == session.answer(for: id), "\(id)")
        }
        #expect(again.skipped == [.startYear])
        // The trade's own questions are gone, and the role picked among the trade's names is asked again in words
        #expect(again.answer(for: .flag("plc")) == nil)
        #expect(again.answer(for: .roleForm) == nil)
        #expect(again.asked?.id == .roleForm)
    }

    @Test("An empty session resumes at the first question")
    func nothingKept() {
        let again = CoachSession(
            script: Script(form: CoachFixtures.cook, languages: CoachFixtures.languages),
            answers: [:], skipped: [], thisYear: thisYear)
        #expect(again == CoachSession(CoachFixtures.cook))
        #expect(again.asked?.id == .name)
    }
}
