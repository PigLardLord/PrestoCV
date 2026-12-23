import UIKit
import XCTest

/// "Scan a CV" (#167): on a device whose camera scans, the import opens the camera, and the pages saved open in the
/// editor with their review, a blurry scan's too, under a notice that says first to check every field, then that the CV
/// was read from a scan (#682).
///
/// The simulator has no camera: the tests launch with `-PrestoCVNextScanPages`, which gives the import a camera that
/// scans and, in its place, a stand-in whose Save hands over a scan of the corpus
/// (`PrestoCVCore/Tests/ImportFixtures/scans`), read as the camera's pages are. The system's camera and its question
/// about the camera run outside the app, where no UI test reaches. The row, the scans that give no CV, the camera
/// cancelled or not allowed and their alerts are in `ImportViewTests` and `ImportProblemWordsTests`; the row's reach at
/// the largest text size is in `ImportPasteUITests`, and the notice's room there in `ImportReviewUITests`.
final class ImportScanUITests: RuntimeIssueFailingTestCase {
    /// The notice of a scan, in English, and what it adds when some text fits no field.
    private let scanCheck = "Check every field before you send your CV. It was imported from a scan, so some words may "
        + "be misread or missing."
    private let scanCopy = " Text that fits no field was not added; you can copy it."

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Tests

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

    // MARK: Helpers

    /// Launches on an empty store with the camera's fixture (`europass` or `blurred`), and opens the import from the
    /// first run.
    @MainActor
    private func openImport(scanning pages: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
            "-PrestoCVNextScanPages", pages,
        ]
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
