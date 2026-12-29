import Testing
import Foundation
import PrestoCVDomain
import PrestoCVCoreTestSupport

// MARK: What the bank offers

private let bankToday = FormHash(String(repeating: "a", count: 64))!
private let bankCorrected = FormHash(String(repeating: "b", count: 64))!
private let years = LineSlot.counted("years", one: "anno", other: "anni")
private let meals = LineSlot.plain("meals")

private func lineID(_ value: String) -> LineID { LineID(value)! }

private func offered(_ id: String, at place: ProposalPlace = .summary, _ pieces: [ProposalPiece],
                     from file: FormHash = bankToday) -> LineProposal {
    LineProposal(line: TradeLine(id: lineID(id), source: "prestocv")!, form: file, place: place, pieces: pieces,
                 label: .typicalOfTheTrade)!
}

/// A CV the person wrote, with one job and one skill, and no draft.
private func written() -> CV {
    let job = Experience(role: "Cuoca", company: "Trattoria", description: "Primi piatti.")
    return CV(id: id1, personal: PersonalDetails(fullName: "Ada", summary: "Cuoca da dieci anni."),
              sections: CVSections(experiences: [job], skills: [Skill(name: "HACCP")]))
}

private struct Bank {
    let duty: LineProposal
    let gapped: LineProposal
    let skill: LineProposal
    var all: [LineProposal] { [duty, gapped, skill] }

    init(for cv: CV) throws {
        let job = try #require(cv.sections.experiences.first?.id)
        duty = offered("d1", at: .experience(job), [.text("Preparazione dei pasti.")])
        gapped = offered("p1", [.text("Cucina da "), .gap(years), .text(" per "), .gap(meals), .text(".")])
        skill = offered("k1", at: .skills, [.text("Gestione delle scorte")])
    }
}

/// Rewrites the line `id` as one change that can be undone.
private func rewriting(_ cv: inout CV, _ id: LineID, as words: String) throws(ProposalError) -> LineChange? {
    try cv.changeLine(id, offered: nil) { cv throws(ProposalError) in try cv.rewrite(line: id, as: words) }
}

private func shown(_ lines: [ReadyLine]) -> [String] {
    lines.map { line in
        switch line.standing {
        case .offered: line.proposal.line.id.value + (line.proposal.hasEmptyGap ? " gap" : " open")
        case .waiting: line.proposal.line.id.value + " waiting"
        case .taken(let text): line.proposal.line.id.value + " taken: " + text
        case .removed: line.proposal.line.id.value + " removed"
        }
    }
}

private func counts(_ lines: [ReadyLine]) -> [Int] {
    let counts = ReadyLineCounts(lines)
    return [counts.offered, counts.taken, counts.waiting]
}

private func expectSavable(_ cv: CV, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(cv.saveCheck() == .ok, sourceLocation: sourceLocation)
}

@Suite("#720 · the ready lines a person chooses from")
struct ReadyLinesTests {
    // MARK: The list

    @Test("lines never touched are listed in the order they are offered, and the CV keeps nothing of them")
    func untouched() throws {
        let cv = written()
        let bank = try Bank(for: cv)
        let lines = cv.readyLines(offered: bank.all)
        #expect(shown(lines) == ["d1 open", "p1 gap", "k1 open"])
        #expect(counts(lines) == [3, 0, 0], "a gap nobody chose is not left undone")
        #expect(cv.draft == nil)
    }

    @Test("a line keeps its place in the list as it is ticked, unticked and removed, and the counts follow")
    func standings() throws {
        var cv = written()
        let bank = try Bank(for: cv)
        try cv.keep(bank.skill)
        try cv.confirm(line: lineID("k1"))
        try cv.keep(bank.duty)
        try cv.remove(line: lineID("d1"))
        let lines = cv.readyLines(offered: bank.all)
        #expect(shown(lines) == ["d1 removed", "p1 gap", "k1 taken: Gestione delle scorte"])
        #expect(counts(lines) == [2, 1, 0])
        try cv.unconfirm(line: lineID("k1"))
        try cv.restore(line: lineID("d1"))
        #expect(shown(cv.readyLines(offered: bank.all)) == ["d1 open", "p1 gap", "k1 open"])
        #expect(cv.sections.skills.map(\.name) == ["HACCP"])
    }

