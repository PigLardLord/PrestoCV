// This file imports nothing of the domain or the application layer, and not `@testable`: what it uses is what a view
// sees.
import Testing
import PrestoCVPresentation

@MainActor
@Suite("Corrections public surface")
struct CorrectionsSurfaceTests {
    /// The words a view would say of a change.
    private func said(_ kind: WordChange.Kind) -> String {
        switch kind {
        case .accent(let word): "accent of \(word)"
        case .capital(let word): "capital \(word)"
        case .small(let word): "small \(word)"
        case .commaAdded(let word): "comma after \(word)"
        case .commaRemoved(let word): "no comma after \(word)"
        case .fullStopAdded(let word): "full stop after \(word)"
        case .punctuation(let word): "punctuation of \(word)"
        case .becomes(let written, let proposed): "\(written) becomes \(proposed)"
        case .added(let words): "added \(words)"
        case .removed(let words): "removed \(words)"
        }
    }

    @Test("The corrections' API holds no domain type: this file uses all of it importing only the presentation")
    func noDomainType() async throws {
        let editor = Editing().editor(.blank)
        await editor.load()
        editor.content.summary = "preparo pacchi"
        let page = CorrectionsViewModel(
            editor: editor, correcting: CorrectingFake.surface, languages: [],
            languageDetector: LanguageDetectorStub())
        await page.load()
        page.startVisit()
        let item: CorrectionItem = try #require(page.items.first)
        let _: String = item.written
        let _: Bool = item.isToDecide
        switch item.place {
        case .summary: break
        case .entry(let section, let name): let _: (EditorSection, RowName) = (section, name)
        }
        guard case .proposed(let correction) = item.standing else { Issue.record("\(item.standing)"); return }
        let text: String = correction.text
        #expect(correction.changes.flatMap(\.kinds).map(said) == ["capital Preparo"])
        #expect(correction.changes.flatMap(\.marks).map { String(text[$0]) } == ["Preparo"])
        let counts: CorrectionCounts = page.counts
        #expect(counts.corrections == 1 && counts.cutOffs == 0 && counts.toDecide == 1)
        #expect(page.status == CorrectionsStatus.toDecide(1))
        page.startEditing(item)
        page.editing?.words = "Preparo i pacchi"
        let _: Bool? = page.editing?.canBeUsed
        let _: Bool? = page.editing?.isCompleting
        let _: (Bool?, Bool) = (page.editing?.isTextGone, item.isTextGone)
        page.stopEditing()
        await page.use(item)
        #expect(page.focus == CorrectionFocus.title)
        await page.undo(try #require(page.items.first))
        await page.keep(try #require(page.items.first))
        page.startVisit()
        let decided = try #require(page.alreadyDecided.first)
        guard case .decided(let decision) = decided.standing else { Issue.record("\(decided.standing)"); return }
        #expect(decision.kind == .kept && decision.action == .review && decision.text == "preparo pacchi")
        await page.review(decided)
        page.closeReview(decided)
        await page.leaveAsItIs(decided)
        await page.useEdited()
        let _: CorrectionProblem? = page.problem
        let _: CorrectionsContent = page.content
        let _: CorrectionsBarLine = page.barLine
        let _: CorrectionsOccasion = page.occasion
        let _: CorrectionsCard? = page.card
        let _: Bool = page.isInTheMenu
        page.open()
        page.closeCard()
    }
}
