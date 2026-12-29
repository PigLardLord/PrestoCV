import Testing
import TradeCVs
import TradeCoach

/// The questions hold no words: each question and option names the key of its text in the app's catalog (R13; coach
/// analysis 3), and a token's key is made from the token's name.
@Suite("The catalog keys of the questions")
struct CatalogKeyTests {
    func question(_ id: QuestionID, kind: QuestionKind = .yesNo) -> Question {
        Question(id: id, kind: kind, askedWhen: .always)
    }

    @Test("A role, a flag and a slot of the trade are keyed by their token")
    func tokenKeys() {
        #expect(CatalogKey.question(question(.flag("driving-licence"))) == "coach.flag.driving-licence")
        #expect(CatalogKey.question(question(.role("on-call"))) == "coach.role.on-call")
        #expect(CatalogKey.question(question(.slot("machines"), kind: .open)) == "coach.slot.machines")
    }

    @Test("A token shared by two trades has one key")
    func sharedToken() throws {
        let cook = try #require(try CoachSession(CoachFixtures.cook).askedAfterWalk(to: .flag("driving-licence")))
        let maintenance = try #require(try CoachSession(CoachFixtures.maintenance).askedAfterWalk(to: .flag("driving-licence")))
        #expect(CatalogKey.question(cook) == CatalogKey.question(maintenance))
    }

    @Test("The generic questions are keyed by their id; every earlier job shares the keys of its fields")
    func genericKeys() {
        #expect(CatalogKey.question(question(.name, kind: .open)) == "coach.question.name")
        #expect(CatalogKey.question(question(.stillThere)) == "coach.question.stillThere")
        #expect(CatalogKey.question(question(.homeCity, kind: .open)) == "coach.question.homeCity")
        #expect(CatalogKey.question(question(.earlierJob(1, .company), kind: .open)) == "coach.question.earlierJob.company")
        #expect(CatalogKey.question(question(.earlierJob(3, .company), kind: .open)) == "coach.question.earlierJob.company")
        #expect(CatalogKey.question(question(.anotherJob(2))) == "coach.question.anotherJob")
        #expect(CatalogKey.question(question(.languageLevel(.written("Rumeno")), kind: .open)) == "coach.question.languageLevel")
    }

    @Test("The role's question reads differently with a trade (how the role reads) and without one (what the job is)")
    func roleFormKeys() {
        let pick = QuestionKind.pick(options: [.roleName(.shown)], allowsOwn: true)
        #expect(CatalogKey.question(question(.roleForm, kind: pick)) == "coach.question.roleForm")
        #expect(CatalogKey.question(question(.roleForm, kind: .open)) == "coach.question.ownTrade")
        #expect(CatalogKey.question(question(.roleWithout, kind: pick)) == "coach.question.roleWithout")
        #expect(CatalogKey.question(question(.roleWithout, kind: .open)) == "coach.question.roleWithout")
    }

    @Test("Each option is keyed by its token; a trade's name is the form's own words and has no key")
    func optionKeys() {
        #expect(CatalogKey.option(.employerType("hospital")) == "coach.employer.hospital")
        #expect(CatalogKey.option(.anotherPlace) == "coach.option.anotherPlace")
        #expect(CatalogKey.option(.language("pt")) == "coach.language.pt")
        #expect(CatalogKey.option(.level(.b2)) == "coach.level.b2")
        #expect(CatalogKey.option(.quality("calm-in-emergencies")) == "coach.quality.calm-in-emergencies")
        #expect(CatalogKey.option(.gender(.feminine)) == "coach.gender.feminine")
        #expect(CatalogKey.option(.roleName(.masculine)) == nil)
    }

    @Test("Every question of a whole interview has a key of its own kind, under coach.")
    func everyQuestionKeyed() throws {
        var session = CoachSession(CoachFixtures.maintenance)
        var keys: [String] = []
        try session.walk { question in
            keys.append(CatalogKey.question(question))
            return question.id == .earlierJobs ? .yes : plainReply(question)
        }
        #expect(keys.allSatisfy { $0.hasPrefix("coach.") && !$0.contains(" ") })
        #expect(Set(keys).count == keys.count, "no two questions of one interview share a key")
    }
}
