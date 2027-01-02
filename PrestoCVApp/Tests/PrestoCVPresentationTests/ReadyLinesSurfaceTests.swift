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
    }
    for answer: ReadyLinesAnswer in page.answers + [page.reopened].compactMap(\.self) {
        let _: [String] = [answer.id, answer.question]
        let _: (Bool, Bool, [String]) = (answer.holds, answer.isRequired, answer.toCheck)
        page.reopen(answer)
    }
    let count: ReadyLinesCount = page.count
    let _: [Int] = [count.inTheCV, count.waiting]
    let _: ReadyLineChange? = page.undoable
    let _: ReadyLineID? = page.problem?.line
    let _: ReadyLineProblem.Code? = page.problem?.code
    let _: ReadyLineID? = page.firstWaiting
    let card: ReadyLinesCard? = page.card
    let bar: ReadyLinesBarLine = page.barLine
    switch card {
    case .phrases, .skills, nil: break
    }
    let _: ReadyLinesProgress = page.progress
    let _: [Bool] = [page.isCardClosed, page.isInTheMenu, page.hasCuratedLines]
    let _: [Bool] = [page.hasMachineTranslations, page.showsNothing, page.hasNoLines]
    let _: String? = page.qualificationQuestion
    let _: [ReadyLineRow.Source.Origin] = page.credits
    let _: ReadyLinesOccasion = page.occasion
    let _: [ReadyLineRow] = page.toComplete
    if let skills: ReadyLinesSection = page.skills {
        let _: [[ReadyLineRow]] = [skills.curated, skills.open]
        let _: [Int] = [skills.more, skills.inTheCV, skills.total]
        let _: Bool = skills.headsTheOpenLines
    }
    page.showAllSkills()
    useEveryPublicMember(of: page.examples, job: job)
    page.closeCard()
    page.open()
    page.review()
    let _: ReadyLineID? = page.lineToShow
    page.lineWasShown()
    await page.load()
    await page.answer("haccp", holds: true)
    for row in page.rows as [ReadyLineRow] {
        let _: ReadyLineRow.Place = row.place
        let _: ReadyLineRow.Standing = row.standing
        let _: ReadyLineRow.Basis = row.basis
        let _: [ReadyLineRow.Piece] = row.pieces
        let _: Bool = row.hasGap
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
        let _: ReadyLinesSpot = page.spot(afterCompleting: row.id)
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

/// The same for the phrases to copy.
@MainActor
func useEveryPublicMember(of examples: PhraseExamplesViewModel, job: RowID) {
    let _: Bool = examples.isEmpty
    for place: PhraseExamplesViewModel.Place in [.profile, .duties, .job(job)] {
        let list: ExampleList? = examples.list(in: place)
        let _: Int? = list?.more
        for row: ExampleRow in list?.rows ?? [] {
            let _: (String, ExampleRow.Field, Bool) = (row.text, row.field, row.isCopied)
            examples.copy(row.id)
        }
        examples.showAll(in: place)
    }
    let copied: ExampleCopy? = examples.lastCopy
    let _: ExampleRow.Field? = copied?.field
    examples.jobAppeared(job)
    examples.setOpen(!examples.areOpen(for: job), for: job)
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
        bank.offers { _ in CookLines.offer(examples: CookLines.examples(1, .profile)) }
        let page = ReadyLinesViewModel.over(bank, beside: editor)
        editor.addRow(to: .experiences)
        await useEveryPublicMember(of: page, job: editor.content.experiences[0].id)
        #expect(page.rows.count == 3, "each removal was undone")
    }
}
