import Foundation
import Testing
import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// The page of the ready lines beside an editor open on a stored CV with an old job, the latest one and a skill.
@MainActor
struct Page {
    let world = Editing()
    let bank = OfferingFake()
    let stored: CV
    let editor: EditorViewModel
    let page: ReadyLinesViewModel

    init(jobs: [Experience]? = nil) async throws {
        func period(_ year: Int, _ end: PeriodEnd) throws -> Period {
            let start = try #require(PartialDate(year: year))
            return try #require(Period(start: start, end: end))
        }
        let both = [Experience(role: "Aiuto cuoca", company: "Mensa", period: try period(2010, .unknown)),
                    Experience(role: "Cuoca", company: "Trattoria", period: try period(2018, .current),
                               description: "Primi piatti.")]
        stored = try await world.editing.store.create(
            CV(id: world.editing.ids.next(), title: "Cucina", personal: PersonalDetails(fullName: "Mara Ellison"),
               sections: CVSections(experiences: jobs ?? both, skills: [Skill(name: "HACCP")])))
        editor = await world.editor(on: stored)
        page = ReadyLinesViewModel(editor: editor, offering: bank)
        bank.offers { job, _ in CookLines.offer(CookLines.all(job: job), withoutAJob: job == nil ? 1 : 0) }
        await page.load()
    }

    /// The page once a line was ticked that the CV had in the person's own skill, with a level.
    static func withOwnSkill() async throws -> Page {
        let page = try await Page()
        var form = page.editor.content
        form.skills[0].name = "Gestione delle scorte"
        form.skills[0].level = 4
        page.editor.content = form
        await page.page.tick(try page.id("k1"))
        return page
    }

    func id(_ line: String) throws -> ReadyLineID { ReadyLineID(line: try #require(LineID(line))) }

    func row(_ line: String) throws -> ReadyLineRow {
        let id = try id(line)
        return try #require(page.rows.first { $0.id == id })
    }

    var standings: [ReadyLineRow.Standing] { page.rows.map(\.standing) }
    var skills: [String] { editor.content.skills.map(\.name) }

    /// The CV in the store once what the editor shows is written.
    func inStore() async throws -> CV {
        await editor.saveNow()
        return try await world.editing.inStore(stored.id)
    }
}

@MainActor
@Suite("#720 · the page of the ready lines")
struct ReadyLinesViewModelTests {
    // MARK: What is offered

    @Test("the lines are listed as offered and nothing of them is in the CV or in the store")
    func offered() async throws {
        let page = try await Page()
        #expect(page.standings == [.offered, .offered, .offered])
        #expect(page.page.count == ReadyLinesCount(offered: 3, inTheCV: 0, waiting: 0))
        #expect(page.page.status
            == .lines(ReadyLinesHeading(trade: "Cuoca", isCloseTrade: false, isInAnotherLanguage: false, unanswered: [],
                                        needsAJob: false)))
        #expect(try page.row("p1").hasGap && page.row("p1").source
            == ReadyLineRow.Source(origin: .prestoCV, isCurated: true, isMachineTranslated: false))
        #expect(try await page.inStore() == page.stored)
        #expect(page.world.editing.writeCount == 0)
    }

    @Test("the duties go in the latest job until the person picks another, and one already taken stays in its job")
    func jobOfTheDuties() async throws {
        let page = try await Page()
        let rows = page.editor.content.experiences.map(\.id)
        #expect(page.page.job == rows[1] && page.page.asksForTheJob)
        #expect(try page.row("d1").place == .job(rows[1]))
        await page.page.pickJob(rows[0])
        #expect(page.page.job == rows[0])
        #expect(try page.row("d1").place == .job(rows[0]))
        await page.page.tick(try page.id("d1"))
        await page.page.pickJob(rows[1])
        #expect(try page.row("d1").place == .job(rows[0]))
        #expect(page.editor.content.experiences.map(\.description) == ["Preparazione dei pasti.", "Primi piatti."])
    }

