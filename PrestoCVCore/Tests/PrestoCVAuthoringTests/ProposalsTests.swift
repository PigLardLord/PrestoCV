import Testing
import Foundation
import PrestoCVDomain
import PrestoCVCoreTestSupport

// MARK: A CV the coach filled

private let form = FormHash(String(repeating: "0123456789abcdef", count: 4))!
private let years = LineSlot.counted("years", one: "anno", other: "anni")

private func lineID(_ value: String) -> LineID { LineID(value)! }
private func line(_ id: String) -> TradeLine { TradeLine(id: lineID(id), source: "model")! }

private func proposal(_ id: String, at place: ProposalPlace, _ pieces: [ProposalPiece],
                      label: ProposalLabel = .typicalOfTheTrade) -> LineProposal {
    LineProposal(line: line(id), form: form, place: place, pieces: pieces, label: label)!
}

/// A CV the coach filled: one job (id 1) and a summary in the person's words, a skill, and four proposals: a duty under
/// the job, a summary sentence that holds an answer, a skill, and a duty with a gap for the years.
private func coached() throws -> CV {
    var cv = CV(id: id1, personal: PersonalDetails(fullName: "Ada", summary: "Cuoca da dieci anni."),
                sections: CVSections(experiences: [Experience(role: "Cuoca", company: "Trattoria Rossi", description: "Primi piatti.")],
                                     skills: [Skill(name: "HACCP")]))
    let job = try #require(cv.sections.experiences.first?.id)
    try cv.setDraft(DraftBlock(origins: [:], notPlaced: [], proposals: [
        proposal("r1", at: .experience(job), [.text("Preparazione dei pasti secondo il menù.")]),
        proposal("sj1", at: .summary, [.text("Lavoro in cucina da "), .answer(years, "10"), .text(".")], label: .fromAnswers),
        proposal("k3", at: .skills, [.text("Gestione delle scorte")]),
        proposal("r9", at: .experience(job), [.text("Capo partita da "), .gap(years), .text(".")]),
    ]))
    return cv
}

private func ids(_ proposals: [LineProposal]?) -> [String] { (proposals ?? []).map(\.line.id.value) }

/// Expects the CV's draft to be one the store's reader takes, as `setDraft` checks it (`DraftBlock.check`), and the CV
/// one the save rule takes.
private func expectValidDraft(_ cv: CV, sourceLocation: SourceLocation = #_sourceLocation) {
    var copy = cv
    #expect(throws: Never.self, sourceLocation: sourceLocation) {
        try copy.setDraft(cv.draft ?? DraftBlock(origins: [:], notPlaced: []))
    }
    #expect(cv.saveCheck() == .ok, sourceLocation: sourceLocation)
}

@Suite("ADR 0036 · the coach's proposed lines, and the records of the lines the person confirmed")
struct ProposalsTests {
    // MARK: Anchoring

    @Test("a proposal stays under its job after the person corrects the job's company: it follows the entry's id")
    func proposalFollowsItsJob() throws {
        var cv = try coached()
        var sections = cv.sections
        sections.experiences[0].company = "Trattoria Rossi & figli"
        sections.experiences.insert(Experience(role: "Aiuto cuoca", company: "Mensa"), at: 0)
        cv.setSections(sections)
        let job = try #require(cv.sections.experiences.last?.id)
        #expect(ids(cv.draft?.proposals.filter { $0.place == .experience(job) }) == ["r1", "r9"])
        try cv.confirm(line: lineID("r1"))
        #expect(cv.sections.experiences.map(\.description) == ["", "Primi piatti.\nPreparazione dei pasti secondo il menù."])
    }

    @Test("a job the person deletes takes its proposals with it; the other proposals stay")
    func deletedJobTakesItsProposals() throws {
        var cv = try coached()
        var sections = cv.sections
        sections.experiences = []
        cv.setSections(sections)
        #expect(ids(cv.draft?.proposals) == ["sj1", "k3"])
        #expect(cv.draft?.handled.isEmpty == true)
    }

    // MARK: Confirm

