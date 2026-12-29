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
        page.keep()
        await page.undo()
        await page.use(proposal)
        let _: Bool = page.wasOutdated
        let decision: ProfileDecision? = page.undoable
        #expect(decision == .used)
    }
}
