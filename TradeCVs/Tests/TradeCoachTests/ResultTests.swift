import Testing
import TradeCVs
import TradeCoach

/// What comes out at the end: the trade's answers for the filler, and the person's own facts.
@Suite("The result of the coach")
struct ResultTests {
    /// A maintenance technician's answers, as a person could give them.
    static let maintenanceAnswers: [QuestionID: Answer] = [
        .name: .text("Anna Rossi"),
        .roleForm: .choice(.roleName(.feminine)),
        .years: .text("12"),
        .employer: .text("Ospedale Maggiore"),
        .jobCity: .text("Parma"),
        .startYear: .text("2016"),
        .stillThere: .yes,
        .jobTasks: .text("Controllo gli impianti di notte\ne riparo le pompe"),
        .jobTools: .text("Multimetro, chiavi dinamometriche"),
        .jobResult: .text("Ho rimesso in funzione la caldaia in un'ora"),
        .employerType: .choice(.employerType("hospital")),
        .role("on-call"): .yes,
        .flag("driving-licence"): .yes,
        .flag("plc"): .no,
        .flag("work-at-height"): .yes,
        .earlierJobs: .yes,
        .earlierJob(1, .role): .text("Elettricista"),
        .earlierJob(1, .company): .text("Impianti Bassi"),
        .earlierJob(1, .city): .text("Reggio Emilia"),
        .earlierJob(1, .from): .text("2010"),
        .earlierJob(1, .to): .text("2015"),
        .earlierJob(1, .tasks): .text("Tiravo cavi nei cantieri"),
        .anotherJob(1): .yes,
        .earlierJob(2, .role): .text("Apprendista"),
        .anotherJob(2): .no,
        .degree: .text("Diploma di perito elettrotecnico"),
        .school: .text("ITIS Da Vinci"),
        .studyYear: .text("2009"),
        .languages: .picks([.option(.language("it"), label: "Italiano"), .ownWords("Rumeno")]),
        .languageLevel(.code("it")): .choice(.level(.native)),
        .qualities: .picks([.option(.quality("precision"), label: "Precisione"), .ownWords("Pazienza")]),
        .goals: .text("Un posto da manutentrice in un ospedale vicino a Parma"),
        .phone: .text("+39 333 1234567"),
        .email: .text("anna.rossi@example.com"),
        .homeCity: .text("Parma"),
    ]

    func finished(_ form: TradeCV?, _ answers: [QuestionID: Answer]) throws -> CoachResult {
        var session = CoachSession(form)
        try session.walk { answers[$0.id] }
        return try #require(session.result)
    }

    @Test("What the person wrote is left out when an option beside it says the same in the CV's words")
    func repeatedInTheCVsWords() throws {
        var session = CoachSession(nil)
        while let question = session.asked {
            let event: CoachSession.Event = switch question.id {
            case .qualities:
                .answer(.picks([
                    .option(.quality("precision"), label: "Precisione"), .ownWords("précision"), .ownWords("Pazienza"),
                ]))
            default: .skip
            }
            try session.handle(event, thisYear: thisYear)
        }
        guard case .finished(let result) = session.state else { Issue.record("not finished"); return }

        #expect(result.answers.qualities == ["Precisione", "précision", "Pazienza"])
        #expect(result.worded { _ in "Precision" }.answers.qualities == ["Precision", "Pazienza"])
        #expect(result.worded { _ in nil } == result)
    }

