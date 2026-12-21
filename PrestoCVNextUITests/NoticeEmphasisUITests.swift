import UIKit
import XCTest

/// A notice shows which way is safe (#643, HIG: Buttons): the way that drops the changes typed here is red, the way that
/// keeps them is filled, and each is Apple's large button. The launch fixture `-PrestoCVNextOtherWindow` makes the first
/// write of the open CV meet another window's change or deletion. The test reads the colours the screen shows, as
/// `EntryRowColourUITests` does: a role or a style in the code says nothing of what the person sees.
final class NoticeEmphasisUITests: RuntimeIssueFailingTestCase {
    private let backend = (identity: "4A7C1E2B-8D3F-4B6A-9C1D-2E3F4A5B6C01", title: "Backend Engineer")
    private let analyst = (identity: "5B8D2F3C-9E4A-4C7B-8D2E-3F4A5B6C7D02", title: "Data Analyst")

    /// The least a fill is coloured, in a share of the full range between its channels: the deep mint of the filled
    /// controls has about half, the grey of a bordered button almost none.
    private static let filledChroma = 0.3
    /// The most a bordered button's own fill is coloured: grey, or a light wash of its colour.
    private static let borderedChroma = 0.2
    /// How far the red channel of a red text stands above its other two: the system's red has about three quarters,
    /// the accent none.
    private static let redLead = 0.35
    /// The most two samples of one grey differ in a channel, from 0 to 1: a white band above a grey form is 0.05.
    private static let sameGrey = 0.02

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Notices

    @MainActor
    func testReloadIsRedAndSaveAsACopyIsFilledInTheNoticeOfAChangeElsewhere() throws {
        let app = try blocked(by: "conflict")

        let reload = app.buttons["editor.notice.reload"]
        let copy = app.buttons["editor.notice.saveAsCopy"]
        assertRed(reload, named: "Reload", in: app)
        assertFilled(copy, named: "Save as a copy", in: app)
        assertLarge(reload, named: "Reload")
        assertLarge(copy, named: "Save as a copy")
        assertTrailing(copy, named: "Save as a copy", after: reload)
        keep("The notice of a change elsewhere", app.screenshot())
    }

    @MainActor
    func testDiscardIsRedAndSaveAsACopyIsFilledInTheNoticeOfADeletionElsewhere() throws {
        let app = try blocked(by: "deleted")

        let discard = app.buttons["editor.notice.discard"]
        let copy = app.buttons["editor.notice.saveAsCopy"]
        assertRed(discard, named: "Discard", in: app)
        assertFilled(copy, named: "Save as a copy", in: app)
        assertLarge(discard, named: "Discard")
        assertLarge(copy, named: "Save as a copy")
        assertTrailing(copy, named: "Save as a copy", after: discard)
        keep("The notice of a deletion elsewhere", app.screenshot())
    }

    /// The notice stands on the form's own grey, not on a white band above it: the margin beside the notice has the
    /// colour of the margin beside the form's cells.
    @MainActor
    func testTheNoticeStandsOnTheBackgroundOfTheForm() throws {
        let app = try blocked(by: "conflict")

        let notice = app.element("editor.notice")
        // On an iPad the list stands beside the editor: the margins are those of the editor's column
        let column = app.element("shell.detail.opened").frame
        let image = app.screenshot().image
        let scale = image.scale
        let picture = Picture(image)
        func margin(beside frame: CGRect) -> InkColour {
            picture.background(in: CGRect(
                x: (column.minX + 1) * scale, y: frame.minY * scale, width: 5 * scale, height: frame.height * scale))
        }
        let beside = margin(beside: notice.frame)
        let below = margin(beside: CGRect(x: 0, y: column.midY, width: 6, height: 40))
        // A wide window draws the column over a translucent backdrop, a channel or two apart from one row to another
        let apart = max(abs(beside.red - below.red), abs(beside.green - below.green), abs(beside.blue - below.blue))
        XCTAssertLessThan(apart, Self.sameGrey,
                          "The margin beside the notice is the form's grey: \(beside), the form's is \(below)")
    }

