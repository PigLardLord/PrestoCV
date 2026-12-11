import Testing
import PrestoCVPresentation

/// Where the form is short of room, the notice above it takes at most a share of the editor's height and scrolls
/// inside: a quarter where the height is compact, as in landscape on an iPhone (#402, decision 9), and half at an
/// accessibility text size, where a quarter showed a few words of a notice and none of its buttons (#682). Elsewhere it
/// takes what it needs.
@Suite("Notice share of the editor's height")
struct NoticeShareTests {

    private static let portrait = EditorChrome(isCompactHeight: false, isAccessibilitySize: false)
    private static let landscape = EditorChrome(isCompactHeight: true, isAccessibilitySize: false)
    private static let largestText = EditorChrome(isCompactHeight: false, isAccessibilitySize: true)

    @Test("the notice share is a quarter of the editor's height where the height is compact, at a regular text size")
    func noticeShareIsAQuarterInACompactHeight() {
        #expect(EditorChrome.noticeShareOfHeight == 0.25)
        #expect(Self.landscape.noticeHeight(fullHeight: 200, editorHeight: 320) == 80)
    }

    @Test("the notice share is half the editor's height at an accessibility text size, on its side too")
    func noticeShareIsHalfAtAnAccessibilitySize() {
        #expect(EditorChrome.noticeShareAtAccessibilitySizes == 0.5)
        #expect(Self.largestText.noticeHeight(fullHeight: 400, editorHeight: 760) == 380)
        #expect(EditorChrome(isCompactHeight: true, isAccessibilitySize: true)
            .noticeHeight(fullHeight: 400, editorHeight: 320) == 160)
    }

    @Test("a regular height at a regular text size gives the notice all it needs")
    func portraitIsNotCapped() {
        #expect(!Self.portrait.isShortOfRoom)
        #expect(Self.portrait.noticeHeight(fullHeight: 400, editorHeight: 760) == nil)
    }

    @Test("a notice shorter than its share keeps its own height")
    func shortNoticeKeepsItsHeight() {
        #expect(Self.largestText.noticeHeight(fullHeight: 120, editorHeight: 760) == 120)
    }

    @Test("before the editor's height is known, nothing is capped")
    func unknownEditorHeightIsNotCapped() {
        #expect(Self.largestText.noticeHeight(fullHeight: 400, editorHeight: 0) == nil)
    }

    @Test("a compact height or an accessibility text size is short of room, and both together too")
    func shortOfRoom() {
        #expect(Self.landscape.isShortOfRoom)
        #expect(Self.largestText.isShortOfRoom)
        #expect(EditorChrome(isCompactHeight: true, isAccessibilitySize: true).isShortOfRoom)
    }
}