    @Test("The trade's answers hold the trade, gender, band, slots, flags, roles, employer type, goals and qualities")
    func tradeAnswers() throws {
        let result = try finished(CoachFixtures.maintenance, Self.maintenanceAnswers)
        #expect(result.answers == TradeAnswers(
            trade: "maintenance-technician", gender: .feminine, band: .senior,
            slots: ["name": "Anna Rossi", "years": "12", "employer": "Ospedale Maggiore"],
            flags: ["driving-licence", "work-at-height"], roles: ["on-call"], employerTypes: ["hospital"],
            goals: ["Un posto da manutentrice in un ospedale vicino a Parma"], qualities: ["Precisione", "Pazienza"]))
    }

    @Test("The person's facts hold the name, the role, the jobs latest first, the studies, the languages and contacts")
    func personFacts() throws {
        let result = try finished(CoachFixtures.maintenance, Self.maintenanceAnswers)
        #expect(result.facts == PersonFacts(
            name: "Anna Rossi", role: "Manutentrice elettromeccanica",
            latestJob: Job(role: "Manutentrice elettromeccanica", company: "Ospedale Maggiore", city: "Parma",
                           start: 2016, end: .current,
                           work: ["Controllo gli impianti di notte\ne riparo le pompe",
                                  "Multimetro, chiavi dinamometriche",
                                  "Ho rimesso in funzione la caldaia in un'ora"]),
            earlierJobs: [
                Job(role: "Elettricista", company: "Impianti Bassi", city: "Reggio Emilia", start: 2010,
                    end: .year(2015), work: ["Tiravo cavi nei cantieri"]),
                Job(role: "Apprendista", company: nil, city: nil, start: nil, end: .unknown, work: []),
            ],
            studies: [Study(degree: "Diploma di perito elettrotecnico", school: "ITIS Da Vinci", year: 2009)],
            languages: [SpokenLanguage(name: "Italiano", level: .native), SpokenLanguage(name: "Rumeno", level: nil)],
            contacts: Contacts(phone: "+39 333 1234567", email: "anna.rossi@example.com", city: "Parma")))
    }

    @Test("Answers keep their words, without the spaces around them")
    func wordsKept() throws {
        var answers = Self.maintenanceAnswers
        answers[.employer] = .text("  Ospedale  Maggiore \n")
        let result = try finished(CoachFixtures.maintenance, answers)
        #expect(result.facts.jobs.first?.company == "Ospedale  Maggiore")
        #expect(result.answers.slots["employer"] == "Ospedale  Maggiore")
    }

    @Test("The role reads as the name picked: masculine, feminine, or the shown name of a one-name trade")
    func roleText() throws {
        var masculine = Self.maintenanceAnswers
        masculine[.roleForm] = .choice(.roleName(.masculine))
        let man = try finished(CoachFixtures.maintenance, masculine)
        #expect(man.facts.role == "Manutentore elettromeccanico")
        #expect(man.answers.gender == .masculine)
        let electrician = try finished(CoachFixtures.electrician, [.roleForm: .choice(.roleName(.shown))])
        #expect(electrician.facts.role == "Elettricista")
        #expect(electrician.answers.gender == nil)
    }

    @Test("The role in own words is the person's words, and the gender is the one they gave")
    func ownWordsRole() throws {
        var answers = Self.maintenanceAnswers
        answers[.roleForm] = .ownWords("Tecnica di cabina elettrica")
        answers[.gender] = .choice(.gender(.feminine))
        let result = try finished(CoachFixtures.maintenance, answers)
        #expect(result.facts.role == "Tecnica di cabina elettrica")
        #expect(result.facts.jobs.first?.role == "Tecnica di cabina elettrica")
        #expect(result.answers.gender == .feminine)
    }

    @Test("A gender hidden by a change of the role is not in the result: the one name of the trade sets none")
    func hiddenGenderNotRead() throws {
        var session = CoachSession(CoachFixtures.gilder)
        try session.reach(.roleForm, answering: .ownWords("Doratrice su legno"))
        try session.reach(.gender, answering: .choice(.gender(.feminine)))
        try session.walk()
        try session.handle(.edit(.roleForm), thisYear: thisYear)
        try session.answer(.choice(.roleName(.shown)))
        let result = try #require(session.result)
        #expect(session.answer(for: .gender) == .choice(.gender(.feminine)), "kept, hidden, until the coach finishes")
        #expect(result.answers.gender == nil)
        #expect(result.facts.role == "Doratore/doratrice")
    }

    @Test("Another place gives no employer type")
    func anotherPlace() throws {
        let result = try finished(CoachFixtures.cook, [.employerType: .choice(.anotherPlace)])
        #expect(result.answers.employerTypes.isEmpty)
    }

    @Test("A job left with an end year ends then; with the end skipped its end is unknown, never invented")
    func jobEnd() throws {
        let ended = try finished(CoachFixtures.cook, [.startYear: .text("2015"), .stillThere: .no, .endYear: .text("2019")])
        #expect(ended.facts.jobs.first?.end == .year(2019))
        let unknown = try finished(CoachFixtures.cook, [.startYear: .text("2015"), .stillThere: .no])
        #expect(unknown.facts.jobs.first?.end == .unknown)
    }

    @Test("With no trade the answers name none, so no trade's form fills them, and the role is the person's words")
    func noTrade() throws {
        let result = try finished(nil, [.roleForm: .text("Pizzaiolo"), .years: .text("4"), .employer: .text("Da Mario")])
        #expect(result.answers.trade.isEmpty)
        #expect(result.answers.band == .experienced)
        #expect(result.answers.slots == ["years": "4", "employer": "Da Mario"])
        #expect(result.facts.role == "Pizzaiolo")
        #expect(result.facts.jobs.first?.company == "Da Mario")
    }

    // MARK: The band (5.2)

    @Test("The band: junior up to 2 years, experienced from 3 to 9, senior from 10")
    func bandEdges() {
        #expect(Seniority.band(forYears: 0) == .junior)
        #expect(Seniority.band(forYears: 2) == .junior)
        #expect(Seniority.band(forYears: 3) == .experienced)
        #expect(Seniority.band(forYears: 9) == .experienced)
        #expect(Seniority.band(forYears: 10) == .senior)
        #expect(Seniority.band(forYears: 60) == .senior)
    }

    @Test("The years answered give the band of the trade's answers, at the edges 2/3 and 9/10")
    func bandFromTheAnswer() throws {
        for (years, band) in [("2", Band.junior), ("3", .experienced), ("9", .experienced), ("10", .senior)] {
            let result = try finished(CoachFixtures.cook, [.years: .text(years)])
            #expect(result.answers.band == band, "\(years) years")
            #expect(result.answers.slots["years"] == years)
        }
    }
}
