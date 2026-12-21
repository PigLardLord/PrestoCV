import XCTest

/// "Scan a CV" among the ways to start (#679): on a device whose camera scans, the New CV sheet and the welcome of a first
/// run offer it right under "Paste or import a CV". A tap closes the sheet and opens the camera over the import screen;
/// the pages saved open in the editor with their review, as a scan started from the import screen does, and Cancel in the
/// camera leaves the import screen.
///
/// The simulator has no camera, so it offers no scan (the first test). The other tests launch with
/// `-PrestoCVNextScanPages europass`, which gives the app a camera that scans and, in its place, a stand-in whose Save
/// hands over a scan of the corpus and whose Cancel ends it as the camera can.
final class StartScanUITests: RuntimeIssueFailingTestCase {
    private let identity = "6B2E9C41-7D35-4A8F-9E10-3C5B7D9A1F24"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Launching

    /// Launches in English over a store of its own, with one stored CV unless it is a first run, and with the camera's
    /// stand-in when `scanning` is true.
    @MainActor
    private func launch(firstRun: Bool = false, scanning: Bool = true, largestText: Bool = false) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
        ]
        if !firstRun {
            app.launchArguments += ["-PrestoCVNextSeed", try seed()]
        }
        if scanning {
            app.launchArguments += ["-PrestoCVNextScanPages", "europass"]
        }
        if largestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        return app
    }

    /// One stored CV, so that the store was used and "+" in the list's bar offers the ways to start in a sheet.
    private func seed() throws -> String {
        let cv = """
        {"schemaVersion":1,"id":"\(identity)","revision":1,
         "createdAt":"2026-01-01T00:00:00Z","updatedAt":"2026-01-02T00:00:00Z","title":"Site Electrician",
         "personal":{"fullName":"Tomas Verlaine","professionalTitle":"","location":"","summary":""},
         "experiences":[],"education":[],"skills":[],"languages":[],"certifications":[],"profiles":[],"interests":[]}
        """
        return try JSONEncoder().encode(["\(identity).cv.json": cv]).base64EncodedString()
    }

    /// Opens the New CV sheet with "+" and returns it. On an iPad the empty list beside a draft offers the same buttons,
    /// so every button is looked for inside the sheet.
    @MainActor
    private func openSheet(in app: XCUIApplication) -> XCUIElement {
        let add = app.buttons["shell.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 30), "The list offers +")
        add.tap()
        let sheet = app.descendants(matching: .any).matching(identifier: "start.sheet").firstMatch
        XCTAssertTrue(sheet.buttons["start.import"].waitForExistence(timeout: 30), "The sheet opens")
        return sheet
    }

    /// The identifiers of the ways to start, in the order VoiceOver reads them.
    @MainActor
    private func readOrder(in container: XCUIElement) -> [String] {
        let identifiers = ["start.import", "start.scan", "start.examples", "start.blank"]
        let read = container.descendants(matching: .any).matching(NSPredicate(format: "identifier IN %@", identifiers))
            .allElementsBoundByIndex.map(\.identifier)
        return read.reduce(into: [String]()) { order, id in if !order.contains(id) { order.append(id) } }
    }

    // MARK: Where it shows

    /// Without a camera that scans, as on the simulator and on a Mac, the sheet offers the three ways of before.
    @MainActor
    func testNoScanWithoutACamera() throws {
        let app = try launch(scanning: false)
        let sheet = openSheet(in: app)

        XCTAssertTrue(sheet.buttons["start.examples"].exists)
        XCTAssertFalse(sheet.buttons["start.scan"].exists, "No camera, no scan")
    }

    /// In the New CV sheet "Scan a CV" sits right under "Paste or import a CV", above the examples, and VoiceOver reads
    /// it there, with a hint that says the camera opens.
    @MainActor
    func testTheSheetOffersScanRightUnderTheImport() throws {
        let app = try launch()
        let sheet = openSheet(in: app)
        let importing = sheet.buttons["start.import"]
        let scan = sheet.buttons["start.scan"]
        let examples = sheet.buttons["start.examples"]

        XCTAssertTrue(scan.waitForExistence(timeout: 30), "A camera that scans offers the scan")
        XCTAssertEqual(scan.label, "Scan a CV, With the camera, page by page", "The title first, then its line")
        XCTAssertGreaterThanOrEqual(scan.frame.minY, importing.frame.maxY - 1, "Under Paste or import a CV")
        XCTAssertLessThanOrEqual(scan.frame.maxY, examples.frame.minY + 1, "Above the examples")
        XCTAssertEqual(scan.frame.width, importing.frame.width, accuracy: 1, "As wide as the other ways")
        XCTAssertGreaterThan(scan.frame.height, 43.99, "At least the smallest tap target")
        XCTAssertEqual(readOrder(in: sheet), ["start.import", "start.scan", "start.examples", "start.blank"])
    }

    /// The welcome of a first run offers the same four ways, the scan right under the import. The welcome is the only
    /// screen then, so the buttons are looked for in the whole app: the welcome's own identifier does not reach
    /// XCUITest's tree, where the root's scroll view stands in its place.
    @MainActor
    func testTheWelcomeOffersScanRightUnderTheImport() throws {
        let app = try launch(firstRun: true)
        let scan = app.buttons["start.scan"]

        XCTAssertTrue(scan.waitForExistence(timeout: 30), "A camera that scans offers the scan")
        XCTAssertTrue(app.staticTexts["firstRun.title"].exists, "The welcome shows")
        XCTAssertEqual(readOrder(in: app), ["start.import", "start.scan", "start.examples", "start.blank"])
        XCTAssertGreaterThanOrEqual(scan.frame.minY, app.buttons["start.import"].frame.maxY - 1)
    }

    /// At the largest text size "Scan a CV" in the sheet keeps its words whole within the screen's width, is at least as
    /// tall as the smallest tap target, and can be tapped.
    @MainActor
    func testScanIsReachableAtTheLargestTextSize() throws {
        let app = try launch(largestText: true)
        let sheet = openSheet(in: app)
        let scan = sheet.buttons["start.scan"]

        XCTAssertTrue(scan.waitForExistence(timeout: 30))
        XCTAssertGreaterThan(scan.frame.height, 43.99)
        XCTAssertLessThanOrEqual(scan.frame.maxX, app.windows.firstMatch.frame.maxX + 0.5, "Within the screen")
        XCTAssertTrue(scan.canBeTapped(in: app), "Reached without scrolling past the import")
        scan.tap()
        XCTAssertTrue(app.buttons["scan.standIn.save"].waitForExistence(timeout: 30), "The camera opens")
    }

    // MARK: What a tap does

    /// A tap closes the sheet and opens the camera at once; the pages saved open in the editor with the review's notice.
    @MainActor
    func testScanFromTheSheetOpensTheCameraThenTheReview() throws {
        let app = try launch()
        let sheet = openSheet(in: app)
        sheet.buttons["start.scan"].tap()

        let save = app.buttons["scan.standIn.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 30), "The camera opens at once")
        XCTAssertFalse(app.buttons["start.cancel"].exists, "The sheet has closed")
        save.tap()

        let name = app.textFields["editor.field.fullName"]
        XCTAssertTrue(name.waitForExistence(timeout: 60), "The scan is read and opens in the editor")
        XCTAssertTrue((name.value as? String ?? "").contains("Giulia"), "The CV's name: \(name.value ?? "none")")
        XCTAssertTrue(app.buttons["import.review.notice.review"].waitForExistence(timeout: 30),
                      "The notice offers the review")
    }

    /// Cancel in the camera leaves the import screen, with no alert and nothing read, and its own "Scan a CV" to try
    /// again.
    @MainActor
    func testCancelInTheCameraLeavesTheImportScreen() throws {
        let app = try launch()
        let sheet = openSheet(in: app)
        sheet.buttons["start.scan"].tap()

        let cancel = app.buttons["scan.standIn.cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 30), "The camera opens at once")
        cancel.tap()

        XCTAssertTrue(cancel.waitForNonExistence(timeout: 30), "The camera closes")
        XCTAssertTrue(app.importBox.waitForExistence(timeout: 30), "The import screen shows")
        XCTAssertFalse(app.alerts.firstMatch.exists, "Cancel is no problem")
        XCTAssertFalse(app.buttons["import.cancel"].exists, "Nothing is read")
        XCTAssertFalse(app.buttons["start.cancel"].exists, "The sheet stays closed")
        XCTAssertTrue(app.buttons["import.scan.button"].exists, "The import screen offers the scan again")
    }
}
