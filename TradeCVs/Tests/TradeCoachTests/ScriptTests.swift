import Testing
import TradeCVs
import TradeCoach

/// The questions and their order (coach analysis 2.2, 2.8).
@Suite("The coach's questions and their order")
struct ScriptTests {
    /// The questions every script asks before the trade's own, for one job still held.
    static let head: [QuestionID] = [
        .name, .roleForm, .years, .employer, .jobCity, .startYear, .stillThere, .jobTasks, .jobTools, .jobResult,
    ]
    /// The questions every script asks after the trade's own, with no earlier job and one language.
    static let tail: [QuestionID] = [
        .earlierJobs, .degree, .school, .studyYear, .languages, .languageLevel(.code("it")), .qualities, .goals,
        .phone, .email, .homeCity,
    ]

    /// Still in the job, so no end year; the first option of every pick.
    func stillThere(_ question: Question) -> Answer? {
        question.id == .stillThere ? .yes : plainReply(question)
    }

    @Test("The maintenance technician is asked the generic questions, then its employer type, role and flags, in order")
    func maintenanceOrder() throws {
        var session = CoachSession(CoachFixtures.maintenance)
        let asked = try session.walk(stillThere)
        let trade: [QuestionID] = [
            .employerType, .role("on-call"), .flag("driving-licence"), .flag("plc"), .flag("work-at-height"),
        ]
        #expect(asked == Self.head + trade + Self.tail)
    }

    @Test("The cook is asked its own employer type, role and flags, in the order of its vocabulary")
    func cookOrder() throws {
        var session = CoachSession(CoachFixtures.cook)
        let asked = try session.walk(stillThere)
        let trade: [QuestionID] = [.employerType, .role("team-lead"), .flag("driving-licence"), .flag("haccp")]
        #expect(asked == Self.head + trade + Self.tail)
    }

    @Test("For one job still held, no earlier job and one language, maintenance asks 26 questions and the cook 25")
    func counts() throws {
        var maintenance = CoachSession(CoachFixtures.maintenance)
        var cook = CoachSession(CoachFixtures.cook)
        #expect(try maintenance.walk(stillThere).count == 26)
        #expect(try cook.walk(stillThere).count == 25)
    }

    @Test("With no trade (Il mio mestiere non c'è) the same questions come, without the trade's own")
    func noFormOrder() throws {
        var session = CoachSession(nil)
        let asked = try session.walk(stillThere)
        #expect(asked == Self.head + Self.tail)
    }

    @Test("A trade with no employer types, roles or flags of its own skips straight to the earlier jobs")
    func tradeWithFewTokens() throws {
        var session = CoachSession(CoachFixtures.electrician)
        let asked = try session.walk(stillThere)
        #expect(asked == Self.head + [.flag("driving-licence")] + Self.tail)
    }

    // MARK: A trade of the phrase bank

    /// A trade of the bank that needs a qualification, names another, and has one the coach cannot ask.
    static let nurse = TradeEntry(
        trade: "nurse",
        names: TradeNames(
            shown: "Infermiere/a", gendered: GenderedName(masculine: "Infermiere", feminine: "Infermiera"), aliases: []),
        needs: ["nursing-degree"], qualifications: ["bls-d", "nursing-degree", "bell-tower-access"])

    @Test("A trade of the bank is asked its qualifications after the role, those it needs first, and no gender")
    func bankTradeOrder() throws {
        let script = Script(trade: Self.nurse, languages: CoachFixtures.languages)
        var session = CoachSession(script: script)
        let asked = try session.walk { $0.id == .roleForm ? .ownWords("Caposala") : stillThere($0) }
        let qualifications: [QuestionID] = [.flag("nursing-degree"), .flag("bls-d")]
        #expect(asked == Array(Self.head.prefix(2)) + qualifications + Self.head.dropFirst(2) + Self.tail)
        #expect(script.unasked == ["flag bell-tower-access"])
    }

    @Test("The result of a trade of the bank names the trade, the name picked, its gender and the qualifications held")
    func bankTradeResult() throws {
        var session = CoachSession(script: Script(trade: Self.nurse, languages: CoachFixtures.languages))
        try session.walk { question in
            switch question.id {
            case .roleForm: .choice(.roleName(.feminine))
            case .flag("nursing-degree"): .yes
            default: plainReply(question)
            }
        }
        let result = try #require(session.result)
        #expect(result.answers.trade == "nurse")
        #expect(result.answers.gender == .feminine)
        #expect(result.answers.flags == ["nursing-degree"])
        #expect(result.facts.role == "Infermiera")
    }

