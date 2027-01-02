import Foundation
import Testing
import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// The page of the ready lines beside an editor open on a stored CV with an old job, the latest one and a skill, and
/// the lines the person chose or ticked when phrases were ticked too.
@MainActor
struct Page {
    let world = Editing()
    let bank = OfferingFake()
    let stored: CV
    let editor: EditorViewModel
    let clipboard = ClipboardSpy()
    let page: ReadyLinesViewModel

    /// - Parameters:
    ///   - waiting: The lines with a gap the CV keeps, for the latest job where they are duties.
    ///   - ticked: The phrases the person ticked, which are in the CV.
    init(jobs: [Experience]? = nil, waiting: [LineProposal] = [], ticked: [LineProposal] = [],
         duties: (EntryID) -> [LineProposal] = { _ in [] }) async throws {
        func period(_ year: Int, _ end: PeriodEnd) throws -> Period {
            let start = try #require(PartialDate(year: year))
            return try #require(Period(start: start, end: end))
        }
        let both = [Experience(role: "Aiuto cuoca", company: "Mensa", period: try period(2010, .unknown)),
                    Experience(role: "Cuoca", company: "Trattoria", period: try period(2018, .current),
                               description: "Primi piatti.")]
        var cv = CV(id: world.editing.ids.next(), title: "Cucina", personal: PersonalDetails(fullName: "Mara Ellison"),
                    sections: CVSections(experiences: jobs ?? both, skills: [Skill(name: "HACCP")]))
        for line in waiting + (cv.sections.experiences.last?.id.map(duties) ?? []) { try cv.keep(line) }
        for line in ticked {
            try cv.keep(line)
            try cv.confirm(line: line.line.id)
        }
        stored = try await world.editing.store.create(cv)
        editor = await world.editor(on: stored)
        page = ReadyLinesViewModel.over(bank, beside: editor, clipboard: clipboard)
        bank.offers { _ in CookLines.offer() }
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

    @Test("the skills are listed as offered and nothing of them is in the CV or in the store")
    func offered() async throws {
        let page = try await Page()
        #expect(page.standings == [.offered, .offered, .offered])
        #expect(page.page.count == ReadyLinesCount(inTheCV: 0, waiting: 0))
        #expect(page.page.status == .lines(
            ReadyLinesHeading(trade: "Cuoca", isCloseTrade: false, isInAnotherLanguage: false, unanswered: [])))
        #expect(try page.row("k1").source
            == ReadyLineRow.Source(origin: .prestoCV, isCurated: true, isMachineTranslated: false))
        #expect(try await page.inStore() == page.stored)
        #expect(page.world.editing.writeCount == 0)
    }

    @Test("an unanswered qualification is asked with no line, and the answer reads the lines again")
    func qualification() async throws {
        let page = try await Page()
        page.bank.offers { told in
            told["haccp"] == nil ? .asks(qualification: "haccp", trade: "Cuoca") : CookLines.offer()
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
        page.bank.offers { _ in .none }
        let late = Task { await page.page.load() }
        await waitUntil("the first read") { await page.bank.gate.waiting == 1 }
        page.bank.offers { _ in CookLines.offer() }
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
        page.bank.offers { _ in .none }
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
        #expect(page.page.count == ReadyLinesCount(inTheCV: 1, waiting: 0))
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
        await page.page.tick(try page.id("k1"))
        page.editor.type(\.title, "Cucina 2")
        #expect(page.skills == ["HACCP", "Gestione delle scorte"])
        let stored = try await page.inStore()
        #expect(stored.title == "Cucina 2" && stored.personal.fullName == "Mara E.")
        #expect(stored.personal.summary == "Cuoca curiosa.")
        #expect(stored.sections.skills.map(\.name) == ["HACCP", "Gestione delle scorte"])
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

    @Test("a phrase of a CV made when phrases were ticked waits for its value, and enters the CV once it has it")
    func gap() async throws {
        let page = try await Page(waiting: [CookLines.years])
        let line = try page.id("p1")
        #expect(try page.row("p1").standing == .waitsForValue && page.page.firstWaiting == line)
        #expect(page.page.count == ReadyLinesCount(inTheCV: 0, waiting: 1))
        await page.page.tick(line)
        #expect(page.editor.content.summary.isEmpty && page.page.problem == nil, "without a value nothing goes in")
        await page.page.fill("years", of: line, with: "4")
        #expect(page.editor.content.summary.isEmpty, "a value alone does not put the phrase in the CV")
        await page.page.tick(line)
        #expect(page.editor.content.summary == "Cucina da 4 anni.")
        #expect(page.page.firstWaiting == nil)
    }

    @Test("a phrase ticked before stays in the CV with its record, as the person's text: the page does not list it")
    func tickedBefore() async throws {
        let page = try await Page(ticked: [CookLines.sentence])
        #expect(page.editor.content.summary == "Cucina di casa.")
        #expect(page.standings == [.offered, .offered, .offered])
        #expect(page.page.count == ReadyLinesCount(inTheCV: 0, waiting: 0))
        await page.page.tick(try page.id("k1"))
        let stored = try await page.inStore()
        #expect(stored.personal.summary == "Cucina di casa.")
        #expect(stored.draft?.records.map(\.line.id.value) == ["p3", "k1"])
    }

    @Test("letting a phrase that waits go takes it off the page, and nothing of it stays in the CV, until it is undone")
    func lettingAGapGo() async throws {
        let page = try await Page(waiting: [CookLines.years])
        let line = try page.id("p1")
        await page.page.tap(line)
        #expect(!page.page.rows.map(\.id).contains(line))
        #expect(page.editor.shownCV?.draft == nil && page.editor.exportSnapshot()?.linesWaiting == 0)
        await page.page.undo()
        #expect(try page.row("p1").standing == .waitsForValue)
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
        page.bank.offers { _ in .none }
        await page.page.load()
        await page.page.tick(try page.id("k2"))
        #expect(page.page.problem == ReadyLineProblem(line: try page.id("k2"), code: .gone))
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

    @Test("a line with a gap never chosen is only offered again once its removal, or the person's words, are undone",
          arguments: [false, true])
    func undoOnALineNeverChosen(editing: Bool) async throws {
        let page = try await Page()
        page.bank.offers { _ in CookLines.offer([CookLines.gappedSkill]) }
        await page.page.load()
        let line = try page.id("k9"), before = page.editor.shownCV
        if editing { await page.page.edit(line, as: "Impasti.") } else { await page.page.remove(line) }
        await page.page.undo()
        #expect(try page.row("k9").standing == .offered)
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
        let page = try await Page(waiting: [CookLines.twoGaps])
        let line = try page.id("p2")
        await page.page.fill("employer", of: line, with: "Osteria")
        let filled = try page.row("p2")
        await page.page.untick(line)
        #expect(!page.page.rows.map(\.id).contains(line))
        await page.page.undo()
        #expect(try page.row("p2") == filled)
        await page.page.fill("employer", of: line, with: " ")
        #expect(try page.row("p2").fields.count == 2)
        await page.page.undo()
        #expect(try page.row("p2") == filled)
    }

    @Test("undoing a no gives back each line it can: one whose job went meanwhile is told, and the others return")
    func undoOfANoAfterAJobWent() async throws {
        let page = try await Page(waiting: [CookLines.twoGaps]) { [CookLines.gappedDuty(job: $0)] }
        let summary = try page.id("p2"), duty = try page.id("d2")
        page.bank.offers { told in
            told["haccp"] == false ? CookLines.offer(reserved: [summary.line, duty.line]) : CookLines.offer()
        }
        await page.page.load()
        await page.page.fill("employer", of: summary, with: "Osteria")
        let filled = try page.row("p2")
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
        let page = try await Page(waiting: [CookLines.twoGaps])
        let line = try page.id("p2")
        await page.page.fill("years", of: line, with: "4")
        var other = try await page.inStore()
        try other.fillGap("years", inLine: line.line, with: "9")
        _ = try await page.world.editing.store.update(other)
        await page.page.untick(line)
        await page.editor.saveNow()
        #expect(page.editor.saveStatus == .conflict)
        await page.editor.reload()
        let reloaded = try page.row("p2")
        #expect(reloaded.pieces.contains(.answer(token: "years", value: "9", printed: "9 anni")))
        #expect(page.page.undoable == nil)
        await page.page.undo()
        #expect(page.page.rows.first { $0.id == line }?.pieces == reloaded.pieces)
    }

    // MARK: The export

    @Test("each line the export counts is one the page shows, before the list is read and after")
    func everyCountedLineIsShown() async throws {
        let page = try await Page(waiting: [CookLines.years])
        let line = try page.id("p1")
        let editor = await page.world.editor(on: page.stored), bank = OfferingFake()
        let again = ReadyLinesViewModel.over(bank, beside: editor)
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
        let page = try await Page(waiting: [CookLines.years])
        let line = try page.id("p1"), reserved = Set([line.line, try page.id("k1").line])
        await page.page.tick(try page.id("k1"))
        page.bank.offers { told in
            guard let holds = told["haccp"] else { return .asks(qualification: "haccp", trade: "Cuoca") }
            return holds ? CookLines.offer()
                : CookLines.offer(CookLines.skills.filter { !reserved.contains($0.line.id) }, reserved: reserved)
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
        #expect(try await Page().editor.exportSnapshot()?.linesWaiting == 0)
        let page = try await Page(waiting: [CookLines.years])
        #expect(page.editor.exportSnapshot()?.linesWaiting == 1)
        let again = await page.world.editor(on: page.stored)
        #expect(again.exportSnapshot()?.linesWaiting == 1, "also in an editor that read no list")
        await page.page.fill("years", of: try page.id("p1"), with: "4")
        #expect(page.editor.exportSnapshot()?.linesWaiting == 0)
    }

    @Test("the export sheet shows the lines that wait, and exports the PDF without them")
    func exportSheet() async throws {
        let world = SheetWorld()
        try world.cv.keep(CookLines.years)
        let sheet = world.sheet()
        #expect(sheet.linesWaiting == 0)
        sheet.start()
        await world.passThePause(thenExports: 1)
        await waitUntil("the PDF") { sheet.documentID != nil }
        #expect(sheet.linesWaiting == 1)
    }
}
