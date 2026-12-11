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

    /// Scrolls the notice with slow drags inside its visible part until the middle of `button` shows in it, and says
    /// whether it does. A swipe flicks: in a notice a quarter of the editor high it scrolls past the button, under the
    /// bar, where XCUITest cannot tell whether the button is hittable and records a failure instead of saying no.
    @MainActor
    func scrollNotice(
        _ notice: XCUIElement, toShow button: XCUIElement, named name: String, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) -> Bool {
        XCTAssertTrue(button.waitForExistence(timeout: 30), "The notice offers \(name)", file: file, line: line)
        let top = navigationBars(in: app).bottom
        let origin = notice.coordinate(withNormalizedOffset: .zero)
        for drag in 0...12 {
            let frame = notice.frame
            let visibleTop = max(frame.minY, top)
            let middle = button.frame.midY
            if middle > visibleTop, middle < frame.maxY { return true }
            guard drag < 12 else { break }
            // Clear of the text and the buttons, which sit in the readable width, and of the scroll bar at the edge.
            let x = frame.width * 0.9
            let inset = min(8, (frame.maxY - visibleTop) / 4)
            let low = origin.withOffset(CGVector(dx: x, dy: frame.maxY - inset - frame.minY))
            let high = origin.withOffset(CGVector(dx: x, dy: visibleTop + inset - frame.minY))
            // Below the visible part, a drag up brings the lower text up; above it, a drag down brings it back.
            let (from, to) = middle >= frame.maxY ? (low, high) : (high, low)
            from.press(forDuration: 0.1, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTFail("\(name) does not come into view in the notice: \(button.frame), notice \(notice.frame), bar \(top)",
                file: file, line: line)
        return false
    }
}