    @Test("The languages offered are those given, each once and without its region, a new one like the others")
    func languagesOffered() {
        #expect(Script.languages(["de", "pt", "pt-PT", "tlh"], first: "pt-PT") == ["pt", "de", "tlh"])
        #expect(Script.languages(["de", "en"], first: "tlh") == ["tlh", "de", "en"])
    }

    @Test("A trade of the bank with one name for both offers its shown name, and the language given comes first")
    func bankTradeOfOneName() throws {
        let florist = TradeEntry(trade: "o.florist", names: TradeNames(shown: "Fleuriste", aliases: []))
        let codes = Script.languages(CoachFixtures.languages, first: "fr")
        #expect(codes == ["fr", "it", "de", "en", "es", "pt"])
        let script = Script(trade: florist, languages: codes)
        let role = try #require(try CoachSession(script: script).askedAfterWalk(to: .roleForm))
        #expect(role.kind == .pick(options: [.roleName(.shown)], allowsOwn: true))
        let languages = try #require(try CoachSession(script: script).askedAfterWalk(to: .languages))
        #expect(languages.kind == .multiPick(options: codes.map(Choice.language), max: nil, allowsOwn: true))
        #expect(CoachSession(script: script).prefill(for: .roleForm) == nil)
    }

    // MARK: Without a qualification the trade needs

    /// The nurse with a close trade, whose name is one for both and which has a qualification of its own.
    static let nurseWithClose = TradeEntry(
        trade: "nurse", names: nurse.names, needs: ["nursing-degree"], qualifications: ["bls-d"],
        close: CloseTrade(
            names: TradeNames(
                shown: "Assistente familiare",
                gendered: GenderedName(masculine: "Assistente familiare", feminine: "Assistente familiare"), aliases: []),
            qualifications: ["bls-d", "driving-licence"]))

    /// A session of the trade walked to the end: "Infermiera", `degree` for the qualification it needs, and `instead`
    /// (nil skips it) for the job named in its place.
    func walked(
        _ trade: TradeEntry, degree: Answer?, instead: Answer?
    ) throws -> (session: CoachSession, asked: [QuestionID]) {
        var session = CoachSession(script: Script(trade: trade, languages: CoachFixtures.languages))
        let asked = try session.walk { question in
            switch question.id {
            case .roleForm: .choice(.roleName(.feminine))
            case .flag("nursing-degree"): degree
            case .roleWithout: instead
            default: plainReply(question)
            }
        }
        return (session, asked)
    }

