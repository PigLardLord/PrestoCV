import XCTest

/// Settings opens from the gear in the sidebar's bar as a sheet, and the X at the leading side closes it. Its rows that
/// leave the app are links, Contact support opens its own screen, and Licences opens the notices the app ships, each
/// with its text. The rows' order and values, and the tips row over each answer of the store, are in
/// `SettingsViewTests`.
final class SettingsUITests: RuntimeIssueFailingTestCase {
    private let identity = "5B1C9E44-7A2D-4F60-8E13-2D9A6C0B7F35"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Launching

    /// The app over one stored CV, so that the list and its bar show, with Settings open.
    @MainActor
    private func openSettings() throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns", "-PrestoCVNextSeed", try seed()]
        app.launch()
        let gear = app.buttons["settings.open"]
        XCTAssertTrue(gear.waitForExistence(timeout: 30))
        gear.tap()
        XCTAssertTrue(app.buttons["settings.done"].waitForExistence(timeout: 30))
        return app
    }

    private func seed() throws -> String {
        let cv = """
        {"schemaVersion":1,"id":"\(identity)","revision":1,
         "createdAt":"2026-01-01T00:00:00Z","updatedAt":"2026-01-02T00:00:00Z","title":"Site Electrician",
         "personal":{"fullName":"Tomas Verlaine","professionalTitle":"","location":"","summary":""},
         "experiences":[],"education":[],"skills":[],"languages":[],"certifications":[],"profiles":[],"interests":[]}
        """
        return try JSONEncoder().encode(["\(identity).cv.json": cv]).base64EncodedString()
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func text(containing words: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    /// The row, after swiping the sheet up until it shows: an iPad's form sheet may end above the last rows, and a row
    /// below its end is not made until it shows.
    private func reveal(_ row: XCUIElement, in app: XCUIApplication) -> XCUIElement {
        var swipes = 0
        while swipes < 3, !(row.exists && row.isHittable) {
            app.swipeUp()
            swipes += 1
        }
        return row
    }

    // MARK: The way through Settings

    /// One way through the sheet. The gear opens it with its title. Contact support and Licences stay in the app;
    /// Licences lists the app's own notice with its licence and those of the works by others, and opens the text of the
    /// app's notice, from which Back returns to the list and to Settings. The privacy policy and the source code open
    /// in the browser: a link in a form row reaches the test as a button, so the browser coming forward is what shows
    /// that it leaves the app. The X closes the sheet over the list.
    @MainActor
    func testSettingsOpensItsRowsAndTheXClosesIt() throws {
        let app = try openSettings()
        let close = app.buttons["settings.done"]
        XCTAssertTrue(app.navigationBars["Settings"].exists)
        XCTAssertTrue(close.isHittable)
        XCTAssertEqual(close.label, "Close")
        let bar = app.navigationBars["Settings"].frame
        XCTAssertLessThan(close.frame.midX, bar.midX, "The X is at the leading side")
        XCTAssertTrue(element("settings.app", in: app).label.contains("Version "))
        XCTAssertTrue(app.buttons["settings.contactSupport"].isHittable)

        assertLicencesShowTheNoticeAndItsText(in: app)
        for row in ["settings.privacy", "settings.source"] {
            assertTheBrowserOpens(from: row, in: app)
        }

        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 30))
        XCTAssertTrue(app.buttons["settings.open"].isHittable)
        XCTAssertTrue(element("shell.row", in: app).exists)
    }

    @MainActor
    private func assertLicencesShowTheNoticeAndItsText(in app: XCUIApplication) {
        app.buttons["settings.licences"].tap()
        let row = app.buttons["settings.licences.row.prestocv"]
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        XCTAssertTrue(row.label.contains("PrestoCV") && row.label.contains("Apache License 2.0"), row.label)
        for (work, name) in [("esco", "ESCO"), ("onet", "O*NET")] {
            let other = app.buttons["settings.licences.row.\(work)"]
            XCTAssertTrue(other.exists, name)
            XCTAssertTrue(other.label.contains(name) && other.label.contains("Creative Commons"), other.label)
        }
        XCTAssertFalse(element("settings.licences.noOthers", in: app).exists)

        row.tap()
        XCTAssertTrue(text(containing: "This product includes PrestoCV", in: app).waitForExistence(timeout: 30))
        XCTAssertTrue(app.navigationBars["PrestoCV"].exists)
        let licenceTitle = text(containing: "Version 2.0, January 2004", in: app)
        XCTAssertTrue(licenceTitle.waitForExistence(timeout: 30))
        XCTAssertGreaterThan(licenceTitle.frame.height, 0)
        XCTAssertTrue(text(containing: "TERMS AND CONDITIONS", in: app).exists)

        app.backButton.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        app.backButton.tap()
        XCTAssertTrue(app.buttons["settings.licences"].waitForExistence(timeout: 30))
    }

    /// The app is brought back only once it has gone behind the browser: asked while it is still leaving, the system
    /// takes half a minute to answer.
    @MainActor
    private func assertTheBrowserOpens(from row: String, in app: XCUIApplication) {
        let browser = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        let link = reveal(element(row, in: app), in: app)
        XCTAssertTrue(link.isHittable, "\(row) shows")
        link.tap()
        XCTAssertTrue(browser.wait(for: .runningForeground, timeout: 30), "\(row) opens the browser")
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 30), "The app goes behind the browser")
        app.activate()
        XCTAssertTrue(app.buttons["settings.done"].waitForExistence(timeout: 30), "Settings is still open")
    }
}
