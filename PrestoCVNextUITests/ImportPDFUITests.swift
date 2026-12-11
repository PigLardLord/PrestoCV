import UIKit
import XCTest

/// The import of a PDF (#404, 5-13c): a PDF copied in Files is pasted with the system's paste button and opens in the
/// editor, a scanned PDF under the notice of a scan (#682), a PDF with no text that can be read says to choose a
/// sharper copy, a PDF with a password says so in the alert's title (#640), "Choose a PDF" opens the system's picker of
/// files, and the text in the box stays through all of it. The PDFs are the synthetic corpus's
/// (`PrestoCVCore/Tests/ImportFixtures`): an invented person's CV with its text, an invented person's CV scanned, and a
/// page with no text; the PDF with a password is made by the test.
///
/// A UI test cannot pick a file in the system's picker, which runs in another process: it only opens and cancels it.
/// Reading a picked file is covered by `ImportFileTests` and the file adapter's tests. XCUITest shows neither the
/// header trait nor a hint, so the PDF's title is found by its words and its place.
final class ImportPDFUITests: RuntimeIssueFailingTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// The tests that run next start upright, also after a test that turned the device stopped on a failure.
    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
        try await super.tearDown()
    }

    // MARK: Pasting a PDF

    /// A PDF pasted opens in the editor as the CV it holds, in place of the import. Its text was the PDF's own, so no
    /// notice says it was read from a scan.
    @MainActor
    func testPastedPDFOpensInTheEditor() throws {
        let app = openImport()
        try pastePDF("en-emily/linkedin", in: app)

        let name = app.textFields["editor.field.fullName"]
        XCTAssertTrue(name.waitForExistence(timeout: 30), "The PDF is read and opens in the editor")
        XCTAssertEqual(name.value as? String, "Emily Carter")
        XCTAssertFalse(app.importBox.exists, "The editor takes the import's place")
        XCTAssertFalse(scanNotice(in: app).exists, "A PDF with text is no scan")
    }

    /// A scanned PDF, whose pages are pictures, is read by recognising them and opens in the editor under the notice of
    /// a scan: every field needs a check (#682).
    @MainActor
    func testScannedPDFOpensUnderTheScanNotice() throws {
        let app = openImport()
        try pastePDF("scans/it-giulia-europass", in: app)

        let name = app.textFields["editor.field.fullName"]
        XCTAssertTrue(name.waitForExistence(timeout: 60), "The scanned PDF is read and opens in the editor")
        XCTAssertTrue((name.value as? String ?? "").contains("Giulia"), "The CV's name: \(name.value ?? "none")")
        let notice = scanNotice(in: app)
        XCTAssertTrue(notice.waitForExistence(timeout: 30), "The notice says to check every field of a scan")
        XCTAssertEqual(notice.label, "Check every field before you send your CV. It was imported from a scan, so some "
                       + "words may be misread or missing. Text that fits no field was not added; you can copy it.")
        let actions = app.descendants(matching: .any).matching(identifier: "import.review.notice").firstMatch
            .buttons.allElementsBoundByIndex.map(\.identifier)
        XCTAssertEqual(actions, ["import.review.notice.review", "import.review.notice.dismiss"],
                       "The values to check and the text to copy are in the review's sheet")
    }

    /// A PDF with no text that can be read shows why in the alert, and OK leads back to the screen with the text of the
    /// box as it was.
    @MainActor
    func testPDFWithoutTextShowsWhatToDo() throws {
        let app = openImport(copying: "Leeds")
        app.pasteInImport("Leeds")
        try pastePDF("scan/scan", in: app)

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30))
        XCTAssertEqual(alert.label, "No Text in This PDF", "The title names the problem")
        XCTAssertTrue(alert.staticTexts[
            "No text could be read in this PDF. Choose a sharper copy, or paste your CV’s text."].exists)
        XCTAssertFalse(alert.buttons["Open Settings"].exists, "Only a camera not allowed offers Settings")
        alert.buttons["OK"].tap()

        XCTAssertTrue(alert.waitForNonExistence(timeout: 30))
        XCTAssertEqual(app.importBox.value as? String, "Leeds", "The text stays")
    }

    /// A PDF that opens only with a password says so in the alert's title, and in its message what to do instead.
    @MainActor
    func testPDFWithAPasswordSaysSoInTheTitle() throws {
        let app = openImport()
        try paste(pdf: try lockedPDF(), in: app)

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30))
        XCTAssertEqual(alert.label, "Password-Protected PDF")
        XCTAssertTrue(alert.staticTexts[
            "This PDF is protected by a password. Save it again without a password and choose it here."].exists)
        XCTAssertFalse(alert.buttons["Open Settings"].exists, "Only a camera not allowed offers Settings")
        alert.buttons["OK"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 30))
    }

    /// A PDF pasted while the box holds text is read in its place, and the text stays: Cancel leaves the box as it was.
    @MainActor
    func testPastedPDFKeepsTheTypedText() throws {
        let app = openImport(holdingTheRead: true, copying: "Leeds")
        app.pasteInImport("Leeds")
        try pastePDF("en-emily/linkedin", in: app)

        let cancel = app.buttons["import.cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 30), "The PDF is read at once, with Cancel")
        cancel.tap()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 30))
        XCTAssertEqual(app.importBox.value as? String, "Leeds", "The text stays")
        XCTAssertFalse(app.alerts.firstMatch.exists, "A cancelled read is no problem")
    }

    // MARK: Choosing a PDF

    /// "Choose a PDF" opens the system's picker of files, and its Cancel leads back to the screen as it was: the same
    /// text, no read and no alert.
    @MainActor
    func testChoosePDFOpensTheFilesPicker() throws {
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
    }

    // MARK: Reach and VoiceOver

    /// At the largest text size, upright and on its side, "Choose a PDF" can be reached and is at least as tall as the
    /// smallest tap target.
    @MainActor
    func testPDFButtonIsReachableAtTheLargestTextSize() throws {
        let app = openImport(largestText: true)
        checkReach(in: app, "upright")
        guard try app.turnsToLandscape() else { return XCTFail("The import turns with the device") }
        checkReach(in: app, "on its side")
    }

    @MainActor
    private func checkReach(in app: XCUIApplication, _ way: String) {
        let choose = app.importPDFButton
        app.scrollImport(until: choose, named: "Choose a PDF, \(way)")
        XCTAssertGreaterThan(choose.frame.height, 43.99, "Choose a PDF, \(way)")
    }

    /// The PDF has its row, then a note on the files that can be read (a PDF, or LinkedIn's archive) and the note on
    /// privacy, read in that order after the paste button.
    @MainActor
    func testPDFSectionLabelsForVoiceOver() throws {
        let app = openImport(copying: "Leeds")

        XCTAssertEqual(app.importPDFButton.label, "Choose a PDF")
        XCTAssertEqual(app.staticTexts["import.pdf.footer"].label,
                       "A PDF of your CV, with text or scanned, or LinkedIn’s data archive.")
        XCTAssertEqual(app.staticTexts["import.privacy"].label,
                       "Your CV is read on this device. It is not sent anywhere.")
        XCTAssertTrue(app.importPaste.waitForExistence(timeout: 30), "A text on the clipboard offers Paste")
        let identifiers = ["import.paste", "import.pdf.button", "import.pdf.footer", "import.privacy"]
        let read = app.descendants(matching: .any).matching(NSPredicate(format: "identifier IN %@", identifiers))
            .allElementsBoundByIndex.map(\.identifier)
        let order = read.reduce(into: [String]()) { order, id in if !order.contains(id) { order.append(id) } }
        XCTAssertEqual(order, identifiers)
    }

    // MARK: Helpers

    /// Launches on an empty store and opens the import from the first run; with a text, the app copies it at launch.
    @MainActor
    private func openImport(holdingTheRead: Bool = false, largestText: Bool = false,
                            copying text: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
        ]
        if let text {
            app.copiesAtLaunch(text)
        }
        if holdingTheRead {
            app.launchArguments += ["-PrestoCVNextHoldImport"]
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

    /// Puts a PDF of the corpus on the system's pasteboard, as Files copies one, and pastes it with the paste button.
    @MainActor
    private func pastePDF(_ name: String, in app: XCUIApplication) throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: (name as NSString).lastPathComponent,
                                                           withExtension: "pdf"), "\(name).pdf is in the test bundle")
        try paste(pdf: try Data(contentsOf: url), in: app)
    }

    /// The words of the notice of a scan's review, in English: every field to check, since the CV was read from a scan.
    private func scanNotice(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "import.review.notice").staticTexts
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Check every field before you send your CV. It was "
                                  + "imported from a scan, so some words may be misread or missing.")).firstMatch
    }

    /// Puts the PDF on the system's pasteboard, as Files copies one, comes back to the import as from Files, and pastes
    /// it with the paste button.
    @MainActor
    private func paste(pdf: Data, in app: XCUIApplication) throws {
        UIPasteboard.general.setData(pdf, forPasteboardType: "com.adobe.pdf")
        app.comeBackToImport()
        let paste = app.importPaste
        app.scrollImport(until: paste, named: "Paste")
        paste.tap()
    }

    /// A one-page PDF that opens only with a password.
    private func lockedPDF() throws -> Data {
        let data = NSMutableData()
        let consumer = try XCTUnwrap(CGDataConsumer(data: data as CFMutableData))
        var page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let passwords = [kCGPDFContextUserPassword as String: "secret", kCGPDFContextOwnerPassword as String: "owner"]
        let context = try XCTUnwrap(CGContext(consumer: consumer, mediaBox: &page, passwords as CFDictionary))
        context.beginPDFPage(nil)
        context.fill(CGRect(x: 72, y: 720, width: 200, height: 20))
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }
}

private extension XCUIApplication {
    /// The button that opens the system's picker of files for a PDF.
    var importPDFButton: XCUIElement {
        buttons["import.pdf.button"]
    }
}
