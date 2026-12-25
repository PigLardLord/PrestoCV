import XCTest

/// The CV's page beside its form on an iPad held sideways (#703): it follows what the person types, Export opens the
/// share sheet at once, and an iPad held upright has no page beside the form and exports from its sheet. The page is
/// for the eye only, so the count under it says a PDF was made, and the name of the file shared says from which text.
/// An iPhone has no such page: the tests are skipped there. The pause, the order of the exports and the share are the
/// model's (`LivePreviewTests`).
final class LivePreviewUITests: RuntimeIssueFailingTestCase {

    private let identity = "6B1F6C1E-1B8C-4C1B-9D55-1F3B2C8B7A03"

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "Only an iPad has room for the page")
    }

    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
        try await super.tearDown()
    }

    /// Held sideways the page stands beside the form, makes the PDF of the name just typed, and Export shares it with
    /// no sheet of the export; turned upright, the page goes and Export opens the sheet.
    @MainActor
    func testThePageFollowsTheFormAndGoesWhenTheIPadIsUpright() throws {
        let app = try XCUIApplication.seeded(
            [(identity, XCUIApplication.storedCV(identity: identity, title: "Site foreman"))],
            startsInFirst: true, arguments: ["-PrestoCVNextShareStandIn"])
        app.launch()
        app.waitForForm(of: "Site foreman")
        let turned = try app.turnsToLandscape()
        XCTAssertTrue(turned, "The app turns with the iPad")

        let pages = app.staticTexts["export.pages"]
        XCTAssertTrue(pages.waitForExistence(timeout: 60), "The page shows beside the form")
        XCTAssertTrue(app.editorCard.exists, "The form stays beside the page")
        XCTAssertGreaterThan(pages.frame.midX, app.editorCard.frame.maxX, "The page stands after the form")
        XCTAssertFalse(app.buttons["export.share"].exists, "Export in the bar is the one way to share")
        keepScreenshot("The page beside the form", of: app)

        app.openDetails()
        let name = app.textInput("editor.field.fullName")
        name.tap()
        name.typeText(" Junior")
        XCTAssertTrue(pages.exists, "The page stays beside the personal details")
        app.leaveDetailsPage()

        app.buttons["editor.export"].tap()
        let fileName = app.element("share.standIn.fileName")
        XCTAssertTrue(fileName.waitForExistence(timeout: 60), "Export opens the share sheet at once")
        XCTAssertTrue(fileName.label.contains("Junior"), "The PDF is of the text just typed: \(fileName.label)")
        XCTAssertFalse(app.buttons["export.close"].exists, "No sheet of the export opens")
        app.buttons["share.standIn.cancel"].tap()
        XCTAssertTrue(fileName.waitForNonExistence(timeout: 30), "The share sheet closes")

        XCTAssertTrue(app.turn(to: .portrait), "The app turns back")
        XCTAssertTrue(pages.waitForNonExistence(timeout: 30), "Upright, the form stands alone")
        app.buttons["editor.export"].tap()
        XCTAssertTrue(app.buttons["export.close"].waitForExistence(timeout: 30), "Export opens its sheet")
        XCTAssertTrue(pages.waitForExistence(timeout: 60), "The sheet makes the PDF")
    }

    /// See all, under the page, shows the page of all the designs, and Done takes it away.
    @MainActor
    func testSeeAllOpensTheDesignsOverTheForm() throws {
        let app = try XCUIApplication.seeded(
            [(identity, XCUIApplication.storedCV(identity: identity, title: "Site foreman"))], startsInFirst: true)
        app.launch()
        app.waitForForm(of: "Site foreman")
        let turned = try app.turnsToLandscape()
        XCTAssertTrue(turned, "The app turns with the iPad")
        XCTAssertTrue(app.staticTexts["export.pages"].waitForExistence(timeout: 60), "The page shows beside the form")

        app.buttons["look.seeAll"].tap()
        let done = app.buttons["look.all.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 30), "The designs show in a sheet")
        keepScreenshot("All the designs", of: app)
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 30), "Done takes the designs away")
    }

    @MainActor
    private func keepScreenshot(_ name: String, of app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