    @Test("confirm writes a duty as the last line of its job's description, and records its line, source, text and form")
    func confirmDuty() throws {
        var cv = try coached()
        try cv.confirm(line: lineID("r1"))
        #expect(cv.sections.experiences[0].description == "Primi piatti.\nPreparazione dei pasti secondo il menù.")
        let record = try #require(cv.draft?.records.first)
        #expect(record.line == line("r1") && record.form == form && record.text == "Preparazione dei pasti secondo il menù.")
        #expect(cv.draft?.records.count == 1 && !ids(cv.draft?.proposals).contains("r1"))
    }

    @Test("confirm writes a summary sentence as the last line of the summary, with the person's answer in it")
    func confirmSummarySentence() throws {
        var cv = try coached()
        try cv.confirm(line: lineID("sj1"))
        #expect(cv.personal.summary == "Cuoca da dieci anni.\nLavoro in cucina da 10 anni.")
        #expect(cv.draft?.records.map(\.text) == ["Lavoro in cucina da 10 anni."])
    }

    @Test("confirm adds a skill as a new entry at the end of the skills, with an id of its own")
    func confirmSkill() throws {
        var cv = try coached()
        try cv.confirm(line: lineID("k3"))
        #expect(cv.sections.skills.map(\.name) == ["HACCP", "Gestione delle scorte"])
        #expect(Set(cv.sections.skills.compactMap(\.id)).count == 2 && cv.sections.skills.allSatisfy { $0.level == nil })
    }

    @Test("a line with an empty gap cannot be confirmed: confirm throws gapEmpty and changes nothing")
    func confirmWithAnEmptyGap() throws {
        var cv = try coached()
        let before = cv
        #expect(throws: ProposalError.gapEmpty) { try cv.confirm(line: lineID("r9")) }
        #expect(cv == before)
    }

    @Test("once its gap is answered the line is confirmed; a number slot prints its noun after one and after any other number")
    func answeredGap() throws {
        var cv = try coached()
        try cv.fillGap("years", inLine: lineID("r9"), with: " 1 ")
        #expect(cv.draft?.proposals.last?.text == "Capo partita da 1 anno.")
        try cv.fillGap("years", inLine: lineID("r9"), with: "4")
        try cv.confirm(line: lineID("r9"))
        #expect(cv.sections.experiences[0].description == "Primi piatti.\nCapo partita da 4 anni.")
    }

    @Test("a blank answer empties the gap again, and a slot the line does not have is refused")
    func blankAnswer() throws {
        var cv = try coached()
        try cv.fillGap("years", inLine: lineID("r9"), with: "3")
        try cv.fillGap("years", inLine: lineID("r9"), with: " \n ")
        #expect(cv.draft?.proposals.last?.hasEmptyGap == true && cv.draft?.proposals.last?.text == nil)
        #expect(throws: ProposalError.gapEmpty) { try cv.confirm(line: lineID("r9")) }
        #expect(throws: ProposalError.unknownSlot) { try cv.fillGap("employer", inLine: lineID("r9"), with: "Rossi") }
    }

    @Test("a zero in a number slot leaves the gap, so no line says that the person has none", arguments: ["0", " 00 "])
    func zeroInANumberSlot(zero: String) throws {
        var cv = try coached()
        try cv.fillGap("years", inLine: lineID("r9"), with: "3")
        try cv.fillGap("years", inLine: lineID("r9"), with: zero)
        #expect(cv.draft?.proposals.last?.hasEmptyGap == true)
        #expect(throws: ProposalError.gapEmpty) { try cv.confirm(line: lineID("r9")) }
        try cv.fillGap("years", inLine: lineID("r9"), with: "10")
        #expect(cv.draft?.proposals.last?.text == "Capo partita da 10 anni.")
    }

    @Test("an answer may be as long as any text of the CV, and fillGap refuses a longer one with answerTooLong, changing nothing")
    func longAnswer() throws {
        var cv = try coached()
        let longest = String(repeating: "x", count: CVLimits.maxTextCharacters)
        try cv.fillGap("years", inLine: lineID("r9"), with: longest)
        #expect(cv.draft?.proposals.last?.pieces[1] == .answer(years, longest))
        let before = cv
        #expect(throws: ProposalError.answerTooLong) { try cv.fillGap("years", inLine: lineID("r9"), with: longest + "x") }
        #expect(cv == before)
    }

