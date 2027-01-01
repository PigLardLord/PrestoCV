import Foundation
import PrestoCVDomain
import PrestoCVIntegration
import PrestoCVWorkflowPorts
import Testing
import TradeCVs
import TradeCoach

/// The finished session of `person`, and the CV the coach makes of it.
private func coached(_ person: CoachedPerson) throws -> (result: CoachResult, cv: CV) {
    let result = try person.result()
    return (result, try CoachResultMapper().cv(from: result, form: person.form, seed: person.seed))
}

/// Every text of the document the export prints from the CV.
private func printed(_ cv: CV) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.withoutEscapingSlashes]
    let language = try #require(DocumentLanguage("it"))
    return String(decoding: try encoder.encode(CVToDocumentMapper().map(cv, language: language)), as: UTF8.self)
}

@Suite("ADR 0036 · the coach's answers become the person's CV, and the trade's lines wait as proposals (#874)")
struct CoachResultMapperTests {
    @Test("The qualifications held open the skills, in the words of the trade's files, marked as answered")
    func qualificationsAsSkills() throws {
        let trade = TradeEntry(
            trade: "nurse", names: TradeNames(shown: "Infermiera", aliases: []), needs: ["nursing-degree"],
            qualificationNames: ["nursing-degree": "Laurea in infermieristica"])
        var session = CoachSession(script: Script(trade: trade, languages: CoachForms.languages))
        while case .asking(let question, _, _) = session.state {
            try session.handle(question.id == .flag("nursing-degree") ? .answer(.yes) : .skip, thisYear: 2026)
        }
        try session.handle(.finish, thisYear: 2026)
        guard case .finished(let result) = session.state else { Issue.record("the session has no result"); return }
        let cv = try CoachResultMapper().cv(from: result, form: nil, seed: CVID(UUID()))
        #expect(cv.sections.skills.map(\.name) == ["Laurea in infermieristica"])
        let id = try #require(cv.sections.skills.first?.id)
        #expect(cv.draft?.origins[.entry(.skillName, id)] == .answered)
    }

