import UIKit
import XCTest

/// Contact Support from a failed import (#680): where the app may be at fault, the alert has Contact Support beside OK. It
/// opens a sheet with the line about the support file and, for a scan or a PDF, a switch that attaches the CV, off. Write
/// to Support opens the mail, whose stand-in lists each attachment: the support file, and with the switch on, `cv.pdf`.
/// A camera that stopped has no CV to attach, and a scan of too many pages offers no Contact Support. The system's composer
/// runs in another process, so the device's answer about Mail is given (`-PrestoCVNextMail`) and the composer is a stand-in.
final class ImportSupportUITests: RuntimeIssueFailingTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// The tests that run next start upright, also after a test that turned the device stopped on a failure.
    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
        try await super.tearDown()
    }

    // MARK: The alert

    /// A PDF with no text: OK stays, and Contact Support is beside it.
    @MainActor
    func testAPDFWithNoTextOffersContactSupport() throws {
        let app = openImport(mail: "standIn")
        try pastePDF("scan/scan", in: app)

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30))
        XCTAssertTrue(alert.buttons["OK"].exists, "OK stays")
        XCTAssertTrue(alert.buttons["Contact Support"].exists, "Contact Support is beside it")
        keepScreenshot("alert-contact-support", of: app)
        alert.buttons["OK"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 30))
    }

    /// Too many pages and a camera not allowed say what to do: no Contact Support.
    @MainActor
    func testAProblemThatSaysWhatToDoOffersNone() {
        let app = openImport(scanning: "eleven", mail: "standIn")
        openCamera(in: app).buttons["scan.standIn.save"].tap()

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 60))
        XCTAssertFalse(alert.buttons["Contact Support"].exists)
        alert.buttons["OK"].tap()
    }

    // MARK: The sheet and the mail

    /// The sheet opens from the alert's button on this system, the switch is off, and Write to Support gives the mail the
    /// support file only.
    @MainActor
    func testTheSheetOpensWithTheSwitchOffAndTheMailHasTheSupportFileOnly() throws {
        let app = openImport(mail: "standIn")
        try pastePDF("scan/scan", in: app)
        openSheet(in: app)

        let attach = app.switches["import.support.attach"]
        XCTAssertTrue(attach.exists, "A PDF can be attached")
        XCTAssertEqual(attach.value as? String, "0", "The switch is off")
        XCTAssertTrue(attach.label.contains("Also attach the PDF of the CV"), attach.label)
        keepScreenshot("support-sheet", of: app)

        app.buttons["import.support.write"].tap()
        let fileName = app.staticTexts["mail.standIn.fileName"]
        XCTAssertTrue(fileName.waitForExistence(timeout: 30), "The composer opens")
        XCTAssertEqual(fileName.label, "PrestoCV-support.txt")
        XCTAssertFalse(app.staticTexts["mail.standIn.fileName.2"].exists, "No CV is attached")
        app.buttons["mail.standIn.send"].tap()
        XCTAssertTrue(app.switches["import.support.attach"].waitForNonExistence(timeout: 30), "The sheet closes")
    }

    /// With the switch on, the mail also has cv.pdf.
    @MainActor
    func testWithTheSwitchOnTheMailAlsoHasTheCV() throws {
        let app = openImport(mail: "standIn")
        try pastePDF("scan/scan", in: app)
        openSheet(in: app)

        turnOn(app.switches["import.support.attach"])
        XCTAssertEqual(app.switches["import.support.attach"].value as? String, "1")
        app.buttons["import.support.write"].tap()

        XCTAssertTrue(app.staticTexts["mail.standIn.fileName"].waitForExistence(timeout: 30))
        XCTAssertEqual(app.staticTexts["mail.standIn.fileName.2"].label, "cv.pdf")
        XCTAssertEqual(app.staticTexts["mail.standIn.mimeType.2"].label, "application/pdf")
        app.buttons["mail.standIn.cancel"].tap()
    }

    /// A scan that read nothing: the switch speaks of the scanned CV.
    @MainActor
    func testAScanSpeaksOfTheScannedCV() {
        let app = openImport(scanning: "blank", mail: "standIn")
        openCamera(in: app).buttons["scan.standIn.save"].tap()
        openSheet(in: app)

        XCTAssertTrue(app.switches["import.support.attach"].label.contains("Also attach the scanned CV"))
        app.buttons["import.support.cancel"].tap()
        XCTAssertTrue(app.buttons["import.support.write"].waitForNonExistence(timeout: 30), "Cancel closes the sheet")
    }

    /// A camera that stopped has no CV: the sheet has no switch.
    @MainActor
    func testACameraThatStoppedHasNoSwitch() {
        let app = openImport(scanning: "europass", mail: "standIn")
        openCamera(in: app).buttons["scan.standIn.fail"].tap()
        openSheet(in: app)

        XCTAssertFalse(app.switches["import.support.attach"].exists)
        XCTAssertTrue(app.buttons["import.support.write"].exists)
        app.buttons["import.support.cancel"].tap()
    }

    /// With no account in Mail, the sheet offers the address and the share, with the CV too when the switch is on.
    @MainActor
    func testWithoutMailTheSheetOffersTheAddressAndTheShare() throws {
        let app = openImport(mail: "none")
        try pastePDF("scan/scan", in: app)
        openSheet(in: app)

        XCTAssertFalse(app.buttons["import.support.write"].exists)
        let share = app.buttons["import.support.share"]
        XCTAssertTrue(share.waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["import.support.copyAddress"].exists)
        turnOn(app.switches["import.support.attach"])
        share.tap()
        XCTAssertTrue(app.staticTexts["share.standIn.fileName"].waitForExistence(timeout: 30))
        app.buttons["share.standIn.cancel"].tap()
    }

    /// After a mail that failed, the sheet stays with the switch as it was, and writing again attaches the CV.
    @MainActor
    func testARetryAfterAFailedMailStillAttachesTheCV() throws {
        let app = openImport(mail: "standIn")
        try pastePDF("scan/scan", in: app)
        openSheet(in: app)
        turnOn(app.switches["import.support.attach"])
        app.buttons["import.support.write"].tap()
        let fail = app.buttons["mail.standIn.fail"]
        XCTAssertTrue(fail.waitForExistence(timeout: 30))
        fail.tap()
        XCTAssertTrue(app.staticTexts["The email could not be prepared."].waitForExistence(timeout: 30))
        XCTAssertEqual(app.switches["import.support.attach"].value as? String, "1", "The switch stays as it was")

        app.buttons["import.support.write"].tap()

        XCTAssertTrue(app.staticTexts["mail.standIn.fileName"].waitForExistence(timeout: 30))
        XCTAssertEqual(app.staticTexts["mail.standIn.fileName.2"].label, "cv.pdf")
        app.buttons["mail.standIn.cancel"].tap()
    }

    /// At the largest text size the switch, its footnote, Cancel and Write to Support all exist and can be reached.
    @MainActor
    func testTheSheetIsReachableAtTheLargestTextSize() throws {
        let app = openImport(largestText: true, mail: "standIn")
        try pastePDF("scan/scan", in: app)
        openSheet(in: app)
        XCTAssertTrue(app.buttons["import.support.cancel"].exists, "Cancel is there")
        XCTAssertTrue(app.switches["import.support.attach"].exists, "The switch is there")
        keepScreenshot("support-sheet-largest-text", of: app)

        let footer = app.staticTexts["import.support.attach.footer"]
        let write = app.buttons["import.support.write"]
        var tries = 0
        while !(footer.exists && write.isHittable) && tries < 8 {
            app.swipeUp()
            tries += 1
        }
        XCTAssertTrue(footer.exists, "The footnote under the switch is there")
        XCTAssertTrue(write.isHittable, "Write to Support is in reach")
        keepScreenshot("support-sheet-largest-text-end", of: app)
    }

    // MARK: Helpers

    /// Taps the switch. The row's identifier names a switch that holds the real one: tapping the outer element, in its middle
    /// or on its words, changes nothing on iOS 26 and 27, iPhone and iPad; the inner switch toggles.
    @MainActor
    private func turnOn(_ toggle: XCUIElement) {
        XCTAssertTrue(toggle.waitForExistence(timeout: 30))
        toggle.switches.firstMatch.tap()
    }

    /// Contact Support in the alert, and the sheet that follows.
    @MainActor
    private func openSheet(in app: XCUIApplication) {
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 60), "The import failed")
        alert.buttons["Contact Support"].tap()
        XCTAssertTrue(app.buttons["import.support.cancel"].waitForExistence(timeout: 30), "The sheet opens")
    }

    @MainActor
    private func openImport(scanning pages: String? = nil, largestText: Bool = false, mail: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
            "-PrestoCVNextMail", mail, "-PrestoCVNextShareStandIn",
        ]
        if let pages {
            app.launchArguments += ["-PrestoCVNextScanPages", pages]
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
        let scan = app.buttons["import.scan.button"]
        app.scrollImport(until: scan, named: "Scan a CV")
        scan.tap()
        XCTAssertTrue(app.buttons["scan.standIn.save"].waitForExistence(timeout: 30), "The camera opens")
        return app
    }

    /// Puts a PDF of the corpus on the system's pasteboard, as Files copies one, and pastes it with the paste button.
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

    @MainActor
    private func keepScreenshot(_ name: String, of app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
