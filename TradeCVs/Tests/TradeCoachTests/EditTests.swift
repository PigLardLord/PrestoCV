import Testing
import TradeCVs
import TradeCoach

/// Changing an earlier answer, and the path worked out again from the answers (coach analysis 2.5).
@Suite("Changing an earlier answer")
struct EditTests {
    @Test("Tapping an answer opens its question again, filled in with the answer")
    func editOpensTheQuestion() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.reach(.employer, answering: .text("Trattoria da Gino"))
        try session.handle(.edit(.employer), thisYear: thisYear)
        guard case .editing(let question) = session.state else {
            Issue.record("the session edits the employer, not \(session.state)")
            return
        }
        #expect(question.id == .employer)
        #expect(session.prefill(for: .employer) == .text("Trattoria da Gino"))
    }

    @Test("A new answer replaces the old one and keeps the others")
    func newAnswerKeepsTheOthers() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.reach(.employer, answering: .text("Trattoria da Gino"))
        try session.answer(.text("Bologna"))
        try session.handle(.edit(.employer), thisYear: thisYear)
        try session.answer(.text("Osteria del Sole"))
        #expect(session.answer(for: .employer) == .text("Osteria del Sole"))
        #expect(session.answer(for: .jobCity) == .text("Bologna"))
    }

    @Test("After a change the coach goes on from the first unanswered question, not from where the person was")
    func goesOnFromTheFirstOpenQuestion() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.walk(until: .stillThere)
        try session.answer(.no)
        #expect(session.asked?.id == .endYear)
        try session.skip()
        try session.walk(until: .degree)
        try session.handle(.edit(.stillThere), thisYear: thisYear)
        try session.answer(.yes)
        #expect(session.asked?.id == .degree)
        try session.handle(.edit(.startYear), thisYear: thisYear)
        try session.answer(.text("2010"))
        #expect(session.asked?.id == .degree)
    }

    @Test("Annulla leaves the answer as it was and goes back to the question asked before")
    func cancelEdit() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.reach(.name, answering: .text("Anna Rossi"))
        let before = session
        try session.handle(.edit(.name), thisYear: thisYear)
        try session.handle(.cancelEdit, thisYear: thisYear)
        #expect(session == before)
        #expect(session.asked?.id == .roleForm)
    }

    @Test("Clearing an answer while changing it counts as skipped, by an empty send or by Salta")
    func clearing() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.reach(.name, answering: .text("Anna Rossi"))
        try session.reach(.years, answering: .text("8"))
        try session.handle(.edit(.name), thisYear: thisYear)
        try session.answer(.text(""))
        try session.handle(.edit(.years), thisYear: thisYear)
        try session.skip()
        #expect(session.answer(for: .name) == nil)
        #expect(session.answer(for: .years) == nil)
        #expect(session.history.prefix(3).map(\.outcome) == [.skipped, .answered(.choice(.roleName(.masculine))), .skipped])
    }

    @Test("A skipped question can be answered later by tapping it")
    func editASkippedQuestion() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.skip()
        try session.handle(.edit(.name), thisYear: thisYear)
        try session.answer(.text("Anna Rossi"))
        #expect(session.answer(for: .name) == .text("Anna Rossi"))
        #expect(session.asked?.id == .roleForm)
    }

    @Test("Only a question on the path that was answered or skipped can be changed")
    func editRefusals() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.walk(until: .stillThere)
        try session.answer(.yes)
        #expect(throws: SessionRefusal.notOnPath(.endYear)) { try session.handle(.edit(.endYear), thisYear: thisYear) }
        #expect(throws: SessionRefusal.notAnswered(.degree)) { try session.handle(.edit(.degree), thisYear: thisYear) }
        #expect(throws: SessionRefusal.notAnswered(.employerType)) {
            try session.handle(.edit(.employerType), thisYear: thisYear)
        }
        #expect(throws: SessionRefusal.notEditing) { try session.handle(.cancelEdit, thisYear: thisYear) }
    }

    // MARK: The path follows the answers

    @Test("No, then Yes again to earlier jobs: the job's answers stay hidden, then come back")
    func earlierJobComesBack() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.reach(.earlierJobs, answering: .yes)
        try session.answer(.text("Aiuto cuoco"))
        try session.answer(.text("Hotel Miramare"))
        try session.walk(until: .degree)
        let withJob = try #require(session.progress)
        try session.handle(.edit(.earlierJobs), thisYear: thisYear)
        try session.answer(.no)
        let withoutJob = try #require(session.progress)
        #expect(withoutJob.total == withJob.total - 8, "seven fields and Ancora un lavoro leave the path")
        #expect(session.answer(for: .earlierJob(1, .company)) == .text("Hotel Miramare"), "hidden, not dropped")
        try session.handle(.edit(.earlierJobs), thisYear: thisYear)
        try session.answer(.yes)
        #expect(session.progress?.total == withJob.total)
        #expect(session.asked?.id == .degree, "the job's answers are back, so nothing new is asked")
        try session.walk()
        let jobs = try #require(session.result?.facts.jobs)
        #expect(jobs.count == 2)
        #expect(jobs.last?.company == "Hotel Miramare")
    }

    @Test("Hidden answers are dropped only when the coach finishes")
    func hiddenAnswersDroppedAtFinish() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.reach(.earlierJobs, answering: .yes)
        try session.answer(.text("Aiuto cuoco"))
        try session.walk(until: .degree)
        try session.handle(.edit(.earlierJobs), thisYear: thisYear)
        try session.answer(.no)
        try session.walk()
        #expect(session.answer(for: .earlierJob(1, .role)) == .text("Aiuto cuoco"))
        #expect(session.result?.facts.jobs.count == 1)
        try session.handle(.finish, thisYear: thisYear)
        #expect(session.answer(for: .earlierJob(1, .role)) == nil)
        #expect(session.answer(for: .earlierJobs) == .no)
        #expect(session.result?.facts.jobs.count == 1)
    }

    @Test("The role in own words asks the gender; a picked name hides that answer, own words bring it back")
    func genderComesBack() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.reach(.roleForm, answering: .ownWords("Capo partita"))
        try session.walk(until: .gender)
        try session.answer(.choice(.gender(.feminine)))
        try session.walk()
        #expect(session.result?.answers.gender == .feminine)
        try session.handle(.edit(.roleForm), thisYear: thisYear)
        try session.answer(.choice(.roleName(.masculine)))
        #expect(session.result?.answers.gender == .masculine)
        #expect(session.result?.facts.role == "Cuoco")
        try session.handle(.edit(.roleForm), thisYear: thisYear)
        try session.answer(.ownWords("Capo partita"))
        #expect(session.result?.answers.gender == .feminine)
        #expect(session.result?.facts.role == "Capo partita")
    }

    @Test("A language taken off hides its level, which comes back with the language")
    func languageLevelComesBack() throws {
        var session = CoachSession(CoachFixtures.cook)
        let both: Answer = .picks([.option(.language("it"), label: "Italiano"), .option(.language("en"), label: "Inglese")])
        try session.reach(.languages, answering: both)
        try session.answer(.choice(.level(.native)))
        try session.answer(.choice(.level(.b1)))
        try session.walk()
        try session.handle(.edit(.languages), thisYear: thisYear)
        try session.answer(.picks([.option(.language("it"), label: "Italiano")]))
        #expect(session.result?.facts.languages == [SpokenLanguage(name: "Italiano", level: .native)])
        try session.handle(.edit(.languages), thisYear: thisYear)
        try session.answer(both)
        #expect(session.result?.facts.languages == [
            SpokenLanguage(name: "Italiano", level: .native), SpokenLanguage(name: "Inglese", level: .b1),
        ])
    }

    @Test("A start year moved after the end year asks the end year again, filled in with the old one")
    func startAfterEnd() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.reach(.startYear, answering: .text("2015"))
        try session.reach(.endYear, answering: .text("2018"))
        try session.walk(until: .degree)
        try session.handle(.edit(.startYear), thisYear: thisYear)
        try session.answer(.text("2020"))
        #expect(session.asked?.id == .endYear)
        #expect(session.prefill(for: .endYear) == .text("2018"))
        #expect(throws: SessionRefusal.invalid(.endBeforeStart)) { try session.answer(.text("2019")) }
        try session.answer(.text("2022"))
        #expect(session.asked?.id == .degree)
    }

    @Test("Position and total follow the path as the answers change it")
    func positionAndTotal() throws {
        var session = CoachSession(CoachFixtures.cook)
        #expect(session.progress?.position == 1)
        #expect(session.progress?.total == 24, "before any gate, only the questions known to come are counted")
        try session.walk(until: .stillThere)
        #expect(session.progress?.position == 7)
        try session.answer(.no)
        #expect(session.progress?.position == 8)
        #expect(session.progress?.total == 25, "the end year joins the path")
        try session.walk(until: .earlierJobs)
        try session.answer(.yes)
        #expect(session.progress?.position == 17)
        #expect(session.progress?.total == 33, "an earlier job adds eight questions")
        try session.walk(until: .languages)
        try session.answer(.picks([.option(.language("it"), label: "Italiano"), .ownWords("Rumeno")]))
        #expect(session.progress?.total == 35, "each language adds its level")
    }
}
