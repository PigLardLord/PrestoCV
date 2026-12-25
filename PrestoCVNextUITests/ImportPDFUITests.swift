import UIKit
import XCTest

/// The import of a PDF (#404, 5-13c) through what only the system shows: "Choose a PDF" opens its picker of files, the
/// alert of a camera not allowed offers Settings, and a PDF copied in Files is pasted with the system's paste button
/// and opens in the editor; the text in the box stays until then. The PDF is the synthetic corpus's
/// (`PrestoCVCore/Tests/ImportFixtures`), an invented person's CV with its text.
///
/// A UI test cannot pick a file in the system's picker, which runs in another process: it only opens and cancels it.
/// Reading a picked file is covered by `ImportFileTests` and the file adapter's tests, a scanned PDF by the package's
/// `VisionTextRecognizerTests`, the rows and the alerts of a PDF by `ImportViewTests` and `ImportProblemWordsTests`,
/// and the row's reach at the largest text size by `ImportPasteUITests`.
final class ImportPDFUITests: RuntimeIssueFailingTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Tests

    /// "Choose a PDF" opens the system's picker of files, and its Cancel leads back to the screen as it was: the same
    /// text, no read and no alert. "Scan a CV" with a camera the person did not allow opens no camera: the alert says
    /// where to allow it, and the text stays. A PDF pasted then opens in the editor as the CV it holds, in place of the
    /// import. Its text was the PDF's own, so no notice says it was read from a scan.
    @MainActor
    func testPickerAndRefusedCameraKeepTheTextThenAPastedPDFOpens() throws {
        let app = openImport(copying: "Leeds")
        app.pasteInImport("Leeds")
        let choose = app.importPDFButton
        app.scrollImport(until: choose, named: "Choose a PDF")
        choose.tap()

        let cancel = app.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 30), "The picker of files opens")
        XCTAssertFalse(choose.canBeTapped(in: app), "The picker covers the screen")
        cancel.tap()

        XCTAssertTrue(cancel.waitForNonExistence(timeout: 30), "Cancel closes the picker")
        XCTAssertTrue(choose.canBeTapped(in: app), "The screen is back")
        XCTAssertEqual(app.importBox.value as? String, "Leeds", "The text stays")
        XCTAssertFalse(app.buttons["import.cancel"].exists, "Nothing is read")
        XCTAssertFalse(app.alerts.firstMatch.exists, "Cancel is no problem")

        let scan = app.buttons["import.scan.button"]
        app.scrollImport(until: scan, named: "Scan a CV")
        scan.tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30), "An alert says why no camera opens")
        XCTAssertEqual(alert.label, "Camera Not Allowed", "The title names the problem")
        XCTAssertTrue(alert.staticTexts["Allow PrestoCV to use the camera in Settings."].exists)
        XCTAssertTrue(alert.buttons["Open Settings"].exists, "The alert offers the app's Settings")
        XCTAssertFalse(app.buttons["scan.standIn.save"].exists, "No camera opens")
        keepScreenshot("alert-camera-not-allowed", of: app)
        alert.buttons["OK"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 30))
        XCTAssertEqual(app.importBox.value as? String, "Leeds", "The text stays")

        try pastePDF("en-emily/linkedin", in: app)
        let name = app.editorCard
        XCTAssertTrue(name.waitForExistence(timeout: 30), "The PDF is read and opens in the editor")
        XCTAssertTrue(name.label.hasPrefix("Emily Carter"), "The card names the person: \(name.label)")
        XCTAssertFalse(app.importBox.exists, "The editor takes the import's place")
        XCTAssertFalse(scanNotice(in: app).exists, "A PDF with text is no scan")
    }

    // MARK: Helpers

    /// Launches on an empty store, with a camera the person did not allow, and opens the import from the first run; the
    /// app copies the text at launch.
    @MainActor
    private func openImport(copying text: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
            "-PrestoCVNextScanPages", "denied",
        ]
        app.copiesAtLaunch(text)
        app.launch()
        let start = app.buttons["start.import"]
        XCTAssertTrue(start.waitForExistence(timeout: 30), "The first run offers the import")
        start.tap()
        XCTAssertTrue(app.importBox.waitForExistence(timeout: 30), "The import opens")
        return app
    }

    /// Puts a PDF of the corpus on the system's pasteboard, as Files copies one, comes back to the import as from
    /// Files, and pastes it with the paste button.
    @MainActor
    private func pastePDF(_ name: String, in app: XCUIApplication) throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: (name as NSString).lastPathComponent,
                                                           withExtension: "pdf"), "\(name).pdf is in the test bundle")
        UIPasteboard.general.setData(try Data(contentsOf: url), forPasteboardType: "com.adobe.pdf")
        app.comeBackToImport()
        let paste = app.importPaste
        app.scrollImport(until: paste, named: "Paste")
        paste.tap()
    }

    /// Keeps a picture of the whole screen, alerts included, for the review of what the person sees.
    @MainActor
    private func keepScreenshot(_ name: String, of app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// The words of the notice of a scan's review, in English: every field to check, since the CV was read from a scan.
    private func scanNotice(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "import.review.notice").staticTexts
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Check every field before you send your CV. It was "
                                  + "imported from a scan, so some words may be misread or missing.")).firstMatch
    }
}

private extension XCUIApplication {
    /// The button that opens the system's picker of files for a PDF.
    var importPDFButton: XCUIElement {
        buttons["import.pdf.button"]
    }
}
