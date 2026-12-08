import UIKit
import XCTest

/// Contact support (#621) opens from Settings: it says what the support file holds, offers to write without it, shows the
/// file as it would be sent and empties the record. After a failed import the file holds the device's facts and the
/// error's code, and nothing of the text the person pasted.
final class SupportUITests: RuntimeIssueFailingTestCase {
    private let identity = "5B1C9E44-7A2D-4F60-8E13-2D9A6C0B7F35"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Launching

    /// The app over one stored CV, so that the list and its bar show, in English, at the largest text size when asked, with a
    /// text on the clipboard for the import's Paste when given.
    @MainActor
    private func launch(copying text: String? = nil, largestText: Bool = false) throws -> XCUIApplication {
        let cv = """
        {"schemaVersion":1,"id":"\(identity)","revision":1,
         "createdAt":"2026-01-01T00:00:00Z","updatedAt":"2026-01-02T00:00:00Z","title":"Site Electrician",
         "personal":{"fullName":"Tomas Verlaine","professionalTitle":"","location":"","summary":""},
         "experiences":[],"education":[],"skills":[],"languages":[],"certifications":[],"profiles":[],"interests":[]}
        """
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
            "-PrestoCVNextSeed", try JSONEncoder().encode(["\(identity).cv.json": cv]).base64EncodedString(),
        ]
        if largestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        if let text { app.copiesAtLaunch(text) }
        app.launch()
        return app
    }

    /// Imports a text far longer than a CV, which fails, and closes the message: the import logs the failure.
    @MainActor
    private func failAnImport(of text: String, in app: XCUIApplication) {
        let add = app.buttons["shell.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        add.tap()
        let start = app.buttons["start.import"]
        XCTAssertTrue(start.waitForExistence(timeout: 30))
        start.tap()
        XCTAssertTrue(app.importBox.waitForExistence(timeout: 30), "The import opens")
        app.pasteInImport(text)
        app.importButton.tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30), "The import fails")
        alert.buttons.firstMatch.tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 30))
        if app.isCompactWidth { app.backButton.tap() }
    }

    /// Settings, then Contact support, once its file is read.
    @MainActor
    private func openSupport(in app: XCUIApplication) {
        let gear = app.buttons["settings.open"]
        XCTAssertTrue(gear.waitForExistence(timeout: 30))
        gear.tap()
        let contact = app.buttons["settings.contactSupport"]
        XCTAssertTrue(contact.waitForExistence(timeout: 30))
        contact.tap()
        XCTAssertTrue(element("support.explain", in: app).waitForExistence(timeout: 30), "Contact support opens")
    }

    /// Opens the file under its row, and gives its text.
    @MainActor
    private func openFile(in app: XCUIApplication) -> XCUIElement {
        let preview = reveal(element("support.preview", in: app), in: app)
        XCTAssertTrue(preview.isHittable, "See what the file holds shows")
        preview.tap()
        let file = reveal(app.staticTexts["support.file"], in: app)
        XCTAssertTrue(file.waitForExistence(timeout: 30), "The file shows")
        return file
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// The element, after swiping up until it shows: an iPad's form sheet, or the largest text, may put it below the end.
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) -> XCUIElement {
        for _ in 0..<6 where !(element.exists && element.isHittable) {
            app.swipeUp()
        }
        return element
    }

    // MARK: The file

    /// After a failed import the file names the app, the system and the device, then the failure by its event and its
    /// code; the words of the pasted text are in no line. Clear empties it, and says the record is empty.
    @MainActor
    func testAfterAFailedImportTheFileHoldsTheCodeAndNoTextAndClearEmptiesIt() throws {
        // 3,000 lines of 45 characters, 135,000: past the 100,000 an import reads (ImportLimits), so it fails as too large
        let text = String(repeating: "Zwetschgenkuchen, analyst at Example Engines\n", count: 3_000)
        let app = try launch(copying: text)
        failAnImport(of: text, in: app)
        openSupport(in: app)

        let file = openFile(in: app).label
        XCTAssertTrue(file.hasPrefix("App: "), file)
        XCTAssertTrue(file.contains("\nSystem: iOS ") || file.contains("\nSystem: iPadOS "), file)
        XCTAssertTrue(file.contains("\nDevice: iPhone\n") || file.contains("\nDevice: iPad\n"), file)
        XCTAssertTrue(file.contains(" error import.failed kind=text error=ImportError.tooLarge limit=characters"), file)
        for written in ["Zwetschgenkuchen", "Example Engines", "analyst"] {
            XCTAssertFalse(file.contains(written), "\(written) is in the file: \(file)")
        }

        let clear = reveal(app.buttons["support.clear"], in: app)
        XCTAssertTrue(clear.isHittable, "Clear the record shows")
        clear.tap()

        XCTAssertTrue(element("support.empty", in: app).waitForExistence(timeout: 30), "The record is empty")
        XCTAssertFalse(app.buttons["support.clear"].exists)
        let emptied = app.staticTexts["support.file"].label
        XCTAssertTrue(emptied.contains("\nEvents: none"), emptied)
    }

    /// Once the record is emptied there is nothing to clear, and writing without the file stays offered. A launch may
    /// record a notice of its own (the AI draft unavailable on this device), so the test empties the record first.
    @MainActor
    func testAnEmptiedRecordOffersNoClearAndWritingStaysOffered() throws {
        let app = try launch()
        openSupport(in: app)
        let clear = app.buttons["support.clear"]
        if clear.exists {
            reveal(clear, in: app).tap()
            XCTAssertTrue(clear.waitForNonExistence(timeout: 30), "Clear empties the record")
        }

        XCTAssertTrue(element("support.empty", in: app).exists, "The record is empty")
        XCTAssertTrue(reveal(app.links["support.without"], in: app).isHittable, "Write without the file shows")
        XCTAssertTrue(openFile(in: app).label.contains("\nEvents: none"))
    }

    /// At the largest text the explanation is whole, and each row is at least 44 points high and can be reached.
    @MainActor
    func testAtTheLargestTextTheRowsAreWholeAndInReach() throws {
        let app = try launch(largestText: true)
        openSupport(in: app)

        for name in ["support.without", "support.preview"] {
            let row = reveal(element(name, in: app), in: app)
            XCTAssertTrue(row.isHittable, "\(name) shows")
            XCTAssertGreaterThanOrEqual(row.frame.height, 44, "\(name) is \(row.frame.height) high")
        }
        let file = openFile(in: app)
        XCTAssertTrue(file.label.hasPrefix("App: "))
        let record = app.buttons["support.clear"].exists ? app.buttons["support.clear"] : element("support.empty", in: app)
        XCTAssertTrue(reveal(record, in: app).isHittable, "Clear, or that the record is empty, shows")
    }
}
