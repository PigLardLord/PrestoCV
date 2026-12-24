import PrestoCVPresentation
import Testing
@testable import PrestoCV

/// The tone a view model names for a notice reaches the card as the design system's tone (#702): a problem is red, a
/// warning, something that works and lacks a part, is the caution's orange, information is azure, and VoiceOver reads
/// the word of each in place of its tile. A tone no notice takes gives no tile and no word.
@Suite("The tone of a notice: from the view model to its tile and its word")
@MainActor
struct NoticeToneLookTests {
    @Test("Each tone of a notice gives the design system's tone, its tile colour and its word", arguments: [
        (notice: NoticeTone.problem, tone: Tone.problem, tile: TileColour.problem, word: "notice.tone.problem"),
        (notice: .warning, tone: .caution, tile: .warning, word: "notice.tone.warning"),
        (notice: .information, tone: .information, tile: .azure, word: "notice.tone.info"),
    ])
    func noticeToneGivesItsLook(_ expected: (notice: NoticeTone, tone: Tone, tile: TileColour, word: String)) {
        #expect(expected.notice.look == expected.tone)
        #expect(expected.notice.look.tile == expected.tile)
        #expect(expected.notice.look.noticeWord?.key == expected.word)
    }

    @Test("A tone no notice takes gives no tile and no word")
    func doneGivesNoTile() {
        #expect(Tone.done.tile == nil)
        #expect(Tone.done.noticeWord?.key == nil)
    }
}
