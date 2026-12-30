// This file imports nothing of the domain or the application layer, and not `@testable`: what it uses is what a view
// sees.
import Testing
import PrestoCVPresentation

@MainActor
@Suite("Composed profile public surface")
struct ProfileProposalSurfaceTests {
    @Test("The proposal's API holds no domain type: this file uses all of it importing only the presentation")
    func noDomainType() async throws {
        let editor = Editing().editor(.blank)
        await editor.load()
        editor.content.summary = ComposingFake.aboutThem
        let page = ProfileProposalViewModel(editor: editor, composing: ComposingFake())
        await page.load()
        let proposal: ProfileProposal = try #require(page.proposal)
        let _: [String?] = [proposal.text, proposal.current]
        let _: [String] = proposal.leftOut
        for sentence in proposal.sentences as [ProfileProposal.Sentence] {
            let _: String = sentence.text
            let _: ProfileProposal.Source = sentence.source
        }
        page.open()
        page.startEditing()
        let editing: ProfileEditing = try #require(page.editing)
        let _: (String, String?, Bool) = (editing.words, editing.current, editing.canBeUsed)
        page.stopEditing()
        await page.useEdited()
        await page.keep()
        page.review()
        await page.undo()
        await page.use(proposal)
        let _: CorrectionProblem? = page.problem
        let _: ProfileFocus? = page.focus
        let _: (ProfileBarLine, ProfileRowLine?) = (page.barLine, page.rowLine)
        #expect(page.occasion == page.occasion)
        page.closeIfEmpty()
        let standing: ProfileStanding = try #require(page.standing), decision = try #require(page.decision)
        #expect(standing == .decided(decision) && decision.kind == .used && decision.action == .undo)
        #expect(decision.text == proposal.text)
        page.stayWithUsed()
        await page.goBack()
        if let review: ProfileReview = page.reviewed {
            let _: (String, String?, Bool) = (review.text, review.before, review.isEdited)
        }
    }
}
