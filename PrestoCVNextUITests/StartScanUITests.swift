import XCTest

/// "Scan a CV" among the ways to start (#679): on a device whose camera scans, the New CV sheet of "+" offers it. A tap
/// closes the sheet and opens the camera over the import screen; Cancel in the camera leaves the import screen,
/// which offers no scan of its own (#916). When the camera stops, Scan again in the alert opens it again, and the pages
/// saved open in the editor under the notice of their review. The
/// row's place, words and size, on the welcome and at the largest text too, are in `StartScanViewTests`.
///
/// The simulator has no camera: `-PrestoCVNextScanPages europass` gives the app a camera that scans and, in its place,
/// a stand-in whose Save hands over a scan of the corpus and whose Fail and Cancel end it as the camera can.
final class StartScanUITests: RuntimeIssueFailingTestCase {
    private let identity = "6B2E9C41-7D35-4A8F-9E10-3C5B7D9A1F24"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Launching

    /// Launches in English over a store of its own, with one stored CV and the camera's stand-in.
    @MainActor
    private func launch() throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
            "-PrestoCVNextSeed", try seed(), "-PrestoCVNextScanPages", "europass",
        ]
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

    // MARK: The journey

    /// "+" opens the ways to start at half height on an iPhone, with an X at the leading side of the bar that reads
    /// "Close" and closes the sheet (#695). Then the scan: Cancel in the camera changes nothing, a camera that stops
    /// can be opened again from its alert, and Save opens the CV the pages hold.
    @MainActor
    func testNewCVFromTheSheetThroughTheCameraToTheReview() throws {
        let app = try launch()
        let welcome = app.descendants(matching: .any).matching(identifier: "firstRun.title").firstMatch
        var sheet = openSheet(in: app)
        XCTAssertFalse(welcome.exists, "The store was used: no welcome")
        XCTAssertTrue(sheet.buttons["start.examples"].exists)
        let close = app.buttons["start.cancel"]
        XCTAssertTrue(close.waitForExistence(timeout: 30))
        XCTAssertEqual(close.label, "Close", "The X reads its words")
        XCTAssertLessThan(close.frame.midX, sheet.frame.midX, "The X stands at the leading side of the bar")
        let window = app.windows.firstMatch
        if window.horizontalSizeClass != .regular {
            XCTAssertGreaterThan(close.frame.minY, window.frame.height / 3, "Half height: the bar is low")
        }
        close.tap()
        XCTAssertTrue(app.buttons["start.blank"].waitForNonExistence(timeout: 30), "The X closes the sheet")

        sheet = openSheet(in: app)
        sheet.buttons["start.scan"].tap()
        let cancel = app.buttons["scan.standIn.cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 30), "The camera opens at once")
        XCTAssertFalse(close.exists, "The sheet has closed")
        cancel.tap()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 30), "The camera closes")
        XCTAssertTrue(app.importBox.waitForExistence(timeout: 30), "The import screen shows")
        XCTAssertFalse(app.alerts.firstMatch.exists, "Cancel is no problem")
        XCTAssertFalse(app.buttons["import.cancel"].exists, "Nothing is read")
        XCTAssertFalse(close.exists, "The sheet stays closed")

        XCTAssertFalse(app.buttons["Scan a CV"].exists, "The import screen has no row for the scan")

        if window.horizontalSizeClass != .regular { app.backButton.tap() }
        sheet = openSheet(in: app)
        sheet.buttons["start.scan"].tap()
        let fail = app.buttons["scan.standIn.fail"]
        XCTAssertTrue(fail.waitForExistence(timeout: 30), "The camera opens from the sheet again")
        fail.tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30), "An alert says that the camera stopped")
        XCTAssertEqual(alert.label, "Scan not saved")
        keepScreenshot("alert-scan-again")
        alert.buttons["Scan again"].tap()
        let save = app.buttons["scan.standIn.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 30), "The camera opens again")
        save.tap()

        let name = app.editorCard
        XCTAssertTrue(name.waitForExistence(timeout: 60), "The scan is read and opens in the editor")
        XCTAssertTrue(name.label.contains("Giulia"), "The card names the person: \(name.label)")
        XCTAssertFalse(app.alerts.firstMatch.exists, "No alert refuses the scan")
        XCTAssertFalse(app.importBox.exists, "The editor takes the import's place")
        let notice = checkScanNotice(in: app)
        XCTAssertLessThanOrEqual(notice.frame.maxY, name.frame.minY + 1, "The notice stands above the form")
        keepScreenshot("scan-europass-editor")

        app.buttons["import.review.notice.dismiss"].tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 30), "Dismiss ends the review")
    }

    /// The notice of the scan's review: VoiceOver reads its title, then its words, one element, then the row that leads
    /// to the review, then Dismiss, the X at the corner. The row stands under the words. It opens the sheet with a
    /// value to check or the text to copy.
    @MainActor
    private func checkScanNotice(in app: XCUIApplication) -> XCUIElement {
        let words = "Check every field before you send your CV. It was imported from a scan, so some words may be "
            + "misread or missing. Text that does not match any field was not added; you can copy it."
        let notice = app.descendants(matching: .any).matching(identifier: "import.review.notice").firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 30), "The scan opens with its notice")
        // XCUITest also lists each button's title as a text inside the notice, after the words
        let texts = notice.staticTexts.allElementsBoundByIndex
        let labels = texts.map(\.label)
        let title = labels.firstIndex(of: "Imported from your CV")
        let first = labels.firstIndex(of: words)
        XCTAssertNotNil(title, "The notice has its title: \(labels)")
        XCTAssertTrue((title ?? .max) < (first ?? .min), "The title comes before the words: \(labels)")
        XCTAssertEqual(labels.filter { $0 == words }.count, 1, "The notice's words are one element: \(labels)")
        let buttons = notice.buttons.allElementsBoundByIndex
        XCTAssertEqual(
            buttons.map(\.identifier), ["import.review.notice.review", "import.review.notice.dismiss"],
            "The notice's actions, in the order VoiceOver reads them")
        if let first {
            let review = app.buttons["import.review.notice.review"].frame
            XCTAssertLessThanOrEqual(texts[first].frame.maxY, review.minY + 1, "The words stand above the row")
        }
        app.buttons["import.review.notice.review"].tap()
        let done = app.buttons["import.review.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 30), "Review opens the sheet")
        let listed = ["import.review.entry.1", "import.review.notImported"].contains {
            app.descendants(matching: .any).matching(identifier: $0).firstMatch.exists
        }
        XCTAssertTrue(listed, "The sheet shows a value to check or the text to copy")
        keepScreenshot("scan-review-sheet")
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 30), "Done closes the sheet")
        return notice
    }

    /// Keeps a picture of the whole screen, for the review of what the person sees.
    @MainActor
    private func keepScreenshot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