    @Test("Every answer lands word for word in its field, marked as answered", arguments: try CoachedPerson.everyone())
    func answersWordForWord(person: CoachedPerson) throws {
        let (result, cv) = try coached(person)
        let facts = result.facts, draft = try #require(cv.draft)
        var answered: Set<ValuePlace> = []
        func expectAnswered(_ value: String?, _ field: String, at place: ValuePlace, _ actual: String) {
            #expect(actual == (value ?? ""), "\(field)")
            if value != nil { answered.insert(place) }
        }
        expectAnswered(facts.name, "name", at: .personal(.fullName), cv.personal.fullName)
        expectAnswered(facts.role, "role", at: .personal(.professionalTitle), cv.personal.professionalTitle)
        expectAnswered(facts.contacts.city, "city", at: .personal(.location), cv.personal.location)
        expectAnswered(result.answers.goals.first, "goal", at: .personal(.summary), cv.personal.summary)
        for (answer, kept, field) in [(facts.contacts.email, cv.personal.email?.value, PersonalField.email),
                                      (facts.contacts.phone, cv.personal.phone?.value, .phone)] {
            guard let answer else { #expect(kept == nil); continue }
            if kept == answer { answered.insert(.personal(field)) } else {
                #expect(kept == nil && draft.notPlaced.contains { $0.text == answer }, "\(field): kept beside the CV")
            }
        }

        let jobs = cv.sections.experiences
        try #require(jobs.count == facts.jobs.count)
        for (job, fact) in zip(jobs, facts.jobs) {
            let id = try #require(job.id)
            expectAnswered(fact.role, "job's role", at: .entry(.experienceRole, id), job.role)
            expectAnswered(fact.company, "company", at: .entry(.experienceCompany, id), job.company)
            expectAnswered(fact.city, "job's town", at: .entry(.experienceLocation, id), job.location)
            #expect(job.period?.start.year == fact.start)
            let work = fact.work.isEmpty ? nil : fact.work.joined(separator: "\n")
            expectAnswered(work, "work, with no duty of the trade", at: .entry(.experienceDescription, id),
                           job.description)
            if let start = fact.start, let period = job.period {
                answered.insert(.entry(.experiencePeriod, id))
                switch fact.end {
                case .current: #expect(period.end == .current)
                case .year(let end): #expect(period.end == .date(try #require(PartialDate(year: end))))
                case .unknown: #expect(period.end == .unknown)
                }
                #expect(period.start == PartialDate(year: start))
            }
        }
        let studies = cv.sections.education
        try #require(studies.count == facts.studies.count)
        for (study, fact) in zip(studies, facts.studies) {
            let id = try #require(study.id)
            expectAnswered(fact.degree, "degree", at: .entry(.educationDegree, id), study.degree)
            expectAnswered(fact.school, "school", at: .entry(.educationSchool, id), study.school)
            #expect(study.period?.start.year == fact.year)
            if fact.year != nil { answered.insert(.entry(.educationPeriod, id)) }
        }
        #expect(cv.sections.languages.map(\.language) == facts.languages.map(\.name))
        #expect(cv.sections.languages.map(\.proficiency?.rawValue) == facts.languages.map(\.level?.rawValue))
        for language in cv.sections.languages {
            let id = try #require(language.id)
            answered.insert(.entry(.languageName, id))
            if language.proficiency != nil { answered.insert(.entry(.languageProficiency, id)) }
            #expect(!draft.notPlaced.contains { $0.text == language.language },
                    "\(language.language) is in the CV, not beside it")
        }
        #expect(cv.sections.skills.map(\.name) == result.answers.qualities)
        for skill in cv.sections.skills { answered.insert(.entry(.skillName, try #require(skill.id))) }

        #expect(draft.origins == Dictionary(uniqueKeysWithValues: answered.map { ($0, ValueOrigin.answered) }))
        #expect(cv.id == person.seed)
        #expect(cv.saveCheck() == .ok)
    }

    @Test("The trade's lines are open proposals, with their line, its source and the form's hash, never confirmed",
          arguments: try CoachedPerson.everyone())
    func tradeLinesProposed(person: CoachedPerson) throws {
        let (result, cv) = try coached(person)
        let proposals = cv.draft?.proposals ?? []
        guard let form = person.form else {
            #expect(proposals.isEmpty, "no trade, no line of a trade")
            return
        }
        let filled = fill(form.cv, answers: result.answers, seed: person.seed.raw.uuidString, gaps: .kept)
        let lines = filled.summary + filled.roles + filled.skills
        #expect(!proposals.isEmpty)
        #expect(Set(proposals.map(\.line.id.value)) == Set(lines.map(\.id)))
        #expect(cv.draft?.records.isEmpty == true && cv.draft?.handled.isEmpty == true)
        let formLines = form.cv.summary.flatMap(\.sentences) + form.cv.roles + form.cv.skills
        let sources = Dictionary(formLines.map { ($0.id, $0.source) }, uniquingKeysWith: { first, _ in first })
        let latestJob = cv.sections.experiences.first?.id
        for proposal in proposals {
            #expect(proposal.state == .open)
            #expect(proposal.form == form.hash)
            #expect(proposal.line.source == sources[proposal.line.id.value])
            let holdsAnswer = proposal.pieces.contains { if case .answer = $0 { true } else { false } }
            #expect(proposal.label == (holdsAnswer ? .fromAnswers : .typicalOfTheTrade))
            let id = proposal.line.id.value
            if filled.summary.contains(where: { $0.id == id }) { #expect(proposal.place == .summary) }
            if filled.skills.contains(where: { $0.id == id }) { #expect(proposal.place == .skills) }
            if filled.roles.contains(where: { $0.id == id }) {
                #expect(proposal.place == latestJob.map(ProposalPlace.experience))
            }
        }
        // The lines that hold an answer come first, then the others; each group in the form's order
        let labels = proposals.map(\.label)
        #expect(labels == labels.filter { $0 == .fromAnswers } + labels.filter { $0 == .typicalOfTheTrade })
        let order = lines.map(\.id)
        for group in [ProposalLabel.fromAnswers, .typicalOfTheTrade] {
            let ids = proposals.filter { $0.label == group }.map(\.line.id.value)
            #expect(ids == order.filter(ids.contains), "\(group) in the form's order")
        }
        #expect(cv.openProposals.confirmed == 0)
    }

    @Test("A gap stays a gap in the draft, and nothing the person did not confirm reaches the printed CV",
          arguments: try CoachedPerson.everyone())
    func nothingUnconfirmedPrints(person: CoachedPerson) throws {
        let (_, cv) = try coached(person)
        let document = try printed(cv)
        for proposal in cv.draft?.proposals ?? [] {
            for case .text(let words) in proposal.pieces where words.trimmingCharacters(in: .whitespaces).count > 3 {
                #expect(!document.contains(words), "\(proposal.line.id.value): '\(words)' printed")
            }
        }
        let tokens = (cv.draft?.proposals ?? []).flatMap(\.pieces).compactMap { piece -> String? in
            switch piece {
            case .gap(let slot), .answer(let slot, _): slot.token
            case .text: nil
            }
        }
        for token in Set(tokens) { #expect(!document.contains("{\(token)"), "the placeholder of \(token) printed") }
    }

    @Test("A line whose slot has no answer waits in the draft with its gap, as a proposal like the others")
    func gapsKept() throws {
        let (_, polisher) = try coached(try CoachedPerson.french())
        let waiting = (polisher.draft?.proposals ?? []).filter(\.hasEmptyGap)
        #expect(waiting.map(\.line.id.value) == ["s-j1"], "{annees} has no question: its line waits for the answer")
        #expect(waiting.first?.pieces.contains(.gap(.plain("annees"))) == true)
        #expect(waiting.first?.text == nil, "a line with a gap has no text to print")
        #expect(polisher.openProposals.waitingForAnswer == 1)
    }

    @Test("The same session and seed give the same CV: a resumed session proposes the same lines")
    func sameSeedSameCV() throws {
        let person = try CoachedPerson.bricklayer()
        #expect(try coached(person).cv == coached(person).cv)
        let other = CoachedPerson(name: "other seed", market: person.market, form: person.form, answers: person.answers,
                                  seed: CoachedPerson.seed(9))
        let wordings = { (cv: CV) in (cv.draft?.proposals ?? []).map(\.pieces) }
        #expect(wordings(try coached(other).cv) != wordings(try coached(person).cv),
                "another seed picks other wordings")
    }

    @Test("With every question of the latest job skipped, no duty of the trade is proposed under an earlier job")
    func dutiesOnlyUnderTheLatestJob() throws {
        let bricklayer = try CoachedPerson.bricklayer()
        let latestJob: Set<QuestionID> = [
            .roleForm, .employer, .jobCity, .startYear, .stillThere, .endYear, .jobTasks, .jobTools, .jobResult,
        ]
        let answers = bricklayer.answers.filter { !latestJob.contains($0.key) }
        let person = CoachedPerson(name: "bricklayer with no latest job", market: bricklayer.market,
                                   form: bricklayer.form, answers: answers, seed: bricklayer.seed)
        let (_, cv) = try coached(person)
        #expect(cv.sections.experiences.map(\.role) == ["Manovale"], "the earlier job is the only job")
        let proposals = cv.draft?.proposals ?? []
        let underAJob = proposals.filter { if case .experience = $0.place { true } else { false } }
        #expect(underAJob.isEmpty, "a duty of the trade waits for the latest job, never an earlier one")
        #expect(proposals.contains { $0.place == .summary } && proposals.contains { $0.place == .skills })
    }

    @Test("An answer to a question of the trade, with every question of the latest job skipped, is kept beside the CV")
    func tradeSlotWithNoLatestJob() throws {
        let stonemason = try CoachedPerson.stonemason()
        let latestJob: Set<QuestionID> = [
            .roleForm, .employer, .jobCity, .startYear, .stillThere, .endYear, .jobTasks, .jobTools, .jobResult,
        ]
        let answers = stonemason.answers.filter { !latestJob.contains($0.key) }
        let person = CoachedPerson(name: "stonemason with no latest job", market: stonemason.market,
                                   form: stonemason.form, answers: answers, seed: stonemason.seed,
                                   tokens: stonemason.tokens)
        let (result, cv) = try coached(person)
        #expect(result.facts.latestJob == nil && result.answers.slots["pietre"] == "pietra di Trani e travertino")
        let draft = try #require(cv.draft)
        #expect(!draft.proposals.contains { if case .experience = $0.place { true } else { false } },
                "the duty that holds the answer waits for the latest job")
        #expect(draft.notPlaced.map(\.text) == ["14", "pietra di Trani e travertino"],
                "the years and the stones, which no field and no proposal holds")
        #expect(cv.saveCheck() == .ok)
    }

    @Test("Each level the coach offers is the CV's own level of that name: none is lost on the way")
    func everyLevelIsKnown() {
        #expect(LanguageLevel.allCases.map(\.rawValue) == LanguageProficiency.allCases.map(\.rawValue))
    }

    @Test("An answer whose only line the filler leaves out is kept beside the CV; one a proposal holds is not")
    func answerOfALineLeftOut() throws {
        let (_, cv) = try coached(try CoachedPerson.stonemason())
        let draft = try #require(cv.draft)
        let summary = draft.proposals.filter { $0.place == .summary }.map(\.line.id.value)
        #expect(summary == ["s-mano", "s-soglie", "s-disegni"], "three core lines fill the summary, not the years'")
        let inProposals = draft.proposals.flatMap(\.pieces).compactMap { piece -> String? in
            if case .answer(_, let value) = piece { value } else { nil }
        }
        #expect(inProposals == ["pietra di Trani e travertino"])
        #expect(draft.notPlaced.map(\.text) == ["14"], "the years, which no field and no proposal holds")
        #expect(cv.saveCheck() == .ok)
    }

    @Test("What the person said of a job is its description, in their words and lines, and prints")
    func workIsTheDescription() throws {
        let (_, cv) = try coached(try CoachedPerson.bricklayer())
        #expect(cv.sections.experiences.map(\.description) == [
            "Tiro su muri e tramezzi\ne seguo due apprendisti\nBetoniera, livella laser\n"
                + "Il restauro di un palazzo finito in anticipo",
            "Portavo i materiali e pulivo il cantiere",
        ])
        #expect(try printed(cv).contains("Betoniera, livella laser"))
        #expect(cv.draft?.notPlaced.contains { $0.text.contains("Betoniera") } == false, "kept once, in the job")
    }

    @Test("An answer on the work that the job's description has no room for is kept whole beside the CV")
    func workOverTheDescription() throws {
        let gardener = CoachedPerson.noTrade()
        let long = String(repeating: "a", count: CVLimits.maxTextCharacters)
        let work: [QuestionID: Answer] = [.jobTasks: .text("Poto"), .jobTools: .text(long), .jobResult: .text("Orto")]
        let answers = gardener.answers.merging(work) { $1 }
        let person = CoachedPerson(name: "long tools", market: gardener.market, form: nil, answers: answers,
                                   seed: gardener.seed)
        let (_, cv) = try coached(person)
        #expect(cv.sections.experiences.first?.description == "Poto\nOrto")
        #expect(cv.draft?.notPlaced.contains { $0.text == long } == true)
        #expect(cv.saveCheck() == .ok)
    }

    @Test("A result of another trade than the form's gets no line of the form")
    func anotherTrade() throws {
        let person = try CoachedPerson.bricklayer()
        let result = try person.result()
        let cv = try CoachResultMapper().cv(from: result, form: try CoachForms.childcare(), seed: person.seed)
        #expect(cv.draft?.proposals.isEmpty ?? true)
        #expect(cv.personal.fullName == "Giuseppe Esposito")
    }
}
