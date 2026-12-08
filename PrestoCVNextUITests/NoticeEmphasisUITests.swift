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
        keep("The notice of a deletion elsewhere", app.screenshot())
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

    // MARK: Launching

    /// Opens the Backend Engineer, types at the end of its title, and waits for the notice the other window's change
    /// gives. The keyboard is put away, so that nothing covers the notice.
    @MainActor
    private func blocked(by change: String) throws -> XCUIApplication {
        let app = try XCUIApplication.seeded(
            [backend, analyst].map { ($0.identity, XCUIApplication.storedCV(identity: $0.identity, title: $0.title)) },
            arguments: ["-PrestoCVNextOtherWindow", change])
        app.launch()
        app.openCV(titled: backend.title)
        app.textInput("editor.field.title").append(" Lead")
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