    @Test("an answer over the byte limit of one text is refused with answerTooLong, though within the characters")
    func multiByteAnswer() throws {
        var cv = try coached()
        let wide = String(repeating: "é", count: CVLimits.maxTextBytes / 2 + 1)
        #expect(wide.count < CVLimits.maxTextCharacters && wide.utf8.count > CVLimits.maxTextBytes)
        let before = cv
        #expect(throws: ProposalError.answerTooLong) { try cv.fillGap("years", inLine: lineID("r9"), with: wide) }
        #expect(cv == before)
    }

    @Test("a line that, alone or with the text it ends, breaks a limit of one text is refused: lineTooLong, nothing changed")
    func lineTooLong() throws {
        var cv = try coached()
        let job = try #require(cv.sections.experiences.first?.id)
        var sections = cv.sections
        sections.experiences[0].description = String(repeating: "è", count: 4_000)          // 8,000 bytes
        cv.setSections(sections)
        let wide = String(repeating: "é", count: CVLimits.maxTextBytes / 2 + 1)            // one text, over the bytes
        let draft = try #require(cv.draft)
        try cv.setDraft(DraftBlock(origins: [:], notPlaced: [], proposals: draft.proposals + [
            proposal("w1", at: .skills, [.text("Lingua: "), .answer(.plain("language"), wide)], label: .fromAnswers),
            proposal("w2", at: .summary, [.text(String(repeating: "a", count: CVLimits.maxTextCharacters - 20))]),
            proposal("w3", at: .experience(job),
                     [.text("Cucina "), .answer(.plain("cuisine"), String(repeating: "é", count: 4_200))],
                     label: .fromAnswers),
        ]))
        let before = cv
        for id in ["w1", "w2", "w3"] {
            #expect(throws: ProposalError.lineTooLong, "\(id)") { try cv.confirm(line: lineID(id)) }
            #expect(cv == before, "\(id)")
        }
        try cv.confirm(line: lineID("k3"))
        #expect(cv.sections.skills.map(\.name) == ["HACCP", "Gestione delle scorte"])
    }

    @Test("confirm twice writes the line once and keeps one record")
    func confirmTwice() throws {
        var cv = try coached()
        try cv.confirm(line: lineID("r1"))
        let once = cv
        try cv.confirm(line: lineID("r1"))
        #expect(cv == once)
        #expect(cv.sections.experiences[0].description.components(separatedBy: "Preparazione").count == 2)
        #expect(cv.draft?.records.count == 1)
    }

    @Test("a confirmed duty changes its description, so an import mark on the description goes; the other marks stay")
    func confirmDropsTheDescriptionMark() throws {
        var cv = try coached()
        let job = try #require(cv.sections.experiences.first?.id)
        let marks: [ValuePlace: ValueOrigin] = [.entry(.experienceDescription, job): .imported, .entry(.experienceRole, job): .answered]
        let draft = try #require(cv.draft)
        try cv.setDraft(DraftBlock(origins: marks, notPlaced: [], proposals: draft.proposals))
        try cv.confirm(line: lineID("r1"))
        #expect(cv.draft?.origins == [.entry(.experienceRole, job): .answered])
    }

    // MARK: Unconfirm

    @Test("unconfirm removes exactly the confirmed line and proposes it again, open, with the answer it had")
    func unconfirm() throws {
        let before = try coached()
        var cv = before
        try cv.confirm(line: lineID("sj1"))
        try cv.confirm(line: lineID("r1"))
        try cv.unconfirm(line: lineID("sj1"))
        #expect(cv.personal.summary == before.personal.summary)
        #expect(cv.sections.experiences[0].description == "Primi piatti.\nPreparazione dei pasti secondo il menù.")
        #expect(cv.draft?.records.map(\.line.id.value) == ["r1"])
        let back = try #require(cv.draft?.proposals.first { $0.line.id == lineID("sj1") })
        #expect(back == before.draft?.proposals.first { $0.line.id == lineID("sj1") })
        #expect(cv.openProposals == ProposalCounts(open: 3, waitingForAnswer: 1, confirmed: 1, removed: 0))
    }