    @Test("with no job the page says that the duties wait for one")
    func noJob() async throws {
        let page = try await Page(jobs: [])
        #expect(page.page.job == nil && !page.page.asksForTheJob)
        #expect(page.page.status
            == .lines(ReadyLinesHeading(trade: "Cuoca", isCloseTrade: false, isInAnotherLanguage: false, unanswered: [],
                                        needsAJob: true)))
        #expect(page.bank.asked.map(\.job) == [nil])
    }

    @Test("an unanswered qualification is asked with no line, and the answer reads the lines again")
    func qualification() async throws {
        let page = try await Page()
        page.bank.offers { job, told in
            told["haccp"] == nil ? .asks(qualification: "haccp", trade: "Cuoca")
                : CookLines.offer(CookLines.all(job: job))
        }
        await page.page.load()
        #expect(page.page.status == .asksQualification("haccp", trade: "Cuoca"))
        #expect(page.page.rows.isEmpty)
        await page.page.answer("haccp", holds: true)
        #expect(page.bank.kept == [["haccp": true]] && page.bank.asked.last?.qualifications == [:])
        #expect(page.page.rows.count == 3)
    }

    @Test("a read that ends late does not replace the one asked for after it")
    func lateRead() async throws {
        let page = try await Page()
        await page.bank.gate.close()
        page.bank.offers { _, _ in .none }
        let late = Task { await page.page.load() }
        await waitUntil("the first read") { await page.bank.gate.waiting == 1 }
        page.bank.offers { job, _ in CookLines.offer(CookLines.all(job: job)) }
        let last = Task { await page.page.load() }
        await waitUntil("the second read") { await page.bank.gate.waiting == 2 }
        await page.bank.gate.releaseNewest()
        await last.value
        await page.bank.gate.open()
        await late.value
        #expect(page.page.rows.count == 3)
    }

    @Test("a line the bank withdrew goes from the page, and one in the CV stays")
    func withdrawn() async throws {
        let page = try await Page()
        await page.page.tick(try page.id("k1"))
        page.bank.offers { _, _ in .none }
        await page.page.load()
        #expect(page.page.rows.map(\.id) == [try page.id("k1")])
        #expect(page.page.status == .none)
        #expect(page.skills == ["HACCP", "Gestione delle scorte"])
    }

    // MARK: Ticking

    @Test("a tick puts the line in the form and in the store; unticking takes it out and the line stays on the page")
    func tickAndUntick() async throws {
        let page = try await Page()
        await page.page.tick(try page.id("k1"))
        #expect(page.skills == ["HACCP", "Gestione delle scorte"])
        #expect(try page.row("k1").standing == .inTheCV)
        #expect(page.page.count == ReadyLinesCount(offered: 3, inTheCV: 1, waiting: 0))
        let ticked = try await page.inStore()
        #expect(ticked.sections.skills.map(\.name) == ["HACCP", "Gestione delle scorte"])
        #expect(ticked.draft?.records.map(\.line.source) == ["prestocv"])
        await page.page.untick(try page.id("k1"))
        #expect(page.skills == ["HACCP"])
        #expect(try page.row("k1").standing == .offered)
        #expect(try await page.inStore().sections == page.stored.sections)
    }

    @Test("what the person types just before and after a tick stays, and is stored with it")
    func typingAroundATick() async throws {
        let page = try await Page()
        page.editor.type(\.fullName, "Mara E.")
        page.editor.type(\.summary, "Cuoca curiosa.")
        await page.page.tick(try page.id("d1"))
        page.editor.type(\.title, "Cucina 2")
        #expect(page.editor.content.experiences[1].description == "Primi piatti.\nPreparazione dei pasti.")
        let stored = try await page.inStore()
        #expect(stored.title == "Cucina 2" && stored.personal.fullName == "Mara E.")
        #expect(stored.personal.summary == "Cuoca curiosa.")
        #expect(stored.sections.experiences[1].description == "Primi piatti.\nPreparazione dei pasti.")
        #expect(stored.draft?.records.count == 1)
    }

    @Test("a tick keeps the look the person chose, and a look chosen after it keeps the tick")
    func tickAndLook() async throws {
        let page = try await Page()
        await page.editor.changeLook(to: EditorLook(design: "classic", palette: nil, fonts: nil), parts: [.design])
        await page.page.tick(try page.id("k1"))
        await page.editor.changeLook(to: EditorLook(design: "modern", palette: nil, fonts: nil), parts: [.design])
        #expect(page.editor.held?.design?.design == "modern")
        #expect(page.editor.held?.draft?.records.count == 1)
        let stored = try await page.inStore()
        #expect(stored.design?.design == "modern" && stored.draft?.records.count == 1)
    }

    @Test("a tick on a line with a gap waits, and enters the CV once its value is written and it is ticked again")
    func gap() async throws {
        let page = try await Page()
        let line = try page.id("p1")
        await page.page.tick(line)
        #expect(page.page.problem == nil && page.page.undoable == .chosen)
        #expect(try page.row("p1").standing == .waitsForValue)
        #expect(page.page.firstWaiting == line)
        #expect(page.page.count == ReadyLinesCount(offered: 3, inTheCV: 0, waiting: 1))
        #expect(page.editor.content.summary.isEmpty)
        await page.page.fill("years", of: line, with: "4")
        #expect(try page.row("p1").pieces
            == [.text("Cucina da "), .answer(token: "years", value: "4", printed: "4 anni"), .text(".")])
        #expect(page.editor.content.summary.isEmpty, "a value alone does not tick the line")
        await page.page.tick(line)
        #expect(page.editor.content.summary == "Cucina da 4 anni.")
        #expect(page.page.firstWaiting == nil)
    }

    @Test("unticking a line that waits lets it go, and nothing of it stays in the CV")
    func lettingAGapGo() async throws {
        let page = try await Page()
        await page.page.tick(try page.id("p1"))
        await page.page.untick(try page.id("p1"))
        #expect(try page.row("p1").standing == .offered)
        #expect(page.editor.shownCV?.draft == nil)
    }

    @Test("a line ticked, then changed or deleted in the editor, shows unticked, and the person's text stays")
    func changedInTheEditor() async throws {
        let page = try await Page()
        await page.page.tick(try page.id("k1"))
        var form = page.editor.content
        form.skills[1].name = "Scorte e ordini"
        page.editor.content = form
        #expect(try page.row("k1").standing == .offered)
        #expect(page.skills == ["HACCP", "Scorte e ordini"])
        await page.page.tick(try page.id("k1"))
        form = page.editor.content
        form.skills.removeLast()
        page.editor.content = form
        #expect(try page.row("k1").standing == .offered)
        let stored = try await page.inStore()
        #expect(stored.sections.skills.map(\.name) == ["HACCP", "Scorte e ordini"])
    }

    // MARK: Undoing

    @Test("each change is undone once: a tick, an untick, a removal and the person's own words")
    func undo() async throws {
        let page = try await Page()
        let line = try page.id("k1")
        await page.page.tick(line)
        #expect(page.page.undoable == .ticked)
        await page.page.undo()
        #expect(page.skills == ["HACCP"] && page.page.undoable == nil)
        await page.page.tick(line)
        await page.page.untick(line)
        #expect(page.page.undoable == .unticked)
        await page.page.undo()
        #expect(page.skills == ["HACCP", "Gestione delle scorte"])
        await page.page.edit(line, as: "Scorte e ordini")
        #expect(page.page.undoable == .edited && page.skills == ["HACCP", "Scorte e ordini"])
        #expect(try page.row("k1").standing == .offered)
        await page.page.undo()
        #expect(page.skills == ["HACCP", "Gestione delle scorte"])
        #expect(try page.row("k1").standing == .inTheCV)
        await page.page.untick(line)
        await page.page.remove(line)
        #expect(page.page.undoable == .removed && page.page.rows.count == 2)
        await page.page.undo()
        #expect(page.standings == [.offered, .offered, .offered])
        #expect(page.page.problem == nil)
    }

    @Test("a tick on words the CV had already is undone without taking the person's own line")
    func undoOfAnOwnLine() async throws {
        let page = try await Page()
        var form = page.editor.content
        form.skills[0].name = "Gestione delle scorte"
        page.editor.content = form
        await page.page.tick(try page.id("k1"))
        #expect(try page.row("k1").standing == .inTheCV)
        await page.page.undo()
        #expect(try page.row("k1").standing == .offered)
        #expect(page.skills == ["Gestione delle scorte"] && page.page.problem == nil)
    }

    @Test("a change that is refused says why, changes nothing, and the next one clears it")
    func problems() async throws {
        let page = try await Page()
        let line = try page.id("k1")
        await page.page.edit(line, as: "  ")
        #expect(page.page.problem == ReadyLineProblem(line: line, code: .blank))
        await page.page.edit(line, as: String(repeating: "a", count: CVLimits.maxTextCharacters + 1))
        #expect(page.page.problem == ReadyLineProblem(line: line, code: .tooLong))
        await page.page.untick(line)
        #expect(page.page.problem == nil)
        #expect(page.skills == ["HACCP"])
        await page.page.tick(line)
        await page.page.remove(line)
        #expect(page.page.problem == ReadyLineProblem(line: line, code: .inTheCV))
        page.bank.offers { _, _ in .none }
        await page.page.load()
        await page.page.tick(try page.id("d1"))
        #expect(page.page.problem == ReadyLineProblem(line: try page.id("d1"), code: .gone))
    }

    // MARK: Nothing the person wrote is lost

    @Test("a ticked skill the person gave a level stays when it is unticked")
    func levelThenUntick() async throws {
        let page = try await Page()
        await page.page.tick(try page.id("k1"))
        var form = page.editor.content
        form.skills[1].level = 4
        page.editor.content = form
        await page.page.untick(try page.id("k1"))
        #expect(page.skills == ["HACCP", "Gestione delle scorte"])
        #expect(page.editor.content.skills.last?.level == 4)
        #expect(try page.row("k1").standing == .offered && page.page.problem == nil)
    }

    @Test("a duty that waits for its value stays in its job when another is picked, and enters that one")
    func waitingDutyKeepsItsJob() async throws {
        let page = try await Page()
        page.bank.offers { job, _ in CookLines.offer(job.map { [CookLines.gappedDuty(job: $0)] } ?? []) }
        await page.page.load()
        let rows = page.editor.content.experiences.map(\.id), line = try page.id("d2")
        await page.page.pickJob(rows[0])
        await page.page.tick(line)
        await page.page.pickJob(rows[1])
        #expect(try page.row("d2").place == .job(rows[0]))
        await page.page.fill("meals", of: line, with: "cento persone")
        #expect(try page.row("d2").place == .job(rows[0]))
        await page.page.tick(line)
        #expect(page.editor.content.experiences.map(\.description) == ["Pasti per cento persone.", "Primi piatti."])
    }

    @Test("a line with a gap never chosen is only offered again once its removal, or the person's words, are undone",
          arguments: [false, true])
    func undoOnALineNeverChosen(editing: Bool) async throws {
        let page = try await Page()
        let line = try page.id("p1"), before = page.editor.shownCV
        if editing { await page.page.edit(line, as: "Cucino.") } else { await page.page.remove(line) }
        await page.page.undo()
        #expect(try page.row("p1").standing == .offered)
        #expect(page.editor.exportSnapshot()?.linesWaiting == 0)
        #expect(page.editor.shownCV == before)
    }

    @Test("editing a line the CV has in the person's own entry changes that entry, and is undone")
    func editingAnOwnLine() async throws {
        let page = try await Page.withOwnSkill()
        let line = try page.id("k1")
        await page.page.edit(line, as: "Scorte")
        #expect(page.page.problem == nil)
        #expect(page.skills == ["Scorte"] && page.editor.content.skills.map(\.level) == [4])
        await page.page.undo()
        #expect(page.skills == ["Gestione delle scorte"])
        #expect(try page.row("k1").standing == .inTheCV)
    }

    @Test("removing a line the CV has in the person's own entry takes it off the list alone, and is undone")
    func removingAnOwnLine() async throws {
        let page = try await Page.withOwnSkill()
        let line = try page.id("k1")
        await page.page.remove(line)
        #expect(page.page.problem == nil)
        #expect(page.page.rows.map(\.id).contains(line) == false)
        #expect(page.skills == ["Gestione delle scorte"] && page.editor.content.skills.map(\.level) == [4])
        await page.page.undo()
        #expect(try page.row("k1").standing == .inTheCV)
    }

    @Test("the values typed in a line that waits come back when letting it go is undone, and so does one taken out")
    func valuesComeBack() async throws {
        let page = try await Page()
        page.bank.offers { job, _ in CookLines.offer(job.map { [CookLines.gappedDuty(job: $0)] } ?? []) }
        await page.page.load()
        let line = try page.id("d2")
        await page.page.fill("meals", of: line, with: "cento persone")
        let filled = try page.row("d2")
        await page.page.untick(line)
        #expect(try page.row("d2").hasGap)
        await page.page.undo()
        #expect(try page.row("d2") == filled)
        await page.page.fill("meals", of: line, with: " ")
        #expect(try page.row("d2").hasGap)
        await page.page.undo()
        #expect(try page.row("d2") == filled)
    }

    @Test("undoing a no gives back each line it can: one whose job went meanwhile is told, and the others return")
    func undoOfANoAfterAJobWent() async throws {
        let page = try await Page()
        let summary = try page.id("p1"), duty = try page.id("d2")
        page.bank.offers { job, told in
            let lines = CookLines.all(job: nil) + (job.map { [CookLines.gappedDuty(job: $0)] } ?? [])
            return told["haccp"] == false ? CookLines.offer([], reserved: Set(lines.map(\.line.id)))
                : CookLines.offer(lines)
        }
        await page.page.load()
        await page.page.fill("meals", of: duty, with: "cento persone")
        await page.page.fill("years", of: summary, with: "4")
        let filled = try page.row("p1")
        await page.page.answer("haccp", holds: false)
        #expect(page.page.undoable == .letGo(2))
        var form = page.editor.content
        form.experiences.remove(at: 1)
        page.editor.content = form
        await page.page.undo()
        #expect(page.page.rows.first { $0.id == summary }?.pieces == filled.pieces)
        #expect(page.page.problem == ReadyLineProblem(line: duty, code: .gone))
    }

    @Test("reloading the CV after a conflict leaves nothing to undo: the line stays as the store has it")
    func reloadClearsTheUndo() async throws {
        let page = try await Page()
        let line = try page.id("p1")
        await page.page.fill("years", of: line, with: "4")
        var other = try await page.inStore()
        try other.fillGap("years", inLine: line.line, with: "9")
        _ = try await page.world.editing.store.update(other)
        await page.page.untick(line)
        await page.editor.saveNow()
        #expect(page.editor.saveStatus == .conflict)
        await page.editor.reload()
        let reloaded = try page.row("p1")
        #expect(reloaded.pieces.contains(.answer(token: "years", value: "9", printed: "9 anni")))
        #expect(page.page.undoable == nil)
        await page.page.undo()
        #expect(page.page.rows.first { $0.id == line }?.pieces == reloaded.pieces)
    }

    // MARK: The export

    @Test("each line the export counts is one the page shows, before the list is read and after, also once withdrawn")
    func everyCountedLineIsShown() async throws {
        let page = try await Page()
        let line = try page.id("p1")
        await page.page.tick(line)
        await page.editor.saveNow()
        let editor = await page.world.editor(on: page.stored), bank = OfferingFake()
        let again = ReadyLinesViewModel(editor: editor, offering: bank)
        #expect(editor.exportSnapshot()?.linesWaiting == 1 && again.firstWaiting == line)
        await again.load()
        #expect(again.status == .none)
        #expect(editor.exportSnapshot()?.linesWaiting == 1 && again.firstWaiting == line)
        await again.fill("years", of: line, with: "4")
        await again.tick(line)
        #expect(editor.content.summary == "Cucina da 4 anni.")
        #expect(editor.exportSnapshot()?.linesWaiting == 0 && again.firstWaiting == nil)
    }

    @Test("a no to a qualification lets go of its lines that wait, from the page and from the count, and is undone")
    func refusedQualification() async throws {
        let page = try await Page()
        let line = try page.id("p1"), reserved = Set([try #require(LineID("p1")), try #require(LineID("k1"))])
        await page.page.fill("years", of: line, with: "4")
        await page.page.fill("years", of: line, with: "")
        await page.page.tick(try page.id("k1"))
        page.bank.offers { job, told in
            guard let holds = told["haccp"] else { return .asks(qualification: "haccp", trade: "Cuoca") }
            let all = CookLines.all(job: job)
            return holds ? CookLines.offer(all)
                : CookLines.offer(all.filter { !reserved.contains($0.line.id) }, reserved: reserved)
        }
        await page.page.load()
        #expect(page.page.firstWaiting == line, "shown while the question waits")
        #expect(page.editor.exportSnapshot()?.linesWaiting == 1)
        await page.page.answer("haccp", holds: false)
        #expect(page.page.firstWaiting == nil && page.page.undoable == .letGo(1))
        #expect(page.editor.exportSnapshot()?.linesWaiting == 0)
        #expect(try page.row("k1").standing == .inTheCV, "a line in the CV stays as the person has it")
        await page.page.undo()
        #expect(page.page.status == .asksQualification("haccp", trade: "Cuoca"))
        #expect(page.page.firstWaiting == line)
        #expect(page.editor.exportSnapshot()?.linesWaiting == 1)
    }

    @Test("the export counts only the lines chosen that wait for a value, never those not ticked")
    func exportCount() async throws {
        let page = try await Page()
        #expect(page.editor.exportSnapshot()?.linesWaiting == 0)
        await page.page.tick(try page.id("p1"))
        #expect(page.editor.exportSnapshot()?.linesWaiting == 1)
        await page.editor.saveNow()
        let again = await page.world.editor(on: page.stored)
        #expect(again.exportSnapshot()?.linesWaiting == 1, "also in an editor that read no list")
        await page.page.fill("years", of: try page.id("p1"), with: "4")
        #expect(page.editor.exportSnapshot()?.linesWaiting == 0)
    }

    @Test("the export sheet shows the lines that wait, and exports the PDF without them")
    func exportSheet() async throws {
        let world = SheetWorld()
        let waiting = try #require(CookLines.all(job: nil).first)
        try world.cv.keep(waiting)
        let sheet = world.sheet()
        #expect(sheet.linesWaiting == 0)
        sheet.start()
        await world.passThePause(thenExports: 1)
        await waitUntil("the PDF") { sheet.documentID != nil }
        #expect(sheet.linesWaiting == 1)
    }
}