    @Test("a line withdrawn from the bank is offered no more, unless the person ticked it or began to answer it")
    func withdrawn() throws {
        var cv = written()
        let bank = try Bank(for: cv)
        for line in bank.all { try cv.keep(line) }
        try cv.confirm(line: lineID("d1"))
        try cv.fillGap("years", inLine: lineID("p1"), with: "4")
        #expect(shown(cv.readyLines(offered: [])) == ["p1 waiting", "d1 taken: Preparazione dei pasti."])
        #expect(shown(cv.readyLines(offered: [bank.skill]))
            == ["k1 open", "p1 waiting", "d1 taken: Preparazione dei pasti."])
    }

    @Test("a line with a gap the person chose waits for its value, and is counted until it has one or they let it go")
    func chosen() throws {
        var cv = written()
        let bank = try Bank(for: cv)
        try cv.keep(bank.gapped)
        #expect(shown(cv.readyLines(offered: bank.all)) == ["d1 open", "p1 waiting", "k1 open"])
        #expect(counts(cv.readyLines(offered: bank.all)) == [3, 0, 1])
        try cv.fillGap("years", inLine: lineID("p1"), with: "4")
        #expect(counts(cv.readyLines(offered: bank.all)) == [3, 0, 1], "one gap of two is left")
        try cv.fillGap("meals", inLine: lineID("p1"), with: "cento persone")
        #expect(counts(cv.readyLines(offered: bank.all)) == [3, 0, 0])
        try cv.letGo(line: lineID("p1"))
        #expect(shown(cv.readyLines(offered: bank.all)) == ["d1 open", "p1 gap", "k1 open"])
        #expect(cv == written())
    }

    @Test("a ticked line the person then changes or deletes in the CV is offered unticked, and can be ticked again",
          arguments: ["Scorte e ordini", nil])
    func changedInTheCV(words: String?) throws {
        var cv = written()
        let bank = try Bank(for: cv)
        try cv.keep(bank.skill)
        try cv.confirm(line: lineID("k1"))
        var sections = cv.sections
        if let words { sections.skills[1].name = words } else { sections.skills.remove(at: 1) }
        cv.setSections(sections)
        #expect(shown(cv.readyLines(offered: bank.all)) == ["d1 open", "p1 gap", "k1 open"])
        try cv.keep(bank.skill)
        try cv.confirm(line: lineID("k1"))
        #expect(cv.sections.skills.map(\.name) == ["HACCP"] + [words].compactMap { $0 } + ["Gestione delle scorte"])
        expectSavable(cv)
    }

    @Test("a line the person had written themselves is in the CV once ticked; letting it go leaves it there")
    func ownLine() throws {
        var cv = written()
        let line = offered("k2", at: .skills, [.text("HACCP")])
        #expect(shown(cv.readyLines(offered: [line])) == ["k2 open"])
        try cv.keep(line)
        try cv.confirm(line: lineID("k2"))
        #expect(shown(cv.readyLines(offered: [line])) == ["k2 taken: HACCP"])
        try cv.keep(line)
        try cv.letGo(line: lineID("k2"))
        #expect(shown(cv.readyLines(offered: [line])) == ["k2 open"])
        #expect(cv == written())
    }

    @Test("a ticked line, a removed one and one never chosen cannot be let go")
    func letGoRefused() throws {
        var cv = written()
        let bank = try Bank(for: cv)
        #expect(throws: ProposalError.unknownLine) { try cv.letGo(line: lineID("k1")) }
        try cv.keep(bank.skill)
        try cv.confirm(line: lineID("k1"))
        try cv.keep(bank.duty)
        try cv.remove(line: lineID("d1"))
        #expect(throws: ProposalError.confirmed) { try cv.letGo(line: lineID("k1")) }
        #expect(throws: ProposalError.removed) { try cv.letGo(line: lineID("d1")) }
        #expect(throws: ProposalError.unknownLine) { try cv.letGo(line: lineID("p1")) }
    }

    @Test("a duty of a job the CV no longer has is not offered, and cannot be kept")
    func jobGone() throws {
        var cv = written()
        let bank = try Bank(for: cv)
        cv.setSections(CVSections(skills: cv.sections.skills))
        #expect(shown(cv.readyLines(offered: bank.all)) == ["p1 gap", "k1 open"])
        #expect(throws: ProposalError.placeMissing) { try cv.keep(bank.duty) }
        #expect(cv.draft == nil)
    }

    @Test("a corrected line that waits shows the bank's new words with the person's answer; a ticked one does not")
    func corrected() throws {
        var cv = written()
        let bank = try Bank(for: cv)
        try cv.keep(bank.gapped)
        try cv.fillGap("years", inLine: lineID("p1"), with: "4")
        try cv.keep(bank.skill)
        try cv.confirm(line: lineID("k1"))
        let now = [offered("p1", [.text("In cucina da "), .gap(years), .text(".")], from: bankCorrected),
                   offered("k1", at: .skills, [.text("Scorte")], from: bankCorrected)]
        let lines = cv.readyLines(offered: now)
        #expect(lines.map(\.proposal.text) == ["In cucina da 4 anni.", "Gestione delle scorte"])
        #expect(shown(lines) == ["p1 open", "k1 taken: Gestione delle scorte"])
        try cv.keep(now[0])
        try cv.confirm(line: lineID("p1"))
        #expect(cv.personal.summary == "Cuoca da dieci anni.\nIn cucina da 4 anni.")
        #expect(cv.draft?.records.last?.form == bankCorrected)
        expectSavable(cv)
    }

    @Test("an answer the person emptied stays empty while the line comes from the same file")
    func emptiedAnswer() throws {
        var cv = written()
        let line = offered("p1", [.text("In cucina da "), .answer(years, "9"), .text(".")])
        try cv.keep(line)
        try cv.fillGap("years", inLine: lineID("p1"), with: "")
        #expect(shown(cv.readyLines(offered: [line])) == ["p1 waiting"])
        let corrected = offered("p1", line.pieces, from: bankCorrected)
        #expect(shown(cv.readyLines(offered: [corrected])) == ["p1 open"])
    }

    @Test("keeping a line that is ticked changes nothing")
    func keepingATakenLine() throws {
        var cv = written()
        let bank = try Bank(for: cv)
        try cv.keep(bank.skill)
        try cv.confirm(line: lineID("k1"))
        let ticked = cv
        try cv.keep(bank.skill)
        #expect(cv == ticked)
    }

    // MARK: The person's own words

    @Test("the person's words take the place of a ticked line, which is then theirs; undoing ticks it again")
    func rewriteTicked() throws {
        var cv = written()
        let bank = try Bank(for: cv)
        try cv.keep(bank.duty)
        try cv.confirm(line: lineID("d1"))
        var sections = cv.sections
        sections.experiences[0].description += "\nPane."
        cv.setSections(sections)
        let ticked = cv
        let rewritten = try #require(try rewriting(&cv, lineID("d1"), as: "  Preparo i pasti\nogni giorno. "))
        #expect(cv.sections.experiences[0].description == "Primi piatti.\nPreparo i pasti ogni giorno.\nPane.")
        #expect(cv.draft?.records.isEmpty == true && cv.draft?.handled == [lineID("d1")])
        expectSavable(cv)
        try cv.undo(rewritten)
        #expect(cv == ticked)
    }

    @Test("the person's words for a line that waits enter the CV, its gaps unanswered; undoing offers the line again")
    func rewriteWaiting() throws {
        var cv = written()
        let bank = try Bank(for: cv)
        try cv.keep(bank.gapped)
        let waiting = cv
        let rewritten = try #require(try rewriting(&cv, lineID("p1"), as: "Cucino per cento persone."))
        #expect(cv.personal.summary == "Cuoca da dieci anni.\nCucino per cento persone.")
        #expect(shown(cv.readyLines(offered: [bank.gapped])) == ["p1 gap"])
        expectSavable(cv)
        try cv.undo(rewritten)
        #expect(cv == waiting)
    }

    @Test("words the CV has already are not written twice, and undoing leaves the person's own line there")
    func rewriteAsALineTheCVHas() throws {
        var cv = written()
        let bank = try Bank(for: cv)
        try cv.keep(bank.skill)
        let rewritten = try #require(try rewriting(&cv, lineID("k1"), as: "HACCP"))
        #expect(cv.sections.skills.map(\.name) == ["HACCP"])
        try cv.undo(rewritten)
        #expect(cv.sections.skills.map(\.name) == ["HACCP"])
        #expect(shown(cv.readyLines(offered: [bank.skill])) == ["k1 open"])
    }

    @Test("a ticked line the person also wrote themselves is theirs once changed: no record claims the other one")
    func rewriteWithATwin() throws {
        var cv = written()
        let bank = try Bank(for: cv)
        try cv.keep(bank.skill)
        try cv.confirm(line: lineID("k1"))
        var sections = cv.sections
        sections.skills.append(Skill(name: "Gestione delle scorte"))
        cv.setSections(sections)
        try cv.rewrite(line: lineID("k1"), as: "Scorte")
        #expect(cv.draft?.records.isEmpty == true && cv.draft?.handled == [lineID("k1")])
    }

    @Test("a line left in its own words is ticked when it waits, and stays ticked when it was")
    func rewriteWithTheSameWords() throws {
        var cv = written()
        let bank = try Bank(for: cv)
        try cv.keep(bank.skill)
        try cv.rewrite(line: lineID("k1"), as: "Gestione delle scorte ")
        #expect(shown(cv.readyLines(offered: [bank.skill])) == ["k1 taken: Gestione delle scorte"])
        let ticked = cv
        try cv.rewrite(line: lineID("k1"), as: "Gestione delle scorte")
        #expect(cv == ticked)
    }

    @Test("blank words, words over the limit, a removed line and one never kept are refused and change nothing")
    func rewriteRefused() throws {
        var cv = written()
        let bank = try Bank(for: cv)
        try cv.keep(bank.skill)
        try cv.keep(bank.duty)
        try cv.confirm(line: lineID("d1"))
        try cv.keep(bank.gapped)
        try cv.remove(line: lineID("p1"))
        let before = cv
        let long = String(repeating: "a", count: CVLimits.maxTextCharacters)
        #expect(throws: ProposalError.emptyText) { try cv.rewrite(line: lineID("k1"), as: " \n ") }
        #expect(throws: ProposalError.lineTooLong) { try cv.rewrite(line: lineID("k1"), as: long + "a") }
        #expect(throws: ProposalError.lineTooLong) { try cv.rewrite(line: lineID("d1"), as: long) }
        #expect(throws: ProposalError.removed) { try cv.rewrite(line: lineID("p1"), as: "Cucino.") }
        #expect(throws: ProposalError.unknownLine) { try cv.rewrite(line: lineID("x9"), as: "Cucino.") }
        #expect(cv == before)
    }

    @Test("words the person changed again in the CV are not undone")
    func undoAfterAnotherChange() throws {
        var cv = written()
        let bank = try Bank(for: cv)
        try cv.keep(bank.skill)
        let rewritten = try #require(try rewriting(&cv, lineID("k1"), as: "Scorte"))
        var sections = cv.sections
        sections.skills[1].name = "Magazzino"
        cv.setSections(sections)
        let before = cv
        #expect(throws: ProposalError.unknownLine) { try cv.undo(rewritten) }
        #expect(cv == before)
    }

    // MARK: What the person added

    @Test("a ticked skill the person gave a level is theirs: taking it back leaves it there",
          arguments: [false, true])
    func skillWithALevel(readFromTheStore: Bool) throws {
        var cv = written()
        let bank = try Bank(for: cv)
        try cv.keep(bank.skill)
        try cv.confirm(line: lineID("k1"))
        let ticked = cv
        var sections = cv.sections
        sections.skills[1].level = SkillLevel(4)
        cv.setSections(sections)
        if readFromTheStore { try cv.setDraft(try #require(ticked.draft)) }
        do throws(ProposalError) { try cv.unconfirm(line: lineID("k1")) } catch { #expect(error == .unknownLine) }
        #expect(cv.sections.skills.map(\.name) == ["HACCP", "Gestione delle scorte"])
        #expect(cv.sections.skills[1].level == SkillLevel(4))
        #expect(cv.draft?.handled == [lineID("k1")])
        expectSavable(cv)
    }

    @Test("undoing any change of a line gives the CV exactly as it was, whatever the line was before")
    func undoIsExact() throws {
        let start = written()
        let bank = try Bank(for: start)
        var ticked = start
        for line in [bank.skill, bank.duty] {
            try ticked.keep(line)
            try ticked.confirm(line: line.line.id)
        }
        var sections = ticked.sections
        sections.skills.append(Skill(name: "Menu"))
        sections.experiences[0].description += "\nPane."
        ticked.setSections(sections)
        try ticked.keep(bank.gapped)
        var own = start
        let haccp = offered("k2", at: .skills, [.text("HACCP")])
        try own.keep(haccp)
        try own.confirm(line: haccp.line.id)

        typealias Operation = (inout CV) throws(ProposalError) -> Void
        func undone(_ cv: CV, _ line: LineProposal, _ operation: Operation,
                    sourceLocation: SourceLocation = #_sourceLocation) throws {
            var changed = cv
            let change = try #require(try changed.changeLine(line.line.id, offered: line, by: operation),
                                      sourceLocation: sourceLocation)
            #expect(changed != cv, sourceLocation: sourceLocation)
            expectSavable(changed, sourceLocation: sourceLocation)
            try changed.undo(change)
            #expect(changed == cv, sourceLocation: sourceLocation)
        }
        for line in [bank.skill, bank.duty] {
            let id = line.line.id
            try undone(start, line) { cv throws(ProposalError) in try cv.confirm(line: id) }
            try undone(start, line) { cv throws(ProposalError) in try cv.takeOff(line: id, offered: line) }
            try undone(start, line) { cv throws(ProposalError) in try cv.rewrite(line: id, as: "Mio") }
            try undone(ticked, line) { cv throws(ProposalError) in try cv.unconfirm(line: id) }
            try undone(ticked, line) { cv throws(ProposalError) in try cv.rewrite(line: id, as: "Mio") }
        }
        let gap = bank.gapped.line.id
        for cv in [start, ticked] {
            try undone(cv, bank.gapped) { cv throws(ProposalError) in try cv.fillGap("years", inLine: gap, with: "4") }
            try undone(cv, bank.gapped) { cv throws(ProposalError) in try cv.takeOff(line: gap, offered: nil) }
        }
        try undone(ticked, bank.gapped) { cv throws(ProposalError) in try cv.letGo(line: gap) }
        try undone(own, haccp) { cv throws(ProposalError) in try cv.takeOff(line: haccp.line.id, offered: haccp) }
        try undone(own, haccp) { cv throws(ProposalError) in
            try cv.rewrite(line: haccp.line.id, offered: haccp, as: "Mio")
        }
        try undone(own, haccp) { cv throws(ProposalError) in try cv.letGo(line: haccp.line.id) }
    }

    @Test("a skill given a level since its tick stays when the tick is undone, and the line is offered again")
    func undoAfterALevel() throws {
        var cv = written()
        let bank = try Bank(for: cv)
        let change = try #require(try cv.changeLine(lineID("k1"), offered: bank.skill) { cv throws(ProposalError) in
            try cv.confirm(line: lineID("k1"))
        })
        var sections = cv.sections
        sections.skills[1].level = SkillLevel(4)
        cv.setSections(sections)
        try cv.undo(change)
        #expect(cv.sections.skills.map(\.level) == [nil, SkillLevel(4)])
        #expect(shown(cv.readyLines(offered: [bank.skill])) == ["k1 open"])
    }

    // MARK: The job of the duties

    @Test("the latest job is one still running, else the one that ended last, else the first")
    func latestJob() throws {
        func latest(_ periods: [Period?]) -> Int? {
            let jobs = periods.map { Experience(role: "Cuoca", company: "", period: $0) }
            let cv = CV(id: id1, sections: CVSections(experiences: jobs))
            return cv.sections.experiences.firstIndex { $0.id == cv.sections.latestJob }
        }
        func period(_ start: Int, _ end: PeriodEnd) throws -> Period {
            let date = try #require(PartialDate(year: start))
            return try #require(Period(start: date, end: end))
        }
        let old = try period(2010, .date(try #require(PartialDate(year: 2015))))
        let recent = try period(2008, .date(try #require(PartialDate(year: 2020))))
        #expect(latest([old, recent, nil]) == 1)
        #expect(latest([old, try period(2009, .current), recent]) == 1)
        #expect(latest([old, try period(2018, .unknown)]) == 1)
        #expect(latest([nil, nil]) == 0)
        #expect(latest([]) == nil)
    }

    // MARK: The editor's copy

    @Test("storing the editor's copy keeps the lines as the person left them there, with the text they belong to")
    func holdingTheEditorsLines() throws {
        let stored = written()
        let bank = try Bank(for: stored)
        var edited = stored
        try edited.keep(bank.skill)
        try edited.confirm(line: lineID("k1"))
        try edited.keep(bank.duty)
        try edited.remove(line: lineID("d1"))
        let held = stored.holding(contentOf: edited)
        #expect(held.sections == edited.sections && held.draft == edited.draft)
        expectSavable(held)
    }
}