    @Test("unconfirm proposes the line again and never leaves it handled, so confirming it again is a valid draft too",
          arguments: ["r1", "sj1", "k3"])
    func unconfirmLeavesTheLineUnhandled(id: String) throws {
        var cv = try coached()
        try cv.confirm(line: lineID(id))
        try cv.unconfirm(line: lineID(id))
        #expect(cv.draft?.handled == [])
        let waiting = ids(cv.draft?.proposals)
        #expect(waiting.contains(id))
        expectValidDraft(cv)
        try cv.confirm(line: lineID(id))
        #expect(cv.draft?.handled == [] && cv.draft?.records.map(\.line.id.value) == [id])
        expectValidDraft(cv)
    }

    @Test("unconfirm keeps what taking its line out did to another record: one of the same text there is handled")
    func unconfirmKeepsAnotherRecordHandled() throws {
        var cv = CV(id: id1, personal: PersonalDetails(fullName: "Ada", summary: "Cuoca.\nLavoro in cucina."))
        let first = proposal("sj1", at: .summary, [.text("Lavoro in cucina.")])
        let second = proposal("sj2", at: .summary, [.text("Lavoro in cucina.")])
        let records = try [first, second].map { try #require(ConfirmedLine(confirming: $0)) }
        try cv.setDraft(DraftBlock(origins: [:], notPlaced: [], records: records))
        try cv.unconfirm(line: lineID("sj1"))
        #expect(cv.personal.summary == "Cuoca.")
        #expect(ids(cv.draft?.proposals) == ["sj1"] && cv.draft?.records.isEmpty == true)
        #expect(cv.draft?.handled == [lineID("sj2")])
        expectValidDraft(cv)
    }

    @Test("confirming a skill the person has writes nothing and keeps the line handled: unconfirm never takes their skill")
    func confirmASkillThePersonHas() throws {
        var cv = try coached()
        var sections = cv.sections
        sections.skills.append(Skill(name: "Gestione delle scorte", level: SkillLevel(4)))
        cv.setSections(sections)
        let own = cv.sections
        try cv.confirm(line: lineID("k3"))
        #expect(cv.sections == own)
        #expect(cv.draft?.records.isEmpty == true && cv.draft?.handled == [lineID("k3")])
        #expect(ids(cv.draft?.proposals) == ["r1", "sj1", "r9"])
        #expect(throws: ProposalError.unknownLine) { try cv.unconfirm(line: lineID("k3")) }
        #expect(cv.sections == own)
    }

    @Test("confirming a duty its job holds writes nothing and keeps the line handled, also once the person deletes it")
    func confirmADutyThePersonHas() throws {
        var cv = try coached()
        var sections = cv.sections
        sections.experiences[0].description = "Preparazione dei pasti secondo il menù.\nPrimi piatti."
        cv.setSections(sections)
        try cv.confirm(line: lineID("r1"))
        #expect(cv.sections.experiences[0].description == "Preparazione dei pasti secondo il menù.\nPrimi piatti.")
        #expect(cv.draft?.records.isEmpty == true && cv.draft?.handled == [lineID("r1")])
        sections = cv.sections
        sections.experiences[0].description = "Primi piatti."
        cv.setSections(sections)
        #expect(throws: ProposalError.unknownLine) { try cv.unconfirm(line: lineID("r1")) }
        #expect(cv.sections.experiences[0].description == "Primi piatti." && cv.draft?.handled == [lineID("r1")])
    }

    @Test("unconfirm of a duty removes the line it wrote where it is now: a line typed after it stays")
    func unconfirmDutyAmongOtherLines() throws {
        var cv = try coached()
        try cv.confirm(line: lineID("r1"))
        var sections = cv.sections
        sections.experiences[0].description += "\nDolci."
        cv.setSections(sections)
        try cv.unconfirm(line: lineID("r1"))
        #expect(cv.sections.experiences[0].description == "Primi piatti.\nDolci.")
    }

    @Test("unconfirm after the person edited the line removes nothing: the edit made it the person's own line")
    func unconfirmAfterAnEdit() throws {
        var cv = try coached()
        try cv.confirm(line: lineID("r1"))
        var sections = cv.sections
        sections.experiences[0].description = "Primi piatti.\nPreparazione dei pasti secondo il menù del giorno."
        cv.setSections(sections)
        let edited = cv
        #expect(throws: ProposalError.unknownLine) { try cv.unconfirm(line: lineID("r1")) }
        #expect(throws: ProposalError.unknownLine) { try cv.confirm(line: lineID("r1")) }
        #expect(cv == edited)
        #expect(cv.draft?.records.isEmpty == true && !ids(cv.draft?.proposals).contains("r1"))
    }

    @Test("an edited confirmed line stays handled: the coach can never propose it again for this CV")
    func editedLineIsHandled() throws {
        var cv = try coached()
        try cv.confirm(line: lineID("r1"))
        var sections = cv.sections
        sections.experiences[0].description = "Primi piatti.\nPreparazione dei pasti."
        cv.setSections(sections)
        #expect(cv.draft?.handled == [lineID("r1")])
        let draft = try #require(cv.draft)
        let again = proposal("r1", at: .summary, [.text("Preparazione dei pasti secondo il menù.")])
        #expect(throws: DraftError.lineTwice) {
            try cv.setDraft(DraftBlock(origins: [:], notPlaced: [], proposals: draft.proposals + [again],
                                       handled: draft.handled))
        }
    }

