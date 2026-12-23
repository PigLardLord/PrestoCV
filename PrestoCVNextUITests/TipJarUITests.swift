import XCTest

/// The tip jar opens from Settings, shows the three sizes with their prices and thanks for a tip. The fixture's store
/// answers the offers and the purchase at once (`-PrestoCVNextTips`), never through StoreKit, so this test needs no
/// StoreKit configuration. The store's other answers are in `TipJarViewTests`.
final class TipJarUITests: RuntimeIssueFailingTestCase {
    private let identity = "5B1C9E44-7A2D-4F60-8E13-2D9A6C0B7F35"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// One stored CV, so that the list and its gear show instead of the first-run page.
    private func seed() throws -> String {
        let cv = """
        {"schemaVersion":1,"id":"\(identity)","revision":1,
         "createdAt":"2026-01-01T00:00:00Z","updatedAt":"2026-01-02T00:00:00Z","title":"Site Electrician",
         "personal":{"fullName":"Tomas Verlaine","professionalTitle":"","location":"","summary":""},
         "experiences":[],"education":[],"skills":[],"languages":[],"certifications":[],"profiles":[],"interests":[]}
        """
        return try JSONEncoder().encode(["\(identity).cv.json": cv]).base64EncodedString()
    }

    /// The tip jar over a store that sells the three sizes, open from Settings.
    @MainActor
    private func openTipJar() throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
            "-PrestoCVNextSeed", try seed(), "-PrestoCVNextTips", "offers",
        ]
        app.launch()
        let gear = app.buttons["settings.open"]
        XCTAssertTrue(gear.waitForExistence(timeout: 30))
        gear.tap()
        let row = app.buttons["settings.tips"]
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        row.tap()
        return app
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// The three sizes show, each with the price the store gives. A tip that goes through thanks the person and leaves
    /// the offers ready for another; the thank-you leaves with the screen.
    @MainActor
    func testTheOffersShowTheirPricesAndATipThanksUntilTheScreenLeaves() throws {
        let app = try openTipJar()
        let thanks = element("settings.tips.thanks", in: app)

        XCTAssertTrue(app.navigationBars["Support PrestoCV"].waitForExistence(timeout: 30))
        let rows = ["small", "medium", "large"].map { element("settings.tips.row.\($0)", in: app) }
        for (row, name) in zip(rows, ["Small tip", "Medium tip", "Large tip"]) {
            XCTAssertTrue(row.waitForExistence(timeout: 30), name)
            XCTAssertTrue(row.label.contains(name), row.label)
            XCTAssertTrue(row.label.contains("€"), row.label)
        }
        XCTAssertTrue(element("settings.tips.intro", in: app).exists)
        XCTAssertFalse(thanks.exists, "Nothing was bought yet")

        rows[0].tap()
        XCTAssertTrue(thanks.waitForExistence(timeout: 30))
        for row in rows {
            XCTAssertTrue(row.isEnabled, "\(row) can be chosen again after the thank-you")
        }
        XCTAssertFalse(app.buttons["settings.tips.retry"].exists)

        app.backButton.tap()
        let entry = app.buttons["settings.tips"]
        XCTAssertTrue(entry.waitForExistence(timeout: 30))
        entry.tap()
        XCTAssertTrue(rows[0].waitForExistence(timeout: 30))
        XCTAssertFalse(thanks.exists, "The thank-you left with the screen")
    }
}
