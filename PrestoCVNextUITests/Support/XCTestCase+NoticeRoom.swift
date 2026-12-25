import XCTest

/// The room the notice above the editor's form takes where the form is short of room, and its buttons inside it: a
/// quarter of the editor in a compact height, half at an accessibility text size (`EditorChrome`, #682).
extension XCTestCase {
    /// The notice takes at most `share` of the editor, both measured below the navigation bar. A scroll view at the top
    /// reaches under the bar, and so does the editor around it: both frames hold the bar's height, which the person sees
    /// as neither. The frames are kept with the result, so that a failure says what was measured.
    @MainActor
    func assertNotice(_ notice: XCUIElement, of editor: XCUIElement, takesAtMost share: Double, in app: XCUIApplication,
                      file: StaticString = #filePath, line: UInt = #line) {
        let (bars, top) = navigationBars(in: app)
        let shown = notice.frame.maxY - max(notice.frame.minY, top)
        let room = editor.frame.maxY - max(editor.frame.minY, top)
        let window = app.windows.firstMatch.frame
        let frames = "notice \(notice.frame), editor \(editor.frame), bars \(bars), window \(window)"
        let record = XCTAttachment(string: frames)
        record.name = "Frames of the notice"
        record.lifetime = .keepAlways
        add(record)
        XCTAssertGreaterThan(room, 0, "The editor shows below the bar: \(frames)", file: file, line: line)
        XCTAssertLessThanOrEqual(shown, room * share + 1, "The notice takes at most \(share) of the editor: \(frames)",
                                 file: file, line: line)
    }

    /// The navigation bars over the window, and the line below them, where what the person sees of the screen begins.
    @MainActor
    func navigationBars(in app: XCUIApplication) -> (frames: [CGRect], bottom: CGFloat) {
        let window = app.windows.firstMatch.frame
        let frames = app.navigationBars.allElementsBoundByIndex.map(\.frame)
            .filter { window.intersects($0) && !$0.isEmpty }
        return (frames, frames.map(\.maxY).max() ?? window.minY)
    }

    /// The line where the bar ends as the person sees it: the lower edge of its buttons. The frame of an inline bar can
    /// reach as far as a large title would, over content that shows, such as the button that hides a notice at its top.
    @MainActor
    private func drawnBarBottom(in app: XCUIApplication) -> CGFloat {
        let buttons = app.navigationBars.buttons.allElementsBoundByIndex.map(\.frame).filter { !$0.isEmpty }
        return buttons.map(\.maxY).max() ?? navigationBars(in: app).bottom
    }

    /// Scrolls the notice with slow drags inside its visible part until a tap target around the middle of `button`
    /// shows in it, and says whether it does: with the middle alone clear of the bar, a tap on a small button lands on
    /// the bar. Each drag is as long as the button needs, so that a long one does not take it past the room. A swipe
    /// flicks: in a notice a quarter of the editor high it scrolls past the button, under the bar, where XCUITest
    /// cannot tell whether the button is hittable and records a failure instead of saying no.
    @MainActor
    func scrollNotice(
        _ notice: XCUIElement, toShow button: XCUIElement, named name: String, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) -> Bool {
        XCTAssertTrue(button.waitForExistence(timeout: 30), "The notice offers \(name)", file: file, line: line)
        let (_, frameBottom) = navigationBars(in: app)
        let top = drawnBarBottom(in: app)
        let origin = notice.coordinate(withNormalizedOffset: .zero)
        for drag in 0...12 {
            let frame = notice.frame
            let visibleTop = max(frame.minY, top)
            let middle = button.frame.midY
            let shown = frame.maxY - visibleTop
            let margin = min(22, button.frame.height / 2, shown / 4)
            if middle >= visibleTop + margin, middle <= frame.maxY - margin { return true }
            guard drag < 12 else { break }
            // Clear of the text and the buttons, which sit in the readable width, and of the scroll bar at the edge.
            let x = frame.width * 0.9
            let inset = min(8, shown / 4)
            let low = frame.maxY - inset
            // Clear of the bar, whose frame says how far it may take a touch
            let high = max(visibleTop, frameBottom) + inset
            // Below the room's middle, a drag up brings the button up; above it, a drag down brings it back. A drag
            // shorter than 30 points may not scroll at all.
            let away = middle - (visibleTop + shown / 2)
            let length = min(max(abs(away), 30), low - high)
            let (start, end) = away > 0 ? (low, low - length) : (high, high + length)
            let from = origin.withOffset(CGVector(dx: x, dy: start - frame.minY))
            let to = origin.withOffset(CGVector(dx: x, dy: end - frame.minY))
            from.press(forDuration: 0.1, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTFail("\(name) does not come into view in the notice: \(button.frame), notice \(notice.frame), bar \(top)",
                file: file, line: line)
        return false
    }
}