    @Test("Without the needed qualification, said or skipped, the job is asked again, then the close trade's own ones",
          arguments: [Answer.no, nil])
    func askedWithout(degree: Answer?) throws {
        let (session, asked) = try walked(
            Self.nurseWithClose, degree: degree, instead: .choice(.roleName(.shown)))
        #expect(asked.prefix(7) == [
            .name, .roleForm, .flag("nursing-degree"), .flag("bls-d"), .roleWithout, .flag("driving-licence"), .years,
        ])
        let question = try #require(session.history.first { $0.question.id == .roleWithout }?.question)
        #expect(question.kind == .pick(options: [.roleName(.shown)], allowsOwn: true), "one name for both is one option")
        #expect(session.script.names(for: .roleWithout)?.shown == "Assistente familiare")
        #expect(session.script.names(for: .roleForm)?.shown == "Infermiere/a")
        let result = try #require(session.result)
        #expect(result.facts.role == "Assistente familiare")
        #expect(result.answers.trade == "nurse", "the offer finds the close trade from the one picked")
        #expect(result.answers.gender == .feminine)
    }

    @Test("The CV prints the qualifications held in the words of the trade's files, and nothing for one with no name")
    func printedQualifications() throws {
        let trade = TradeEntry(
            trade: "nurse", names: Self.nurse.names, needs: ["nursing-degree"],
            qualifications: ["bls-d", "driving-licence"],
            qualificationNames: ["nursing-degree": "Laurea in infermieristica", "bls-d": "Attestato BLSD"])
        var session = CoachSession(script: Script(trade: trade, languages: CoachFixtures.languages))
        try session.walk { question in
            [.flag("nursing-degree"), .flag("driving-licence")].contains(question.id) ? .yes : plainReply(question)
        }
        let result = try #require(session.result)
        #expect(result.answers.flags == ["nursing-degree", "driving-licence"])
        #expect(result.facts.qualifications == ["Laurea in infermieristica"])
    }

    @Test("Skipped, the job named in its place leaves the role empty: never the trade the person may not do")
    func skippedInstead() throws {
        let (session, _) = try walked(Self.nurseWithClose, degree: .no, instead: nil)
        let result = try #require(session.result)
        #expect(result.facts.role == nil)
        #expect(result.facts.latestJob?.role == nil)
    }

    @Test("With no close trade the job is asked in the person's own words")
    func withoutCloseTrade() throws {
        let (session, asked) = try walked(Self.nurse, degree: .no, instead: .text("Assistente"))
        #expect(asked.contains(.roleWithout))
        #expect(session.result?.facts.role == "Assistente")
    }

    @Test("With the qualification the job is not asked again, nor when the role is already in the person's own words")
    func notAskedAgain() throws {
        let (session, asked) = try walked(Self.nurseWithClose, degree: .yes, instead: nil)
        #expect(!asked.contains(.roleWithout) && !asked.contains(.flag("driving-licence")))
        #expect(session.result?.facts.role == "Infermiera")
        var own = CoachSession(script: Script(trade: Self.nurseWithClose, languages: CoachFixtures.languages))
        #expect(try !own.walk { $0.id == .roleForm ? .ownWords("Volontaria") : plainReply($0) }.contains(.roleWithout))
        #expect(own.result?.facts.role == "Volontaria")
    }

    @Test("In their own words or with the role skipped, who lacks the qualification is asked the close trade's own ones",
          arguments: [Answer.ownWords("Volontaria"), nil])
    func closeTradeAskedWithoutAPick(role: Answer?) throws {
        var session = CoachSession(script: Script(trade: Self.nurseWithClose, languages: CoachFixtures.languages))
        let asked = try session.walk { $0.id == .roleForm ? role : plainReply($0) }
        #expect(asked.contains(.flag("driving-licence")) && !asked.contains(.roleWithout))
    }

    @Test("A close trade with no name to offer leaves the job to the person's words, and its qualifications are asked")
    func unnamedCloseTrade() throws {
        let trade = TradeEntry(
            trade: "nurse", names: Self.nurse.names, needs: ["nursing-degree"],
            close: CloseTrade(names: nil, qualifications: ["driving-licence"]))
        let (session, asked) = try walked(trade, degree: .no, instead: .text("Badante"))
        #expect(asked.contains(.flag("driving-licence")))
        #expect(session.history.first { $0.question.id == .roleWithout }?.question.kind == .open)
        #expect(session.result?.facts.role == "Badante")
    }

    @Test("Until the qualification is answered, the length of the interview counts no question of who lacks it")
    func lengthBeforeTheAnswer() throws {
        func total(_ session: CoachSession) throws -> Int {
            guard case .asking(_, _, let total) = session.state else { throw CancellationError() }
            return total
        }
        var session = CoachSession(script: Script(trade: Self.nurseWithClose, languages: CoachFixtures.languages))
        try session.walk(until: .flag("nursing-degree"))
        let before = try total(session)
        var holder = session
        try holder.answer(.yes)
        #expect(try total(holder) == before)
        try session.answer(.no)
        #expect(try total(session) == before + 2)
    }

    @Test("Changing the No to Yes brings the name picked back")
    func changedToYes() throws {
        var session = CoachSession(script: Script(trade: Self.nurseWithClose, languages: CoachFixtures.languages))
        try session.walk(until: .years) { question in
            question.id == .roleWithout ? .ownWords("Badante") : plainReply(question)
        }
        #expect(session.history.contains { $0.question.id == .roleWithout })
        try session.handle(.edit(.flag("nursing-degree")), thisYear: thisYear)
        try session.answer(.yes)
        #expect(!session.history.contains { $0.question.id == .roleWithout })
        try session.walk()
        #expect(session.result?.facts.role == "Infermiere")
    }

    // MARK: The role's form (2.2 #2) and the gender (#16)

    @Test("The role is offered in the trade's masculine and feminine names, or in the person's own words")
    func roleFormOfGenderedTrade() throws {
        let question = try #require(try CoachSession(CoachFixtures.maintenance).askedAfterWalk(to: .roleForm))
        #expect(question.kind == .pick(options: [.roleName(.masculine), .roleName(.feminine)], allowsOwn: true))
    }

    @Test("A trade with one name for both offers its shown name, or the person's own words")
    func roleFormOfOneNameTrade() throws {
        let question = try #require(try CoachSession(CoachFixtures.electrician).askedAfterWalk(to: .roleForm))
        #expect(question.kind == .pick(options: [.roleName(.shown)], allowsOwn: true))
    }

    @Test("With no trade the role is an open question, filled with what the search had typed")
    func roleFormWithoutTrade() throws {
        var session = CoachSession(script: .withoutForm(searchedFor: "pizzaiolo", languages: CoachFixtures.languages))
        try session.walk(until: .roleForm)
        let question = try #require(session.asked)
        #expect(question.id == .roleForm)
        #expect(question.kind == .open)
        #expect(session.prefill(for: .roleForm) == .text("pizzaiolo"))
    }

    @Test("A blank search gives no prefill to the open role question")
    func blankSearchNoPrefill() {
        let session = CoachSession(script: .withoutForm(searchedFor: "  ", languages: CoachFixtures.languages))
        #expect(session.prefill(for: .roleForm) == nil)
    }

    @Test("What the search had typed is cut to what one answer holds, between two characters",
          arguments: [("a", AnswerLimits.maxCharacters), ("👩‍🍳", AnswerLimits.maxBytes / 11)])
    func longSearchCut(character: String, kept: Int) throws {
        let text = String(repeating: character, count: AnswerLimits.maxCharacters + 1)
        var session = CoachSession(script: .withoutForm(searchedFor: "  " + text, languages: CoachFixtures.languages))
        #expect(session.script.searchedFor == String(repeating: character, count: kept))
        try session.walk(until: .roleForm)
        let start = try #require(session.prefill(for: .roleForm))
        try session.answer(start)
        #expect(session.answer(for: .roleForm) == start, "It can be sent as it is")
    }

    @Test("The gender is asked after the goals when the role is in the person's own words and the trade has gendered names")
    func genderAskedForOwnWords() throws {
        var session = CoachSession(CoachFixtures.cook)
        let asked = try session.walk { $0.id == .roleForm ? .ownWords("Capo partita") : stillThere($0) }
        let index = try #require(asked.firstIndex(of: .gender))
        #expect(asked[index - 1] == .goals)
        #expect(asked[index + 1] == .phone)
    }

    @Test("The gender is asked for own words when only a line of the trade has a masculine and a feminine wording")
    func genderAskedForGenderedLine() throws {
        var session = CoachSession(CoachFixtures.gilder)
        let asked = try session.walk { $0.id == .roleForm ? .ownWords("Restauratore") : stillThere($0) }
        #expect(asked.contains(.gender))
    }

    @Test("The gender is not asked when the person picked one of the trade's names")
    func genderNotAskedForPickedName() throws {
        var session = CoachSession(CoachFixtures.cook)
        let asked = try session.walk { $0.id == .roleForm ? .choice(.roleName(.feminine)) : stillThere($0) }
        #expect(!asked.contains(.gender))
    }

    @Test("The gender is not asked when the trade's name and lines have no gender, nor with no trade")
    func genderNotAskedWithoutGenderedWordings() throws {
        var electrician = CoachSession(CoachFixtures.electrician)
        var none = CoachSession(nil)
        let ownWords: (Question) -> Answer? = { $0.id == .roleForm ? .ownWords("Antennista") : stillThere($0) }
        #expect(try !electrician.walk(ownWords).contains(.gender))
        #expect(try !none.walk { $0.id == .roleForm ? .text("Antennista") : stillThere($0) }.contains(.gender))
    }

    @Test("The gender question offers the masculine and the feminine, and nothing written")
    func genderOptions() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.walk(until: .gender) { $0.id == .roleForm ? .ownWords("Capo partita") : stillThere($0) }
        let question = try #require(session.asked)
        #expect(question.kind == .pick(options: [.gender(.masculine), .gender(.feminine)], allowsOwn: false))
        #expect(question.askedWhen == .ownWords(.roleForm))
    }

    // MARK: The trade's vocabulary

    @Test("The employer types are the form's, in its order, plus another place, and nothing written")
    func employerTypeOptions() throws {
        let question = try #require(try CoachSession(CoachFixtures.cook).askedAfterWalk(to: .employerType))
        let options: [Choice] = [.employerType("canteen"), .employerType("restaurant"), .employerType("hotel"), .anotherPlace]
        #expect(question.kind == .pick(options: options, allowsOwn: false))
    }

    @Test("Each role and each flag of the trade is a yes or no question asked always")
    func rolesAndFlagsAreYesNo() throws {
        var session = CoachSession(CoachFixtures.maintenance)
        var seen: [Question] = []
        try session.walk { question in
            if case .role = question.id { seen.append(question) }
            if case .flag = question.id { seen.append(question) }
            return stillThere(question)
        }
        #expect(seen.count == 4)
        #expect(seen.allSatisfy { $0.kind == .yesNo && $0.askedWhen == .always })
    }

    @Test("A flag or a slot the coach has no metadata for is not asked, and the script names it")
    func unknownTokensNotAsked() throws {
        let script = Script(form: CoachFixtures.unknownTokens, languages: CoachFixtures.languages)
        var session = CoachSession(script: script)
        let asked = try session.walk(stillThere)
        #expect(!asked.contains(.flag("bell-tower-access")))
        #expect(!asked.contains(.slot("metal")))
        #expect(asked.contains(.flag("driving-licence")))
        #expect(script.unasked == ["flag bell-tower-access", "slot metal"])
    }

    @Test("A slot of the trade with metadata is asked after the flags, as text, a number or a year")
    func tradeSlotsAsked() throws {
        let kinds = TokenKinds(flags: TokenKinds.standard.flags, slots: ["metal": .text])
        var session = CoachSession(script: Script(
            form: CoachFixtures.unknownTokens, languages: CoachFixtures.languages, kinds: kinds))
        let asked = try session.walk(stillThere)
        let index = try #require(asked.firstIndex(of: .slot("metal")))
        #expect(asked[index - 1] == .flag("driving-licence"))
        #expect(asked[index + 1] == .earlierJobs)
        for (kind, expected) in [(SlotKind.text, QuestionKind.open), (.number, .number(0...999)), (.year, .year)] {
            let script = Script(
                form: CoachFixtures.unknownTokens, languages: CoachFixtures.languages,
                kinds: TokenKinds(flags: [:], slots: ["metal": kind]))
            let question = try #require(try CoachSession(script: script).askedAfterWalk(to: .slot("metal")))
            #expect(question.kind == expected)
        }
    }

    @Test("A legal qualification is told from a practice by metadata in code")
    func flagKinds() {
        #expect(TokenKinds.standard.flags["driving-licence"] == .legalQualification)
        #expect(TokenKinds.standard.flags["haccp"] == .legalQualification)
        #expect(TokenKinds.standard.flags["plc"] == .practice)
        #expect(TokenKinds.standard.flags["hybrid-electric"] == .practice)
        #expect(TokenKinds.standard.flags["work-at-height"] == .legalQualification)
    }

    @Test("The generic slots are answered by the generic questions: the name and employer as text, the years as a number")
    func genericSlots() {
        #expect(GenericSlot.name.kind == .text)
        #expect(GenericSlot.employer.kind == .text)
        #expect(GenericSlot.years.kind == .number)
    }

    // MARK: Kinds and conditions of the generic questions

    @Test("The years are a number from 0 to 60, the job's years are years, and the end year follows a No")
    func genericKinds() throws {
        var session = CoachSession(CoachFixtures.cook)
        var seen: [QuestionID: Question] = [:]
        try session.walk { question in
            seen[question.id] = question
            return plainReply(question)
        }
        #expect(seen[.name]?.kind == .open)
        #expect(seen[.years]?.kind == .number(0...60))
        #expect(seen[.startYear]?.kind == .year)
        #expect(seen[.stillThere]?.kind == .yesNo)
        #expect(seen[.endYear]?.kind == .year)
        #expect(seen[.endYear]?.askedWhen == .no(.stillThere))
        for id in [QuestionID.jobTasks, .jobTools, .jobResult] {
            #expect(seen[id]?.kind == .open && seen[id]?.askedWhen == .always, "\(id)")
        }
        #expect(seen[.studyYear]?.kind == .year)
        #expect(seen[.earlierJobs]?.kind == .yesNo)
        #expect(seen[.goals]?.kind == .open)
        #expect(seen[.phone]?.kind == .open)
    }

    @Test("Languages are picked from the app's languages, the trade's first, or written; each gets a level")
    func languageKinds() throws {
        var session = CoachSession(CoachFixtures.cook)
        try session.walk(until: .languages)
        let question = try #require(session.asked)
        let codes = ["it", "de", "en", "es", "fr", "pt"]
        #expect(question.kind == .multiPick(options: codes.map(Choice.language), max: nil, allowsOwn: true))
        try session.answer(.picks([.option(.language("it"), label: "Italiano"), .ownWords("Rumeno")]))
        let level = try #require(session.asked)
        #expect(level.id == .languageLevel(.code("it")))
        #expect(level.kind == .pick(options: LanguageLevel.allCases.map(Choice.level), allowsOwn: false))
        #expect(level.askedWhen == .languagePicked(.code("it")))
        try session.answer(.choice(.level(.native)))
        #expect(session.asked?.id == .languageLevel(.written("Rumeno")))
    }

    @Test("Qualities are up to three of the coach's own, or written")
    func qualityKind() throws {
        let question = try #require(try CoachSession(CoachFixtures.cook).askedAfterWalk(to: .qualities))
        let tokens = ["precision", "reliability", "teamwork", "calm-in-emergencies", "autonomy"]
        #expect(question.kind == .multiPick(options: tokens.map(Choice.quality), max: 3, allowsOwn: true))
    }

    // MARK: Earlier jobs (2.2 #11)

    @Test("A Yes to earlier jobs asks each field of a job, then whether there is another, as long as Yes")
    func earlierJobs() throws {
        var session = CoachSession(CoachFixtures.cook)
        let gates: Set<QuestionID> = [.earlierJobs, .anotherJob(1)]
        let asked = try session.walk { gates.contains($0.id) ? .yes : stillThere($0) }
        let start = try #require(asked.firstIndex(of: .earlierJobs))
        let fields: [JobField] = [.role, .company, .city, .from, .to, .tasks, .result]
        let expected: [QuestionID] = [.earlierJobs] + fields.map { .earlierJob(1, $0) } + [.anotherJob(1)]
            + fields.map { .earlierJob(2, $0) } + [.anotherJob(2), .degree]
        #expect(Array(asked[start..<(start + expected.count)]) == expected)
    }

    @Test("Each earlier job's questions are asked when the gate before them was answered Yes")
    func earlierJobConditions() throws {
        var session = CoachSession(CoachFixtures.cook)
        var conditions: [QuestionID: Condition] = [:]
        let gates: Set<QuestionID> = [.earlierJobs, .anotherJob(1)]
        try session.walk { question in
            conditions[question.id] = question.askedWhen
            return gates.contains(question.id) ? .yes : plainReply(question)
        }
        #expect(conditions[.earlierJob(1, .role)] == .yes(.earlierJobs))
        #expect(conditions[.anotherJob(1)] == .yes(.earlierJobs))
        #expect(conditions[.earlierJob(2, .to)] == .yes(.anotherJob(1)))
        #expect(conditions[.earlierJob(1, .from)]?.isAlways == false)
    }

    @Test("What the person does in the latest job is asked with or without a trade, still there or not")
    func workAlwaysAsked() throws {
        for form in [CoachFixtures.cook, nil] {
            for stillThere in [Answer.yes, .no] {
                var session = CoachSession(form)
                let asked = try session.walk { $0.id == .stillThere ? stillThere : plainReply($0) }
                let index = try #require(asked.firstIndex(of: .jobTasks))
                #expect(Array(asked[index...].prefix(3)) == [.jobTasks, .jobTools, .jobResult])
                #expect(asked[index - 1] == (stillThere == .yes ? .stillThere : .endYear))
            }
        }
    }

    @Test("At most ten earlier jobs are asked: the tenth has no question about another")
    func earlierJobsCap() throws {
        var session = CoachSession(CoachFixtures.cook)
        let asked = try session.walk { question in
            if question.id == .earlierJobs { return .yes }
            if case .anotherJob = question.id { return .yes }
            return plainReply(question)
        }
        #expect(asked.contains(.earlierJob(10, .to)))
        #expect(!asked.contains(.anotherJob(10)))
        #expect(!asked.contains(.earlierJob(11, .role)))
        #expect(asked.filter { if case .anotherJob = $0 { true } else { false } }.count == 9)
    }
}

extension CoachSession {
    /// The question asked once the questions before `id` are answered plainly, or nil when `id` is never asked.
    func askedAfterWalk(to id: QuestionID) throws -> Question? {
        var session = self
        try session.walk(until: id)
        return session.asked?.id == id ? session.asked : nil
    }
}

extension Condition {
    var isAlways: Bool { self == .always }
}
