// This file imports nothing of the domain or the application layer, and not `@testable`: what it uses is what a view
// sees.
import Testing
import PrestoCVPresentation

/// Every public member of the page of the ready lines, each with its type spelled out. It compiles only while each type
/// is one a view may see.
@MainActor
func useEveryPublicMember(of page: ReadyLinesViewModel, job: RowID) async {
    if case .lines(let heading) = page.status as ReadyLinesStatus {
        let _: String = heading.trade
        let _: [Bool] = [heading.isCloseTrade, heading.isInAnotherLanguage]
        let _: [String] = heading.unanswered
        let _: Bool = heading.needsAJob
    }
    for answer: ReadyLinesAnswer in page.answers + [page.reopened].compactMap(\.self) {
        let _: [String] = [answer.id, answer.question]
        let _: (Bool, Bool, Int) = (answer.holds, answer.isRequired, answer.toCheck)
        page.reopen(answer)
    }
    let _: EntryYears? = page.jobs.first?.years
    let count: ReadyLinesCount = page.count
    let _: [Int] = [count.offered, count.inTheCV, count.waiting]
    let _: RowID? = page.job
    let _: Bool = page.asksForTheJob
    let _: ReadyLineChange? = page.undoable
    let _: ReadyLineID? = page.problem?.line
    let _: ReadyLineProblem.Code? = page.problem?.code
    let _: ReadyLineID? = page.firstWaiting
    let card: ReadyLinesCard? = page.card
    let bar: ReadyLinesBarLine = page.barLine
    let _: Int? = card?.offered
    let _: ReadyLinesProgress? = card?.progress
    let _: ReadyLinesProgress = page.progress
    let _: [Bool] = [page.isCardClosed, page.isInTheMenu, page.needsAJob, page.hasCuratedLines]
    let _: [Bool] = [page.hasMachineTranslations, page.showsNothing, page.hasNoLines]
    let _: String? = page.qualificationQuestion
    let _: [ReadyLineRow.Source.Origin] = page.credits
    let _: ReadyLinesOccasion = page.occasion
    for choice in page.jobs as [ReadyLinesJob] {
        let _: RowID = choice.id
        let _: String? = choice.name
    }
    for section in page.sections as [ReadyLinesSection] {
        let _: [[ReadyLineRow]] = [section.curated, section.open]
        let _: [Int] = [section.more, section.inTheCV, section.total]
        let _: Bool = section.headsTheOpenLines
        page.showAll(section.id as ReadyLinesSection.Kind)
    }
    page.closeCard()
    page.open()
    page.review()
    let _: ReadyLineID? = page.lineToShow
    page.lineWasShown()
    await page.load()
    await page.answer("haccp", holds: true)
    await page.pickJob(job)
    for row in page.rows as [ReadyLineRow] {
        let _: ReadyLineRow.Place = row.place
        let _: ReadyLineRow.Standing = row.standing
        let _: ReadyLineRow.Basis = row.basis
        let _: [ReadyLineRow.Piece] = row.pieces
        let _: [Bool] = [row.hasGap, row.showsAsAChip]
        let source: ReadyLineRow.Source? = row.source
        let _: ReadyLineRow.Source.Origin? = source?.origin
        let _: [Bool?] = [source?.isCurated, source?.isMachineTranslated]
        for field in row.fields as [ReadyLineField] {
            let _: [String] = [field.id, field.question ?? ""]
            let _: Bool = field.isNumber
            page.type("", in: field.id, of: row.id)
            let _: String = page.typed(field.id, of: row.id)
        }
        let _: Bool = page.canPutIn(row.id)
        let _: [String]? = page.otherJob(of: row)?.title
        await page.putIn(row.id)
        await page.tap(row.id)
        await page.tap(row.id)
        await page.tick(row.id)
        await page.fill("years", of: row.id, with: "4")
        await page.edit(row.id, as: "Cucina")
        await page.untick(row.id)
        await page.remove(row.id)
        let undone: [ReadyLineID] = await page.undo()
        let _: ReadyLinesSpot = page.spot(afterUndoing: undone, onScreen: [row.id])
    }
}

@MainActor
@Suite("Ready lines public surface")
struct ReadyLinesSurfaceTests {
    @Test("The ready lines' API holds no domain type: this file uses all of it importing only the presentation")
    func noDomainType() async throws {
        let world = Editing()
        let editor = world.editor(.blank)
        await editor.load()
        let bank = OfferingFake()
        bank.offers { job, _ in CookLines.offer(CookLines.all(job: job)) }
        let page = ReadyLinesViewModel(editor: editor, offering: bank)
        editor.addRow(to: .experiences)
        await useEveryPublicMember(of: page, job: editor.content.experiences[0].id)
        #expect(page.rows.count == 3, "each removal was undone")
    }
}