    @Test("a deleted confirmed line, alone or with its job, stays handled; the other records stay")
    func deletedLineIsHandled() throws {
        var cv = try coached()
        for id in ["k3", "r1", "sj1"] { try cv.confirm(line: lineID(id)) }
        var sections = cv.sections
        sections.skills.removeLast()
        cv.setSections(sections)
        #expect(cv.draft?.handled == [lineID("k3")])
        sections = cv.sections
        sections.experiences = []
        cv.setSections(sections)
        #expect(cv.draft?.handled == [lineID("k3"), lineID("r1")] && cv.draft?.records.map(\.line.id.value) == ["sj1"])
    }

    @Test("editing a confirmed line drops only its record: the other records and the proposals stay")
    func editDropsOnlyItsRecord() throws {
        var cv = try coached()
        try cv.confirm(line: lineID("r1"))
        try cv.confirm(line: lineID("k3"))
        var sections = cv.sections
        sections.skills[1].name = "Gestione del magazzino"
        cv.setSections(sections)
        #expect(cv.draft?.records.map(\.line.id.value) == ["r1"])
        #expect(ids(cv.draft?.proposals) == ["sj1", "r9"])
    }

    @Test("unconfirm of a line that waits, open or removed, changes nothing")
    func unconfirmWaitingLine() throws {
        var cv = try coached()
        try cv.remove(line: lineID("k3"))
        let before = cv
        try cv.unconfirm(line: lineID("r1"))
        try cv.unconfirm(line: lineID("k3"))
        #expect(cv == before)
    }

    // MARK: Remove, restore

    @Test("a removed proposal is not confirmed until it is restored; remove and restore change only its state")
    func removeAndRestore() throws {
        var cv = try coached()
        try cv.remove(line: lineID("k3"))
        #expect(cv.draft?.proposals.first { $0.line.id == lineID("k3") }?.state == .removed)
        #expect(throws: ProposalError.removed) { try cv.confirm(line: lineID("k3")) }
        #expect(throws: ProposalError.removed) { try cv.fillGap("years", inLine: lineID("k3"), with: "2") }
        try cv.remove(line: lineID("k3"))
        try cv.restore(line: lineID("k3"))
        let fresh = try coached()
        #expect(cv == fresh)
        try cv.restore(line: lineID("k3"))
        try cv.confirm(line: lineID("k3"))
        #expect(cv.sections.skills.map(\.name) == ["HACCP", "Gestione delle scorte"])
    }

    @Test("a confirmed line is not filled, removed or restored: its confirmation is taken back first")
    func confirmedLineWaitsForUnconfirm() throws {
        var cv = try coached()
        try cv.fillGap("years", inLine: lineID("r9"), with: "4")
        try cv.confirm(line: lineID("r9"))
        let confirmed = cv
        #expect(throws: ProposalError.confirmed) { try cv.fillGap("years", inLine: lineID("r9"), with: "5") }
        #expect(throws: ProposalError.confirmed) { try cv.remove(line: lineID("r9")) }
        #expect(throws: ProposalError.confirmed) { try cv.restore(line: lineID("r9")) }
        #expect(cv == confirmed)
    }