    /// The CV's name stays drawn while a notice stands above the form. The system dropped the large title once the keyboard
    /// had scrolled the form and gone: the name stayed in the accessibility tree, and the screen showed no name until a pull
    /// on the form. The name is read as ink in the middle of the bar, where the title stands.
    @MainActor
    func testTheNameIsDrawnWhileTheNoticeShows() throws {
        let app = try blocked(by: "conflict")

        let bar = app.navigationBars.firstMatch
        XCTAssertTrue(bar.exists, "The editor has a navigation bar")
        guard let picture = Picture(of: bar, in: app) else { return }
        let width = Double(picture.width), height = Double(picture.height)
        let middle = CGRect(x: width * 0.35, y: height * 0.2, width: width * 0.3, height: height * 0.6)
        let ink = picture.ink(in: middle)
        XCTAssertLessThan(ink.brightness, 0.5, "The name is drawn in the bar while the notice shows: the ink there is \(ink)")
    }

    // MARK: Checks

    /// The button's words are in the system's red, on a fill of its own that is not the filled controls' one.
    @MainActor
    private func assertRed(_ button: XCUIElement, named name: String, in app: XCUIApplication) {
        XCTAssertTrue(button.waitForExistence(timeout: 30), "The notice offers \(name)")
        guard let picture = Picture(of: button, in: app) else { return }
        let whole = CGRect(x: 0, y: 0, width: picture.width, height: picture.height)
        let ink = picture.ink(in: whole)
        let fill = picture.background(in: whole)
        XCTAssertGreaterThan(ink.red - max(ink.green, ink.blue), Self.redLead, "\(name) reads red: its words are \(ink)")
        XCTAssertLessThan(fill.chroma, Self.borderedChroma, "\(name) is not filled: its fill is \(fill)")
    }

    /// The button is filled with a colour, its words white on it.
    @MainActor
    private func assertFilled(_ button: XCUIElement, named name: String, in app: XCUIApplication) {
        XCTAssertTrue(button.waitForExistence(timeout: 30), "The notice offers \(name)")
        guard let picture = Picture(of: button, in: app) else { return }
        let whole = CGRect(x: 0, y: 0, width: picture.width, height: picture.height)
        let fill = picture.background(in: whole)
        let ink = picture.ink(in: whole)
        XCTAssertGreaterThan(fill.chroma, Self.filledChroma, "\(name) is filled: its fill is \(fill)")
        XCTAssertGreaterThan(ink.brightness, 0.9, "\(name) has white words on its fill: they are \(ink)")
    }

    /// Apple's large button at the default text size: about 50 points, and never under the smallest tap target.
    private func assertLarge(_ button: XCUIElement, named name: String) {
        let height = button.frame.height
        XCTAssertGreaterThanOrEqual(height, LargeButton.tapTarget, "\(name) is at least 44 points tall")
        XCTAssertLessThanOrEqual(height, LargeButton.height.upperBound,
                                 "\(name) is Apple's large button, about 50 points tall: it is \(height)")
    }

    /// The filled way stands in the same place in every notice: last, to the right of the other when they stand side by
    /// side, below it when they stack.
    private func assertTrailing(_ filled: XCUIElement, named name: String, after other: XCUIElement) {
        let beside = filled.frame.minX >= other.frame.maxX && abs(filled.frame.midY - other.frame.midY) < 1
        let below = filled.frame.minY >= other.frame.maxY
        XCTAssertTrue(beside || below, "\(name) comes last: it is at \(filled.frame), the other at \(other.frame)")
    }

    // MARK: Launching

    /// Opens the Backend Engineer, types in its summary, a field of the form, and waits for the notice the other window's change
    /// gives. The keyboard is put away, so that nothing covers the notice.
    @MainActor
    private func blocked(by change: String) throws -> XCUIApplication {
        let app = try XCUIApplication.seeded(
            [backend, analyst].map { ($0.identity, XCUIApplication.storedCV(identity: $0.identity, title: $0.title)) },
            arguments: ["-PrestoCVNextOtherWindow", change])
        app.launch()
        app.openCV(titled: backend.title)
        let summary = app.textInput("editor.field.summary")
        app.scrollForm(until: summary, named: "The summary")
        summary.append("I lead a team.")
        XCTAssertTrue(app.element("editor.notice").waitForExistence(timeout: 30), "The notice says what to do")
        let done = app.buttons["keyboard.done"]
        // Folded away with the keyboard down, the button stays in the tree out of reach of a tap
        if done.exists, done.isHittable { done.tap() }
        return app
    }

    private func keep(_ name: String, _ screenshot: XCUIScreenshot) {
        let shot = XCTAttachment(screenshot: screenshot)
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
