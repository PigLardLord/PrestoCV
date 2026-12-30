import XCTest

/// An empty store is a first run: the app shows the welcome and the ways to start in place of the list, and a choice
/// opens a draft that nothing has stored. The order of the welcome, examples that cannot be read and the sheet of "+"
/// are in `ShellViewTests`; the sheet's half height is in `StartScanUITests`.
final class FirstRunUITests: RuntimeIssueFailingTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// The tests that run next start upright, also after a test that turned the device stopped on a failure.
    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
        try await super.tearDown()
    }

    // MARK: Launching

    @MainActor
    private func launch(largestText: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        // The screen of an App Store install
        app.launchArguments += ["-PrestoCVNextEmptyStorage", "-PrestoCVNextDistribution", "production"]
        if largestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        return app
    }

    // MARK: Elements

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func isCompact(_ app: XCUIApplication) -> Bool {
        app.windows.firstMatch.horizontalSizeClass != .regular
    }

    /// The identifier that comes first in the order VoiceOver reads, of the two given. The order does not depend on
    /// how the screen is turned, as frames do.
    @MainActor
    private func firstOf(_ one: String, _ other: String, in app: XCUIApplication) -> String {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier IN %@", [one, other]))
            .firstMatch
            .identifier
    }

    // MARK: The welcome

    /// The examples open in a sheet, above a footer that says the names are invented. Cancel leaves the welcome, with
    /// nothing open; picking one closes the sheet and opens a draft.
    @MainActor
    func testAnExampleOpensADraft() throws {
        let app = launch()
        let examples = app.buttons["start.examples"]
        XCTAssertTrue(examples.waitForExistence(timeout: 30))

        examples.tap()
        let cancel = app.buttons["examples.cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 30))
        cancel.tap()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 30))
        XCTAssertTrue(examples.waitForExistence(timeout: 30))
        XCTAssertTrue(examples.isHittable)
        XCTAssertFalse(app.staticTexts["editor.status"].exists, "Cancel opens nothing")

        examples.tap()
        let rows = app.buttons.matching(identifier: "examples.row")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 30))
        XCTAssertGreaterThan(rows.count, 1)
        // A list makes only the rows on screen: on a small iPhone the footer is below the examples
        let footer = element("examples.footer", in: app)
        for _ in 0..<3 {
            if footer.exists { break }
            app.collectionViews.firstMatch.swipeUp()
        }
        XCTAssertTrue(footer.exists)
        // The last example is on screen beside the footer
        rows.element(boundBy: rows.count - 1).tap()

        XCTAssertTrue(app.staticTexts["editor.status"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons.matching(identifier: "examples.row").firstMatch.exists)
        XCTAssertFalse(element("firstRun.title", in: app).exists)
    }

    // MARK: Text size and height

    /// At the largest text size the ways to start come before the welcome. The first, the coach, can be tapped at once;
    /// each row keeps its line under the title, so the others are reached by scrolling through the ways, never past the
    /// welcome.
    @MainActor
    func testTheWaysToStartComeFirstAtTheLargestTextSize() throws {
        let app = launch(largestText: true)
        let examples = app.buttons["start.examples"]
        XCTAssertTrue(examples.waitForExistence(timeout: 30))

        XCTAssertEqual(firstOf("firstRun.title", "start.examples", in: app), "start.examples")
        XCTAssertEqual(firstOf("firstRun.title", "start.blank", in: app), "start.blank")
        XCTAssertTrue(app.buttons["start.coach"].canBeTapped(in: app), "The first way can be tapped at once")
        for way in [app.buttons["start.import"], examples, app.buttons["start.blank"]] { reach(way, in: app) }
    }

    /// Scrolls through the ways to start until `way` can be tapped.
    @MainActor
    private func reach(_ way: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<6 {
            if way.canBeTapped(in: app) { break }
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(way.canBeTapped(in: app), "\(way.identifier) is reached by scrolling through the ways")
    }

    /// In compact height, an iPhone turned on its side, the ways to start come first: the coach can be tapped at once
    /// and the others by scrolling through the ways, never past the welcome. Upright again, and on an iPad at once,
    /// Blank opens a draft in the detail and the welcome goes. Nothing is stored: where the list shows beside the
    /// detail, it is empty.
    @MainActor
    func testTheWaysComeFirstOnItsSideAndBlankOpensADraftThatIsNotStored() throws {
        let app = launch()
        let examples = app.buttons["start.examples"]
        let blank = app.buttons["start.blank"]
        XCTAssertTrue(examples.waitForExistence(timeout: 30))
        // Only an iPhone has a compact height on its side
        if isCompact(app) {
            let turned = try app.turnsToLandscape()
            XCTAssertTrue(turned, "The first run turns with the device, as Safari does")
            XCTAssertTrue(examples.waitForExistence(timeout: 30))
            XCTAssertEqual(app.windows.firstMatch.verticalSizeClass, .compact, "The iPhone turned")
            XCTAssertEqual(firstOf("firstRun.title", "start.examples", in: app), "start.examples")
            XCTAssertTrue(app.buttons["start.coach"].canBeTapped(in: app), "The first way can be tapped at once")
            for way in [examples, blank] { reach(way, in: app) }
            XCTAssertTrue(app.turn(to: .portrait), "The first run turns back upright")
        }
        XCTAssertTrue(blank.waitForExistence(timeout: 30))

        blank.tap()

        XCTAssertTrue(app.staticTexts["editor.status"].waitForExistence(timeout: 30))
        XCTAssertFalse(element("firstRun.title", in: app).exists)
        if !isCompact(app) {
            XCTAssertTrue(element("shell.sidebar.empty", in: app).waitForExistence(timeout: 30), "Nothing was stored")
            XCTAssertFalse(element("shell.row", in: app).exists)
        }
    }

    // MARK: A regular screen

    /// On a regular screen the welcome stands in the middle at the readable width, and once a draft is open the list and
    /// the detail show side by side.
    @MainActor
    func testTheWelcomeIsCentredAndReadableOnARegularScreen() throws {
        let app = launch()
        // Read by type: on iOS 26.5 XCUITest also lists the hidden words that WholeWordsText measures, as Other
        // elements with the title's identifier and no frame
        let title = app.staticTexts["firstRun.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 30))
        try XCTSkipIf(isCompact(app), "A compact screen is narrower than the readable width")

        let window = app.windows.firstMatch.frame
        let blank = app.buttons["start.blank"]
        XCTAssertEqual(title.frame.midX, window.midX, accuracy: 2)
        XCTAssertEqual(blank.frame.midX, window.midX, accuracy: 2)
        XCTAssertLessThanOrEqual(blank.frame.width, 560)

        blank.tap()

        XCTAssertTrue(app.staticTexts["editor.status"].waitForExistence(timeout: 30))
        XCTAssertTrue(element("shell.sidebar.empty", in: app).waitForExistence(timeout: 30))
    }
}