    @Test("every operation on a line the draft does not hold throws unknownLine and changes nothing")
    func unknownLine() throws {
        for var cv in [try coached(), CV(id: id1, personal: PersonalDetails(fullName: "Ada"))] {
            let before = cv
            let other = lineID("x9")
            #expect(throws: ProposalError.unknownLine) { try cv.confirm(line: other) }
            #expect(throws: ProposalError.unknownLine) { try cv.unconfirm(line: other) }
            #expect(throws: ProposalError.unknownLine) { try cv.fillGap("years", inLine: other, with: "2") }
            #expect(throws: ProposalError.unknownLine) { try cv.remove(line: other) }
            #expect(throws: ProposalError.unknownLine) { try cv.restore(line: other) }
            #expect(cv == before)
        }
    }

    // MARK: Counts

    @Test("the counts give the open lines with their gaps, those waiting for an answer, the confirmed and the removed")
    func counts() throws {
        var cv = try coached()
        #expect(cv.openProposals == ProposalCounts(open: 4, waitingForAnswer: 1, confirmed: 0, removed: 0))
        try cv.confirm(line: lineID("r1"))
        try cv.remove(line: lineID("k3"))
        #expect(cv.openProposals == ProposalCounts(open: 2, waitingForAnswer: 1, confirmed: 1, removed: 1))
        try cv.fillGap("years", inLine: lineID("r9"), with: "4")
        #expect(cv.openProposals == ProposalCounts(open: 2, waitingForAnswer: 0, confirmed: 1, removed: 1))
        #expect(CV(id: id1).openProposals == ProposalCounts(open: 0, waitingForAnswer: 0, confirmed: 0, removed: 0))
    }

    // MARK: Carry

    @Test("holding an editor's copy keeps this CV's proposals and records while the copy's text still holds them")
    func holdingKeepsProposalsAndRecords() throws {
        var stored = try coached()
        try stored.confirm(line: lineID("r1"))
        try stored.confirm(line: lineID("k3"))
        var edited = stored
        var sections = edited.sections
        sections.skills.removeLast()
        sections.experiences[0].company = "Trattoria Rossi & figli"
        edited.setSections(sections)
        let held = stored.holding(contentOf: edited)
        #expect(held.draft?.records.map(\.line.id.value) == ["r1"])
        #expect(ids(held.draft?.proposals) == ["sj1", "r9"] && held.draft?.handled == [lineID("k3")])
    }

    @Test("a CV with only proposals has a draft, and a copy keeps it")
    func onlyProposals() throws {
        let cv = try coached()
        #expect(cv.draft?.origins.isEmpty == true && cv.draft?.notPlaced.isEmpty == true)
        let copy = cv.duplicated(as: CVID(UUID(uuidString: "22222222-2222-2222-2222-222222222222")!), title: "Copy")
        #expect(copy.draft == cv.draft)
    }

    // MARK: Checks

