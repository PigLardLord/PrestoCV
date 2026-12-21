import UIKit
import XCTest

/// A notice is a card with a tile in the colour of its tone (#702). The notice of the files the store could not open is
/// a problem: its tile is red, VoiceOver reads "Problem" in the tile's place before the notice's words, and the X at the
/// card's top trailing corner hides it. The colours are read from the screen, as `EntryRowColourUITests` does: a role in
/// the code says nothing of what the person sees. A UI test draws in light mode only, whatever the launch asks, so the
/// colours of dark mode are read by `NoticeCardTests`, in a window of the test's own.
final class NoticeCardUITests: RuntimeIssueFailingTestCase {
    private let siteManager = (identity: "2B000000-0000-4000-8000-000000000002", title: "Site Manager")
    private let corrupt = ["4E000000-0000-4000-8000-000000000001", "4E000000-0000-4000-8000-000000000002"]

    /// The least a channel of the tile's red stands above the other two: the red of the tile has about three quarters.
    private static let redLead = 0.5
    /// The least two grounds differ in brightness, from 0 to 1, to tell a card from what it stands on: white on the grey
    /// of a list is 0.04.
    private static let groundStep = 0.02
    /// The card's padding: the tile and the X stand this far in from its edges.
    private static let padding: CGFloat = 16
    /// The least room between the card and each side of the list's column: a card never touches the column's edges,
    /// on the iPhone (an inset list) or in the iPad's sidebar.
    private static let sideRoom: CGFloat = 8

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Tests

    @MainActor
    func testTheNoticeIsACardWithARedTile() throws {
        let app = try launch()
        let notice = try shownNotice(in: app)

        assertRedTile(of: notice, in: app)
        assertCard(notice, in: app)
        keepScreenshot("The notice of files not opened", of: app)
    }

    /// VoiceOver reads the tone's word first: it stands where the tile stands, before the words of the notice.
    @MainActor
    func testTheToneIsReadBeforeTheWords() throws {
        let app = try launch()
        let notice = try shownNotice(in: app)

        let word = notice.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Problem")).firstMatch
        XCTAssertTrue(word.exists, "The notice reads its tone, Problem")
        let count = app.staticTexts["list.notice.count"]
        XCTAssertLessThan(word.frame.minX, count.frame.minX, "The tone stands before the words: \(word.frame), \(count.frame)")
    }

    /// The X stands at the card's top trailing corner, beside the words and never over them; it is a full tap target and
    /// it hides the notice.
    @MainActor
    func testTheXAtTheCornerHidesTheNotice() throws {
        let app = try launch()
        let notice = try shownNotice(in: app)
        let hide = notice.buttons["Hide"]
        XCTAssertTrue(hide.exists, "The notice has the button that hides it")

        let frame = hide.frame
        XCTAssertGreaterThanOrEqual(frame.width, 44, "The X is a full tap target wide: \(frame)")
        XCTAssertGreaterThanOrEqual(frame.height, 44, "The X is a full tap target tall: \(frame)")
        XCTAssertEqual(frame.maxX, notice.frame.maxX - Self.padding, accuracy: 1, "The X stands at the trailing edge: \(frame)")
        XCTAssertEqual(frame.minY, notice.frame.minY + Self.padding, accuracy: 1, "The X stands at the top: \(frame)")
        let count = app.staticTexts["list.notice.count"]
        XCTAssertLessThanOrEqual(count.frame.maxX, frame.minX + 1, "The words stop before the X: \(count.frame), \(frame)")

        hide.tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 30), "The X hides the notice")
        XCTAssertTrue(app.listRow(titled: siteManager.title).exists, "The CV stays")
    }

    /// At the largest text size the tile and the X stand above the words, which take the card's whole width.
    @MainActor
    func testAtTheLargestTextSizeTheWordsStandUnderTheX() throws {
        let app = try launch(largestText: true)
        let notice = try shownNotice(in: app)
        let hide = notice.buttons["Hide"]
        let count = app.staticTexts["list.notice.count"]
        XCTAssertTrue(hide.isHittable, "The X can be tapped at the largest text size")

        XCTAssertGreaterThanOrEqual(count.frame.minY, hide.frame.maxY - 1,
                                    "The words stand under the X: \(count.frame), \(hide.frame)")
        XCTAssertEqual(count.frame.minX, notice.frame.minX + Self.padding, accuracy: 1,
                       "The words start at the card's leading edge: \(count.frame), \(notice.frame)")
        keepScreenshot("The notice of files not opened, largest text", of: app)
    }

    // MARK: Checks

    /// The tile at the card's top leading corner is red: the corner of the tile, away from its symbol.
    @MainActor
    private func assertRedTile(of notice: XCUIElement, in app: XCUIApplication) {
        let image = app.screenshot().image
        let scale = image.scale
        let picture = Picture(image)
        let frame = notice.frame
        let corner = CGRect(
            x: (frame.minX + Self.padding + 4) * scale, y: (frame.minY + Self.padding + 4) * scale,
            width: 5 * scale, height: 5 * scale)
        let tile = picture.background(in: corner)
        XCTAssertGreaterThan(tile.red - max(tile.green, tile.blue), Self.redLead, "The tile of a problem is red: \(tile)")
    }

    /// The card's ground differs from the ground just above it, and the card stands inside the list's column with room
    /// on each side: the notice stands out as a card.
    @MainActor
    private func assertCard(_ notice: XCUIElement, in app: XCUIApplication) {
        let column = app.element("shell.sidebar.list").frame
        XCTAssertGreaterThanOrEqual(notice.frame.minX - column.minX, Self.sideRoom,
                                    "The card keeps room at the column's leading side: \(notice.frame) in \(column)")
        XCTAssertGreaterThanOrEqual(column.maxX - notice.frame.maxX, Self.sideRoom,
                                    "The card keeps room at the column's trailing side: \(notice.frame) in \(column)")

        let image = app.screenshot().image
        let scale = image.scale
        let picture = Picture(image)
        let frame = notice.frame
        func band(at y: CGFloat) -> InkColour {
            picture.background(in: CGRect(x: (frame.midX - 20) * scale, y: y * scale, width: 40 * scale, height: 3 * scale))
        }
        let inside = band(at: frame.minY + 4)
        let outside = band(at: frame.minY - 7)
        XCTAssertGreaterThan(abs(inside.brightness - outside.brightness), Self.groundStep,
                             "The card's ground \(inside) differs from what it stands on, \(outside)")
    }

    // MARK: Launching

    /// The list with one CV and two files that are not CVs, which the notice counts.
    @MainActor
    private func launch(largestText: Bool = false) throws -> XCUIApplication {
        var files = [
            "\(siteManager.identity).cv.json": XCUIApplication.storedCV(
                identity: siteManager.identity, title: siteManager.title),
        ]
        for identity in corrupt {
            files["\(identity).cv.json"] = "not a CV"
        }
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
            "-PrestoCVNextSeed", try XCUIApplication.seed(files),
        ]
        if largestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        return app
    }

    @MainActor
    private func shownNotice(in app: XCUIApplication) throws -> XCUIElement {
        let notice = app.element("list.notice")
        XCTAssertTrue(notice.waitForExistence(timeout: 30), "The list counts the files it could not open")
        return notice
    }

    @MainActor
    private func keepScreenshot(_ name: String, of app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
