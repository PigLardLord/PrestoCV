import Testing
import TradeCVs
import TradeCoach

/// What "Salta" does (coach analysis 2.4).
@Suite("Skipping a question")
struct SkipTests {
    @Test("Skipping the employer still asks the town and the start year")
    func skippedEmployerKeepsItsFollowers() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.walk(until: .employer)
        try session.skip()
        #expect(session.asked?.id == .jobCity)
        try session.answer(.text("Bologna"))
        #expect(session.asked?.id == .startYear)
    }

    @Test("A skipped Ci lavori ancora counts as No: the end year is asked, and the job is not current")
    func skippedStillThere() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.walk(until: .stillThere)
        try session.skip()
        #expect(session.asked?.id == .endYear)
        try session.skip()
        try session.walk()
        let job = try #require(session.result?.facts.jobs.first)
        #expect(job.end == .unknown)
    }

    @Test("A skipped Hai fatto altri lavori prima counts as No: no empty block opens")
    func skippedEarlierJobs() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.walk(until: .earlierJobs)
        try session.skip()
        #expect(session.asked?.id == .degree)
    }

    @Test("A skipped Ancora un lavoro counts as No: the earlier jobs end there")
    func skippedAnotherJob() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.reach(.earlierJobs, answering: .yes)
        try session.walk(until: .anotherJob(1))
        try session.skip()
        #expect(session.asked?.id == .degree)
        try session.walk()
        #expect(session.result?.facts.jobs.count == 2)
    }

    @Test("Skipping every question of the latest job leaves no latest job: an earlier job never stands in for it")
    func skippedLatestJob() throws {
        let latestJob: Set<QuestionID> = [
            .roleForm, .employer, .jobCity, .startYear, .stillThere, .endYear, .jobTasks, .jobTools, .jobResult,
        ]
        var session = CoachSession(CoachFixtures.cook)
        try session.walk { question in
            if latestJob.contains(question.id) { return nil }
            return question.id == .earlierJobs ? .yes : plainReply(question)
        }
        let facts = try #require(session.result?.facts)
        #expect(facts.latestJob == nil)
        #expect(facts.earlierJobs.count == 1)
        #expect(facts.jobs == facts.earlierJobs)
    }

    @Test("Skipping the years leaves no band, so no summary is proposed")
    func skippedYears() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.walk { $0.id == .years ? nil : plainReply($0) }
        let answers = try #require(session.result?.answers)
        #expect(answers.band == nil)
        #expect(answers.slots["years"] == nil)
    }

    @Test("Skipping a trade's yes or no gives No for that flag or role")
    func skippedFlagsAndRoles() throws {
        var session = CoachSession(CoachFixtures.maintenance)
        try session.walk { question in
            switch question.id {
            case .flag("plc"), .role("on-call"): nil
            case .flag, .role: .yes
            default: plainReply(question)
            }
        }
        let answers = try #require(session.result?.answers)
        #expect(answers.flags == ["driving-licence", "work-at-height"])
        #expect(answers.roles.isEmpty)
    }

    @Test("Skipping the role's form leaves no role and no gender, and does not ask the gender")
    func skippedRoleForm() throws {
        var session = CoachSession(CoachFixtures.cook)
        let asked = try session.walk { $0.id == .roleForm ? nil : plainReply($0) }
        let result = try #require(session.result)
        #expect(!asked.contains(.gender))
        #expect(result.answers.gender == nil)
        #expect(result.facts.role == nil)
        #expect(result.facts.jobs.first?.role == nil)
    }

    @Test("A skipped slot answer is left out of the slots: nothing is invented")
    func skippedSlot() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.walk { $0.id == .employer || $0.id == .name ? nil : plainReply($0) }
        let result = try #require(session.result)
        #expect(result.answers.slots["employer"] == nil)
        #expect(result.answers.slots["name"] == nil)
        #expect(result.facts.name == nil)
        #expect(result.facts.jobs.first?.company == nil)
    }

    @Test("Skipping every question leaves every piece empty and finishes")
    func skipEverything() throws {
        var session = CoachSession(CoachFixtures.maintenance)
        let asked = try session.walk { _ in nil }
        let result = try #require(session.result)
        #expect(asked.count == 26, "the end year is asked after a skipped Ci lavori ancora, and no language level")
        #expect(result.answers == TradeAnswers(
            trade: "maintenance-technician", gender: nil, band: nil, slots: [:], flags: [], roles: [], employerTypes: [],
            goals: [], qualities: []))
        #expect(result.facts == PersonFacts(
            name: nil, role: nil, latestJob: nil, earlierJobs: [], studies: [], languages: [],
            contacts: Contacts(phone: nil, email: nil, city: nil)))
    }

    @Test("An empty send counts as skipped, whatever the kind of question")
    func emptySendSkips() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.answer(.text("   "))
        #expect(session.asked?.id == .roleForm)
        try session.answer(.ownWords(""))
        #expect(session.asked?.id == .years)
        try session.walk(until: .languages)
        try session.answer(.picks([]))
        #expect(session.asked?.id == .qualities)
        #expect(session.history.first?.outcome == .skipped)
        #expect(session.history.first?.question.id == .name)
    }
}