    @Test("the save rule refuses a draft the store's reader would refuse, with the reason the reader's check gives")
    func saveRuleRunsTheReadersCheck() throws {
        let base = try coached()
        let r1 = proposal("r1", at: .summary, [.text("Preparazione dei pasti.")])
        let underNoJob = proposal("r2", at: .experience(try #require(EntryID(99))), [.text("Porzionatura dei pasti.")])
        let record = try #require(ConfirmedLine(confirming: r1))
        let cases: [(DraftBlock, DraftError)] = [
            (DraftBlock(origins: [:], notPlaced: [], proposals: [underNoJob]), .placeOutsideSections),
            (DraftBlock(origins: [:], notPlaced: [], proposals: [r1], handled: [lineID("r1")]), .lineTwice),
            (DraftBlock(origins: [:], notPlaced: [], records: [record]), .recordNotHeld),
        ]
        for (draft, reason) in cases {
            // A draft taken as it is, as only a defect of the domain could build it
            let cv = CV(id: base.id, revision: 0, createdAt: nil, updatedAt: nil, title: base.title,
                        personal: base.personal, sections: base.sections, design: nil, language: nil, draft: draft)
            #expect(cv.saveCheck() == .draftNotValid(reason), "\(reason)")
            #expect(!cv.canBeSaved, "\(reason)")
            var read = cv
            #expect(throws: reason) { try read.setDraft(draft) }
        }
    }

    @Test("setDraft refuses a proposal under an entry the CV lacks, a line twice, or a record whose line the CV does not hold")
    func setDraftChecks() throws {
        var cv = try coached()
        let before = cv
        let r1 = proposal("r1", at: .summary, [.text("Preparazione dei pasti.")])
        let missing = proposal("r2", at: .experience(EntryID(99)!), [.text("Porzionatura dei pasti.")])
        let record = try #require(ConfirmedLine(confirming: r1))
        #expect(throws: DraftError.placeOutsideSections) { try cv.setDraft(DraftBlock(origins: [:], notPlaced: [], proposals: [missing])) }
        #expect(throws: DraftError.lineTwice) { try cv.setDraft(DraftBlock(origins: [:], notPlaced: [], proposals: [r1, r1])) }
        #expect(throws: DraftError.recordNotHeld) { try cv.setDraft(DraftBlock(origins: [:], notPlaced: [], records: [record])) }
        #expect(throws: DraftError.lineTwice) {
            try cv.setDraft(DraftBlock(origins: [:], notPlaced: [], proposals: [r1], records: [record]))
        }
        #expect(throws: DraftError.lineTwice) {
            try cv.setDraft(DraftBlock(origins: [:], notPlaced: [], proposals: [r1], handled: [lineID("r1")]))
        }
        #expect(throws: DraftError.lineTwice) {
            try cv.setDraft(DraftBlock(origins: [:], notPlaced: [], handled: [lineID("r7"), lineID("r7")]))
        }
        #expect(cv == before)
    }

    @Test("a record is only made from a line with every gap answered, and keeps its text exactly as printed")
    func recordFromAProposal() throws {
        #expect(ConfirmedLine(confirming: proposal("r9", at: .summary, [.text("Da "), .gap(years), .text(".")])) == nil)
        let answered = proposal("r9", at: .summary, [.text("Da "), .answer(years, "2"), .text(" in cucina.")])
        #expect(ConfirmedLine(confirming: answered)?.text == "Da 2 anni in cucina.")
    }

    @Test("a proposal is refused when a piece is empty or breaks the line, a slot has no name, or nothing would print")
    func proposalValues() {
        let refused: [[ProposalPiece]] = [
            [], [.text("")], [.text(" ")], [.text("Due\nrighe")], [.text("A\u{202E}B")], [.gap(.plain(""))],
            [.gap(.plain("em ployer\n"))], [.gap(.counted("years", one: "", other: "anni"))],
            [.answer(.plain("employer"), " ")], [.answer(.plain("employer"), "Rossi\nBianchi")],
        ]
        for pieces in refused {
            #expect(LineProposal(line: line("r1"), form: form, place: .summary, pieces: pieces, label: .fromAnswers) == nil,
                    "\(pieces)")
        }
        #expect(LineProposal(line: line("r1"), form: form, place: .summary, pieces: [.gap(.plain("employer"))], label: .fromAnswers) != nil)
    }

    @Test("a line id and its source are one line of text; a form's hash is 64 lowercase hexadecimal digits")
    func references() {
        #expect(LineID("r4sm") != nil && LineID("") == nil && LineID(" ") == nil && LineID("r\n4") == nil)
        #expect(LineID(String(repeating: "r", count: LineID.maxCharacters + 1)) == nil)
        #expect(TradeLine(id: lineID("r1"), source: "http://data.europa.eu/esco/occupation/90f75f67") != nil)
        #expect(TradeLine(id: lineID("r1"), source: "") == nil && TradeLine(id: lineID("r1"), source: "a\tb") == nil)
        #expect(FormHash(String(repeating: "a", count: 64)) != nil && FormHash(String(repeating: "A", count: 64)) == nil)
        #expect(FormHash(String(repeating: "a", count: 63)) == nil && FormHash(String(repeating: "g", count: 64)) == nil)
    }
}
