import UIKit
import XCTest

/// "Scan a CV" (#167): on a device whose camera scans, the import offers the row right under "Choose a PDF". It opens
/// the camera, and the pages saved open in the editor with their review, a blurry scan's too, under a notice that says
/// first to check every field, then that the CV was read from a scan (#682); at the largest text size its first words
/// and its actions stay in reach. A blank scan, more than ten pages, a camera not allowed and a camera that stops each
/// say so in an alert, and the text in the box stays; Cancel in the camera changes nothing.
///
/// The simulator has no camera, so it offers no scan (the first test). The other tests launch with
/// `-PrestoCVNextScanPages`, which gives the import a camera that scans and, in its place, a stand-in: its Save hands
/// over a scan of the corpus (`PrestoCVCore/Tests/ImportFixtures/scans`), read as the camera's pages are, and its Fail
/// and Cancel end it as the camera can. The system's camera and its question about the camera run outside the app,
/// where no UI test reaches. Each alert and the row keep a picture of the screen, for the review of what the person sees.
final class ImportScanUITests: RuntimeIssueFailingTestCase {
    /// The notice of a scan, in English, and what it adds when some text fits no field.
    private let scanCheck = "Check every field before you send your CV. It was imported from a scan, so some words may "
        + "be misread or missing."
    private let scanCopy = " Text that fits no field was not added; you can copy it."

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// The tests that run next start upright, also after a test that turned the device stopped on a failure.
    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
        try await super.tearDown()
    }

    // MARK: The row

    /// Without a camera that scans, as on the simulator and on a Mac, the import offers no scan.
    @MainActor
    func testNoScanWithoutACamera() {
        let app = openImport(scanning: nil)

        XCTAssertTrue(app.buttons["import.pdf.button"].exists, "The PDF's row is there")
        XCTAssertFalse(app.importScanButton.exists, "No camera, no scan")
    }

    /// "Scan a CV" sits right under "Choose a PDF", and VoiceOver reads it there, before the notes under the rows.
    @MainActor
    func testScanRowSitsUnderChooseAPDF() {
        let app = openImport(scanning: "europass", copying: "Leeds")
        let scan = app.importScanButton

        XCTAssertTrue(scan.waitForExistence(timeout: 30), "A camera that scans offers the scan")
        XCTAssertEqual(scan.label, "Scan a CV")
        XCTAssertGreaterThanOrEqual(scan.frame.minY, app.buttons["import.pdf.button"].frame.maxY - 1,
                                    "Under Choose a PDF")
        XCTAssertTrue(app.importPaste.waitForExistence(timeout: 30), "A text on the clipboard offers Paste")
        let identifiers = ["import.paste", "import.pdf.button", "import.scan.button", "import.pdf.footer", "import.privacy"]
        let read = app.descendants(matching: .any).matching(NSPredicate(format: "identifier IN %@", identifiers))
            .allElementsBoundByIndex.map(\.identifier)
        let order = read.reduce(into: [String]()) { order, id in if !order.contains(id) { order.append(id) } }
        XCTAssertEqual(order, identifiers)
        keepScreenshot("scan-row", of: app)
    }

    /// At the largest text size, upright and on its side, "Scan a CV" can be reached, is at least as tall as the
    /// smallest tap target and stays within the screen's width, its words wrapped.
    @MainActor
    func testScanRowIsReachableAtTheLargestTextSize() throws {
        let app = openImport(scanning: "europass", largestText: true)
        checkReach(in: app, "upright")
        keepScreenshot("scan-row-largest-text", of: app)
        guard try app.turnsToLandscape() else { return XCTFail("The import turns with the device") }
        checkReach(in: app, "on its side")
    }

    @MainActor
    private func checkReach(in app: XCUIApplication, _ way: String) {
        let scan = app.importScanButton
        app.scrollImport(until: scan, named: "Scan a CV, \(way)")
        XCTAssertGreaterThan(scan.frame.height, 43.99, "Scan a CV, \(way)")
        XCTAssertLessThanOrEqual(scan.frame.maxX, app.windows.firstMatch.frame.maxX + 0.5,
                                 "Scan a CV stays within the screen, \(way)")
    }

    // MARK: A scan saved

    /// The pages saved open in the editor as the CV they hold, with the notice of the scan's review over it: read from
    /// a scan, every field to check, and Review for the values flagged and the text to copy.
    @MainActor
    func testSavedScanOpensInTheEditorWithItsReview() {
        let app = openImport(scanning: "europass")
        openCamera(in: app).buttons["scan.standIn.save"].tap()

        let name = app.textFields["editor.field.fullName"]
        XCTAssertTrue(name.waitForExistence(timeout: 60), "The scan is read and opens in the editor")
        XCTAssertTrue((name.value as? String ?? "").contains("Giulia"), "The CV's name: \(name.value ?? "none")")
        let notice = checkScanNotice(in: app, reads: scanCheck + scanCopy, offersReview: true)
        XCTAssertLessThanOrEqual(notice.frame.maxY, name.frame.minY + 1, "The notice stands above the form")
        XCTAssertFalse(app.importBox.exists, "The editor takes the import's place")
        keepScreenshot("scan-europass-editor", of: app)
    }

    /// A blurry scan is read too, never refused: how sure the recognizer is of its words does not tell how sharp the scan
    /// is (#677). It opens in the editor under the scan's notice (#682), and Dismiss ends it. The headings of its sections
    /// that hold nothing are text to copy (#678), so the notice says so and offers Review; the notice of a scan with
    /// nothing flagged, Dismiss alone, is the review's unit test. A blurred reading may differ from the CV, so no field
    /// is compared.
    @MainActor
    func testBlurredScanOpensInTheEditor() {
        let app = openImport(scanning: "blurred")
        openCamera(in: app).buttons["scan.standIn.save"].tap()

        XCTAssertTrue(app.textFields["editor.field.fullName"].waitForExistence(timeout: 60),
                      "The scan is read and opens in the editor")
        XCTAssertFalse(app.alerts.firstMatch.exists, "No alert refuses the scan")
        XCTAssertFalse(app.importBox.exists, "The editor takes the import's place")
        let notice = checkScanNotice(in: app, reads: scanCheck + scanCopy, offersReview: true)
        keepScreenshot("scan-blurred-editor", of: app)

        app.buttons["import.review.notice.dismiss"].tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 30), "Dismiss ends the review")
    }

    /// At the largest text size the notice of a scan takes at most half the editor and scrolls inside (#682): its words
    /// start at its top with the check to make, and Review and Dismiss each come into view inside it, as tall as a tap
    /// target; Dismiss ends it.
    @MainActor
    func testScanNoticeAtTheLargestTextSize() {
        let app = openImport(scanning: "europass", largestText: true)
        openCamera(in: app).buttons["scan.standIn.save"].tap()

        let editor = app.descendants(matching: .any).matching(identifier: "shell.detail.opened").firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 60), "The scan is read and opens in the editor")
        let notice = app.scrollViews.containing(.any, identifier: "import.review.notice").firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 30), "The notice scrolls inside where the form is short of room")
        assertNotice(notice, of: editor, takesAtMost: 0.5, in: app)
        // A query by a string longer than 128 characters is refused: the label goes in a predicate
        let words = notice.staticTexts.matching(NSPredicate(format: "label == %@", scanCheck + scanCopy)).firstMatch
        XCTAssertTrue(words.exists, "The notice reads \(notice.staticTexts.allElementsBoundByIndex.map(\.label))")
        // The notice opens scrolled to its top, so its words start in it. XCUITest's bar reaches below the first line,
        // which the person sees through it: at the largest size on an iPhone the words start at 124 points, the bar
        // ends at 189.
        XCTAssertTrue(words.frame.minY >= notice.frame.minY - 1 && words.frame.minY < notice.frame.maxY - 44,
                      "The check to make shows first: words \(words.frame), notice \(notice.frame)")
        // Before any scroll, the notice shows its words from their top over at least 0.4 of the room from there to the
        // editor's end, or all of it when it is shorter: a quarter of the editor showed three words (#682). The frames
        // of the words and of Dismiss are whole, wherever the scroll view cuts them.
        let dismiss = app.buttons["import.review.notice.dismiss"]
        let shown = notice.frame.maxY - words.frame.minY
        let room = editor.frame.maxY - words.frame.minY
        let whole = dismiss.frame.maxY - words.frame.minY
        XCTAssertGreaterThanOrEqual(shown, min(room * 0.4, whole) - 1,
                                    "The notice shows \(shown) of \(room) points below its first line, of \(whole) "
                                    + "it needs: words \(words.frame), notice \(notice.frame), editor \(editor.frame)")
        keepScreenshot("scan-notice-largest-text", of: app)

        let actions = [("import.review.notice.review", "Review"), ("import.review.notice.dismiss", "Dismiss")]
        for (identifier, name) in actions {
            let button = app.buttons[identifier]
            guard scrollNotice(notice, toShow: button, named: name, in: app) else { return }
            XCTAssertTrue(button.isHittable, "\(name) comes into view inside the notice")
            XCTAssertGreaterThanOrEqual(button.frame.height, 43.99, "\(name) is at least 44 points tall")
        }
        app.buttons["import.review.notice.dismiss"].tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 30), "Dismiss ends the review")
    }

    /// Cancel in the camera leads back to the screen as it was: no alert, no import, the text in the box.
    @MainActor
    func testCancelInTheCameraChangesNothing() {
        let app = openImport(scanning: "europass", copying: "Leeds")
        app.pasteInImport("Leeds")
        let camera = openCamera(in: app)
        camera.buttons["scan.standIn.cancel"].tap()

        XCTAssertTrue(camera.buttons["scan.standIn.cancel"].waitForNonExistence(timeout: 30), "The camera closes")
        XCTAssertFalse(app.alerts.firstMatch.exists, "Cancel is no problem")
        XCTAssertFalse(app.buttons["import.cancel"].exists, "Nothing is read")
        XCTAssertEqual(app.importBox.value as? String, "Leeds", "The text stays")
        XCTAssertTrue(app.importScanButton.exists, "The scan can start again")
    }

    // MARK: Problems

    /// A scan with no text on it says to scan again, flat and in good light.
    @MainActor
    func testBlankScanSaysNoTextFound() {
        let app = openImport(scanning: "blank", copying: "Leeds")
        app.pasteInImport("Leeds")
        openCamera(in: app).buttons["scan.standIn.save"].tap()

        checkAlert(in: app, title: "No Text Found", message: "Scan your CV again, flat, in good light.",
                   screenshot: "alert-scan-no-text")
    }

    /// Eleven pages are more than a CV: the scan is refused before any page is read.
    @MainActor
    func testElevenPagesAreRefused() {
        let app = openImport(scanning: "eleven", copying: "Leeds")
        app.pasteInImport("Leeds")
        openCamera(in: app).buttons["scan.standIn.save"].tap()

        checkAlert(in: app, title: "Too Many Pages Scanned", message: "Scan only your CV, at most 10 pages.",
                   screenshot: "alert-scan-too-many-pages")
    }

    /// A camera that stops says the scan was not saved.
    @MainActor
    func testCameraThatStopsSaysNotSaved() {
        let app = openImport(scanning: "europass", copying: "Leeds")
        app.pasteInImport("Leeds")
        openCamera(in: app).buttons["scan.standIn.fail"].tap()

        checkAlert(in: app, title: "Scan Not Saved", message: "The camera stopped. Try again.",
                   screenshot: "alert-scan-failed")
    }

    /// A camera the person did not allow opens no camera: the alert says where to allow it and offers to go there.
    @MainActor
    func testCameraNotAllowedOffersSettings() {
        let app = openImport(scanning: "denied", copying: "Leeds")
        app.pasteInImport("Leeds")
        let scan = app.importScanButton
        app.scrollImport(until: scan, named: "Scan a CV")
        scan.tap()

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["scan.standIn.save"].exists, "No camera opens")
        XCTAssertTrue(alert.buttons["Open Settings"].exists, "The alert offers the app's Settings")
        checkAlert(in: app, title: "Camera Not Allowed", message: "Allow PrestoCV to use the camera in Settings.",
                   screenshot: "alert-camera-not-allowed")
    }

    /// A camera the device turns off (Screen Time, or a profile) opens no camera: the alert says it is not available,
    /// with OK alone, as the app's page in Settings cannot turn it on.
    @MainActor
    func testCameraRestrictedSaysNotAvailable() {
        let app = openImport(scanning: "restricted", copying: "Leeds")
        app.pasteInImport("Leeds")
        let scan = app.importScanButton
        app.scrollImport(until: scan, named: "Scan a CV")
        scan.tap()

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["scan.standIn.save"].exists, "No camera opens")
        checkAlert(in: app, title: "Camera Not Available", message: "The camera is turned off on this device.",
                   screenshot: "alert-camera-not-available")
    }

    // MARK: Helpers

    /// Launches on an empty store and opens the import from the first run, with the camera's fixture when one is given
    /// (`europass`, `blank`, `blurred`, `eleven`, `denied` or `restricted`); with a text, the app copies it at launch.
    @MainActor
    private func openImport(scanning pages: String?, largestText: Bool = false,
                            copying text: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
        ]
        if let pages {
            app.launchArguments += ["-PrestoCVNextScanPages", pages]
        }
        if let text {
            app.copiesAtLaunch(text)
        }
        if largestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        let start = app.buttons["start.import"]
        XCTAssertTrue(start.waitForExistence(timeout: 30), "The first run offers the import")
        start.tap()
        XCTAssertTrue(app.importBox.waitForExistence(timeout: 30), "The import opens")
        return app
    }

    /// Taps "Scan a CV" and waits for the camera's stand-in.
    @MainActor
    @discardableResult
    private func openCamera(in app: XCUIApplication) -> XCUIApplication {
        let scan = app.importScanButton
        app.scrollImport(until: scan, named: "Scan a CV")
        scan.tap()
        XCTAssertTrue(app.buttons["scan.standIn.save"].waitForExistence(timeout: 30), "The camera opens")
        return app
    }

    /// The alert names the problem in its title and says what to do in its message; only a camera the person did not
    /// allow offers Settings. Once it is closed with OK, the screen is back with the text of the box as it was.
    @MainActor
    private func checkAlert(in app: XCUIApplication, title: String, message: String, screenshot: String,
                            file: StaticString = #filePath, line: UInt = #line) {
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 60), "An alert says why", file: file, line: line)
        XCTAssertEqual(alert.label, title, "The title names the problem", file: file, line: line)
        XCTAssertTrue(alert.staticTexts[message].exists, "The message: \(message)", file: file, line: line)
        XCTAssertEqual(alert.buttons["Open Settings"].exists, title == "Camera Not Allowed",
                       "Only a camera not allowed offers Settings", file: file, line: line)
        keepScreenshot(screenshot, of: app)
        alert.buttons["OK"].tap()

        XCTAssertTrue(alert.waitForNonExistence(timeout: 30), file: file, line: line)
        XCTAssertEqual(app.importBox.value as? String, "Leeds", "The text stays", file: file, line: line)
    }

    /// Waits for the notice of a scan's review and checks it: its words are `words`, one element that VoiceOver reads
    /// first, then Review, only when the sheet has something to show (`offersReview`), then Dismiss, each an element of
    /// its own, in that order on the screen too. Review opens the sheet with a value to check or the text to copy.
    @MainActor
    @discardableResult
    private func checkScanNotice(in app: XCUIApplication, reads words: String, offersReview: Bool,
                                 file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let notice = app.descendants(matching: .any).matching(identifier: "import.review.notice").firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 30), "The scan opens with its notice", file: file, line: line)
        // XCUITest also lists each button's title as a text inside the notice, after the words
        let texts = notice.staticTexts.allElementsBoundByIndex
        XCTAssertEqual(texts.first?.label, words, "The notice's words come first", file: file, line: line)
        let labels = texts.map(\.label)
        XCTAssertEqual(labels.filter { $0 == words }.count, 1, "The notice's words are one element: \(labels)",
                       file: file, line: line)
        let buttons = notice.buttons.allElementsBoundByIndex
        let actions = (offersReview ? ["import.review.notice.review"] : []) + ["import.review.notice.dismiss"]
        XCTAssertEqual(buttons.map(\.identifier), actions, "The notice's actions, in the order VoiceOver reads them",
                       file: file, line: line)
        if let first = buttons.first, let text = texts.first {
            XCTAssertLessThanOrEqual(text.frame.maxY, first.frame.minY + 1, "The words stand above the actions",
                                     file: file, line: line)
        }
        let review = app.buttons["import.review.notice.review"]
        guard offersReview else { return notice }
        review.tap()
        let done = app.buttons["import.review.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 30), "Review opens the sheet", file: file, line: line)
        let listed = ["import.review.entry.1", "import.review.notImported"].contains {
            app.descendants(matching: .any).matching(identifier: $0).firstMatch.exists
        }
        XCTAssertTrue(listed, "The sheet shows a value to check or the text to copy", file: file, line: line)
        keepScreenshot("scan-review-sheet", of: app)
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 30), "Done closes the sheet", file: file, line: line)
        return notice
    }

    /// Keeps a picture of the whole screen, alerts included, for the review of what the person sees.
    @MainActor
    private func keepScreenshot(_ name: String, of app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}

private extension XCUIApplication {
    /// The row that opens the camera to scan a printed CV.
    var importScanButton: XCUIElement {
        buttons["import.scan.button"]
    }
}
