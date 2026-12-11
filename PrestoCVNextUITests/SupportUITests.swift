import UIKit
import XCTest

/// Contact support (#621) opens from Settings: it says what the support file holds, offers to write with it attached or
/// without it, or with no account in Mail the address to copy and the file to share, shows the file as it would be sent
/// and empties the record. After a failed import the file holds the device's facts and the error's code, and nothing of
/// the text the person pasted. No test can drive the system's composer, which runs in another process: the device's
/// answer about Mail is given (`-PrestoCVNextMail`), and the composer and the share sheet are stand-ins.
final class SupportUITests: RuntimeIssueFailingTestCase {
    private let identity = "5B1C9E44-7A2D-4F60-8E13-2D9A6C0B7F35"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Launching

    /// The app over one stored CV, so that the list and its bar show, in English, at the largest text size when asked, with a
    /// text on the clipboard for the import's Paste when given, and with the device's answer about Mail when given
    /// (`standIn`: the composer's stand-in; `none`: no account), with the share sheet's stand-in.
    @MainActor
    private func launch(
        copying text: String? = nil, largestText: Bool = false, mail: String? = nil, keeping storage: String? = nil
    ) throws -> XCUIApplication {
        let cv = """
        {"schemaVersion":1,"id":"\(identity)","revision":1,
         "createdAt":"2026-01-01T00:00:00Z","updatedAt":"2026-01-02T00:00:00Z","title":"Site Electrician",
         "personal":{"fullName":"Tomas Verlaine","professionalTitle":"","location":"","summary":""},
         "experiences":[],"education":[],"skills":[],"languages":[],"certifications":[],"profiles":[],"interests":[]}
        """
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextReadyDesigns",
            storage.map { _ in "-PrestoCVNextStorage" } ?? "-PrestoCVNextEmptyStorage",
        ]
        if let storage { app.launchArguments += [storage] }
        app.launchArguments += [
            "-PrestoCVNextSeed", try JSONEncoder().encode(["\(identity).cv.json": cv]).base64EncodedString(),
        ]
        if largestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        if let mail {
            app.launchArguments += ["-PrestoCVNextMail", mail, "-PrestoCVNextShareStandIn"]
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

        // The emptied file is shorter, so the form may scroll back up and leave the line that says so below the end
        let emptied = app.staticTexts["support.file"]
        let none = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "\nEvents: none"), object: emptied)
        XCTAssertEqual(XCTWaiter().wait(for: [none], timeout: 30), .completed, "The file holds no events: \(emptied.label)")
        XCTAssertTrue(reveal(element("support.empty", in: app), in: app).exists, "The record is empty")
        XCTAssertFalse(app.buttons["support.clear"].exists)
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

        XCTAssertTrue(reveal(element("support.empty", in: app), in: app).exists, "The record is empty")
        XCTAssertTrue(reveal(app.links["support.without"], in: app).isHittable, "Write without the file shows")
        XCTAssertTrue(openFile(in: app).label.contains("\nEvents: none"))
    }

    // MARK: The last run's end

    private let unexpectedEnd = " notice launch.previousEnded phase=foreground"

    /// The app killed while it was open and active tells the next launch's file that the last run ended unexpectedly while in
    /// use, and the line holds the phase word only (#674).
    @MainActor
    func testAnAppKilledWhileInUseTellsTheNextFile() throws {
        let storage = "support-" + UUID().uuidString
        let first = try launch(keeping: storage)
        XCTAssertTrue(first.buttons["shell.add"].waitForExistence(timeout: 30), "The app is open and in use")
        first.terminate()

        let second = try launch(keeping: storage)
        openSupport(in: second)
        let file = openFile(in: second).label
        XCTAssertTrue(file.contains(unexpectedEnd), file)
        XCTAssertFalse(file.contains("Tomas") || file.contains("Electrician"), file)
    }

    /// An app the person left, which the system or the person then closed in the background, tells nothing alarming.
    @MainActor
    func testAnAppClosedInTheBackgroundTellsNothingAlarming() throws {
        let storage = "support-" + UUID().uuidString
        let first = try launch(keeping: storage)
        XCTAssertTrue(first.buttons["shell.add"].waitForExistence(timeout: 30), "The app is open and in use")
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(first.wait(for: .runningBackground, timeout: 30), "The app moves to the background")
        first.terminate()

        let second = try launch(keeping: storage)
        openSupport(in: second)
        let file = openFile(in: second).label
        XCTAssertFalse(file.contains("launch.previousEnded"), file)
    }

    // MARK: Writing

    /// With an account in Mail, the composer opens to support with the subject and the file attached, the file as the
    /// screen shows it; once it sends, the screen says the mail is in the outbox. The address and the share are not offered.
    @MainActor
    func testWithMailTheComposerGetsTheFileShownAndTheOutboxIsTold() throws {
        let app = try launch(mail: "standIn")
        openSupport(in: app)
        XCTAssertFalse(element("support.noMail", in: app).exists, "No account is said missing")
        XCTAssertFalse(app.buttons["support.share"].exists)

        let with = reveal(app.buttons["support.with"], in: app)
        XCTAssertTrue(with.isHittable, "Write with the file attached shows")
        with.tap()

        let recipient = app.staticTexts["mail.standIn.recipient"]
        XCTAssertTrue(recipient.waitForExistence(timeout: 30), "The composer opens")
        XCTAssertEqual(recipient.label, "support@prestocv.app")
        let subject = app.staticTexts["mail.standIn.subject"].label
        XCTAssertTrue(subject.hasPrefix("PrestoCV support (") && subject.hasSuffix(")"), subject)
        XCTAssertEqual(app.staticTexts["mail.standIn.fileName"].label, "PrestoCV-support.txt")
        let attached = app.staticTexts["mail.standIn.attachment"].label
        XCTAssertTrue(attached.hasPrefix("App: "), attached)
        app.buttons["mail.standIn.send"].tap()

        XCTAssertTrue(recipient.waitForNonExistence(timeout: 30), "The composer closes")
        XCTAssertTrue(app.staticTexts["Your email is in the Mail outbox."].waitForExistence(timeout: 30), "The outbox is told")
        XCTAssertEqual(openFile(in: app).label, attached, "The file attached is the file the screen shows")
    }

    /// A composer that fails says the email could not be prepared, and the way to write stays there.
    @MainActor
    func testAComposerThatFailsSaysSo() throws {
        let app = try launch(mail: "standIn")
        openSupport(in: app)

        reveal(app.buttons["support.with"], in: app).tap()
        let fail = app.buttons["mail.standIn.fail"]
        XCTAssertTrue(fail.waitForExistence(timeout: 30), "The composer opens")
        fail.tap()

        XCTAssertTrue(app.staticTexts["The email could not be prepared."].waitForExistence(timeout: 30), "The failure is told")
        XCTAssertTrue(app.buttons["support.with"].exists, "Writing with the file stays offered")
    }

    /// With no account in Mail, the screen says so and offers the address to copy and the file to share; the share sheet
    /// gets the file by its name.
    @MainActor
    func testWithoutMailTheAddressAndTheFileAreOffered() throws {
        let app = try launch(mail: "none")
        openSupport(in: app)
        XCTAssertTrue(element("support.noMail", in: app).exists, "No account in Mail is said")
        XCTAssertFalse(app.buttons["support.with"].exists, "No mail with the file is offered")

        let copy = reveal(app.buttons["support.copyAddress"], in: app)
        XCTAssertTrue(copy.isHittable, "Copy address shows")
        copy.tap()
        XCTAssertTrue(app.buttons["support.copyAddress"].label.contains("Address copied"), "The button says the address was copied")

        let share = reveal(app.buttons["support.share"], in: app)
        XCTAssertTrue(share.isHittable, "Share the file shows")
        share.tap()
        let fileName = app.staticTexts["share.standIn.fileName"]
        XCTAssertTrue(fileName.waitForExistence(timeout: 30), "The share sheet opens")
        XCTAssertEqual(fileName.label, "PrestoCV-support.txt")
        app.buttons["share.standIn.cancel"].tap()
        XCTAssertTrue(fileName.waitForNonExistence(timeout: 30), "The share sheet closes")
        XCTAssertTrue(reveal(app.links["support.without"], in: app).isHittable, "Write without the file stays offered")
    }

    /// At the largest text the ways to write are at least 44 points high and can be reached, with an account in Mail and
    /// without one.
    @MainActor
    func testAtTheLargestTextTheWaysToWriteAreInReach() throws {
        for (mail, rows) in [("standIn", ["support.with"]), ("none", ["support.noMail", "support.copyAddress", "support.share"])] {
            let app = try launch(largestText: true, mail: mail)
            openSupport(in: app)
            for name in rows + ["support.without"] {
                let row = reveal(element(name, in: app), in: app)
                XCTAssertTrue(row.isHittable, "\(name) shows with mail \(mail)")
                XCTAssertGreaterThanOrEqual(row.frame.height, 44, "\(name) is \(row.frame.height) high with mail \(mail)")
            }
            app.terminate()
        }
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
