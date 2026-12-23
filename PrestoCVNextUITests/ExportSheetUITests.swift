import XCTest

/// Export opens a sheet over the open CV with its PDF, as the person will send it, and the number of its pages. The
/// PDF opens on the whole screen, a menu gives its headings another language, which the CV keeps (#407, #699), and Share
/// opens the system's share sheet with it. That sheet runs in another process, which XCUITest cannot read, so the test launches
/// with the stand-in a Debug build shows in its place: the PDF's file name and the ways a share sheet ends. The sheet's
/// pages are for the eye only, so XCUITest sees nothing of them: the page count says a PDF was made, PDFPagesTests
/// checks the pages show it, and the screenshots keep how it looks. What the sheet says of a CV that lacks a name, an
/// email or a phone, of a share that fails or sends, in other languages, and how its look and its language stay in
/// reach at the largest text size, `ExportSheetViewTests` reads in process.
final class ExportSheetUITests: RuntimeIssueFailingTestCase {

    /// A CV the launch fixture stores before the app starts, in English.
    private struct StoredCV {
        let identity: String
        let title: String
        let person: String
        let email: String
        let phone: String
    }

    private let complete = StoredCV(
        identity: "6B1F6C1E-1B8C-4C1B-9D55-1F3B2C8B7A01", title: "Backend Engineer", person: "Mara Ellison",
        email: "mara.ellison@example.com", phone: "+49 30 1234567")

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Tests

    /// One export from the form and back, twice: the PDF is made, read on the whole screen from its corner button and
    /// from a tap on its pages, shared once in vain, made again with its headings in Italian, and saved. Done then
    /// takes the person back to the form, and the sheet opens again with the language the CV kept.
    @MainActor
    func testThePDFIsReadThenItsHeadingsChangedThenSavedAndTheCVKeepsTheLanguage() throws {
        let app = try launch(complete)
        open(complete, in: app)
        app.buttons["editor.export"].tap()

        let pages = app.staticTexts["export.pages"]
        XCTAssertTrue(pages.waitForExistence(timeout: 60), "The sheet counts the pages of the PDF")
        XCTAssertEqual(pages.label, "1 page")
        XCTAssertFalse(element("export.missing.warning.email", in: app).exists, "The CV holds an email")
        XCTAssertFalse(element("export.missing.warning.phone", in: app).exists, "The CV holds a phone")
        keepScreenshot("The PDF of a complete CV", of: app)

        readOnTheWholeScreen(in: app)
        shareInVain(in: app)
        changeTheHeadingsToItalian(in: app)

        share(answering: "share.standIn.save", in: app)
        let confirmation = element("export.confirmation", in: app)
        XCTAssertTrue(confirmation.waitForExistence(timeout: 30), "A line confirms the save")
        XCTAssertEqual(confirmation.label, "PDF saved", "The line says the PDF was saved")
        let close = app.buttons["export.close"]
        XCTAssertEqual(close.label, "Done", "After a save, the sheet closes with Done")
        keepScreenshot("A saved PDF", of: app)
        close.tap()
        XCTAssertTrue(waitUntilGone(pages), "Done closes the sheet")
        XCTAssertTrue(app.textFields["editor.field.title"].exists, "Done takes the person back to the form")

        app.buttons["editor.export"].tap()
        XCTAssertTrue(pages.waitForExistence(timeout: 60), "The sheet counts the pages again")
        let kept = wait(for: app.buttons["export.headings.change"], toShow: "Italian")
        XCTAssertTrue(kept, "The CV keeps the language chosen")
        close.tap()
        XCTAssertTrue(waitUntilGone(close), "Close takes the sheet away")
        XCTAssertTrue(app.textFields["editor.field.title"].exists, "The form of the CV shows again")
    }

    // MARK: Steps of the export

    /// The corner button, then a tap on the pages, shows the PDF on the whole screen, where its text is read; Done
    /// takes the person back to the sheet with its PDF.
    @MainActor
    private func readOnTheWholeScreen(in app: XCUIApplication) {
        let corner = app.buttons["Show the full PDF, 1 page"]
        XCTAssertTrue(corner.waitForExistence(timeout: 60), "The corner button shows once the PDF's pages are laid out")
        XCTAssertEqual(corner.identifier, "export.preview.open", "The corner button keeps its identifier")
        XCTAssertTrue(corner.isHittable, "The corner button can be tapped, and VoiceOver reads it with the page count")
        XCTAssertGreaterThan(corner.frame.width, 43.99, "The corner button is wide enough to tap")
        XCTAssertGreaterThan(corner.frame.height, 43.99, "The corner button is tall enough to tap")
        corner.tap()

        let done = app.buttons["export.full.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 30), "The PDF shows on the whole screen")
        XCTAssertTrue(app.staticTexts["Mara Ellison – CV.pdf"].exists, "The screen's title is the file's name")
        XCTAssertTrue(text(containing: "Mara Ellison", in: app).waitForExistence(timeout: 30), "The PDF holds the name")
        XCTAssertTrue(text(containing: "mara.ellison@example.com", in: app).exists, "The PDF holds the email")
        keepScreenshot("The PDF on the whole screen", of: app)
        done.tap()
        XCTAssertTrue(waitUntilGone(done), "Done takes the whole screen away")
        let pages = app.staticTexts["export.pages"]
        XCTAssertTrue(pages.exists, "The sheet shows again, with its PDF")

        // The pages are for the eye only, so XCUITest does not see them: tap where they are, above the page count and
        // away from the corner button in their lower trailing corner.
        let sheetTop = app.buttons["export.close"].frame.maxY
        let pagesTop = pages.frame.minY
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: app.frame.midX - 40, dy: sheetTop + (pagesTop - sheetTop) * 0.3))
            .tap()
        XCTAssertTrue(done.waitForExistence(timeout: 30), "A tap on the pages shows the PDF")
        done.tap()
        XCTAssertTrue(waitUntilGone(done), "Done takes the whole screen away again")
    }

    /// Share gives the share sheet the PDF under its file's name; closed without going through, it says nothing.
    @MainActor
    private func shareInVain(in app: XCUIApplication) {
        let share = app.buttons["export.share"]
        XCTAssertEqual(share.label, "Send or save PDF", "Share says what it does")
        XCTAssertTrue(share.isEnabled, "Share can be tapped once the PDF is made")
        XCTAssertEqual(app.buttons["export.close"].label, "Close", "Before a share, the sheet closes with Close")
        self.share(answering: "share.standIn.cancel", file: "Mara Ellison – CV.pdf", in: app)
        XCTAssertFalse(element("export.confirmation", in: app).exists, "A share closed without going through is silent")
        XCTAssertEqual(app.buttons["export.close"].label, "Close", "The sheet still closes with Close")
        XCTAssertTrue(share.isEnabled, "Share can be tapped again")
    }

    @MainActor
    private func changeTheHeadingsToItalian(in app: XCUIApplication) {
        XCTAssertEqual(app.staticTexts["export.headings"].label, "Headings language", "The card names what it picks")
        XCTAssertEqual(
            app.staticTexts["export.headings.notTranslated"].label, "Your text is not translated.",
            "The sheet says the person's own text stays as written")
        let change = app.buttons["export.headings.change"]
        // The system's menu gives its name and the value it shows in one label
        XCTAssertEqual(
            change.label, "Change headings language, English", "VoiceOver reads what the menu changes, then English")

        change.tap()
        let italian = app.buttons["Italian"]
        XCTAssertTrue(italian.waitForExistence(timeout: 10), "The menu lists the languages by their names")
        keepScreenshot("The languages of the headings", of: app)
        italian.tap()
        XCTAssertTrue(wait(for: change, toShow: "Italian"), "The menu shows the language chosen")
        XCTAssertTrue(app.staticTexts["export.pages"].waitForExistence(timeout: 60), "The PDF is made again")
        keepScreenshot("The headings in Italian", of: app)
    }

    /// Taps Share once it is ready, then the stand-in's button `answer`, and waits for the stand-in to close. `file` is
    /// the name the share sheet gets the PDF under, when the test reads it.
    @MainActor
    private func share(answering answer: String, file: String? = nil, in app: XCUIApplication) {
        let share = app.buttons["export.share"]
        let ready = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: share)
        XCTAssertEqual(XCTWaiter().wait(for: [ready], timeout: 60), .completed, "Share is ready once the PDF is made")
        share.tap()
        let button = app.buttons[answer]
        XCTAssertTrue(button.waitForExistence(timeout: 30), "Share opens the share sheet")
        let fileName = element("share.standIn.fileName", in: app)
        if let file { XCTAssertEqual(fileName.label, file, "The share sheet gets the PDF under its file's name") }
        button.tap()
        XCTAssertTrue(waitUntilGone(fileName), "The share sheet closes")
    }

    // MARK: Launching

    /// A store folder of its own with the CV, in English, sharing through the stand-in.
    @MainActor
    private func launch(_ cv: StoredCV) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
            "-PrestoCVNextSeed", try seed(cv), "-PrestoCVNextShareStandIn",
        ]
        app.launch()
        return app
    }

    private func seed(_ cv: StoredCV) throws -> String {
        // The store reads a CV from the file named by its identity; the language is the PDF's
        let file = """
        {"schemaVersion":1,"id":"\(cv.identity)","revision":1,
         "createdAt":"2026-01-01T00:00:00Z","updatedAt":"2026-01-02T00:00:00Z","title":"\(cv.title)",
         "personal":{"fullName":"\(cv.person)","professionalTitle":"","email":"\(cv.email)","phone":"\(cv.phone)",
                     "location":"","summary":""},
         "experiences":[],"education":[],"skills":[],"languages":[],"certifications":[],"profiles":[],"interests":[],
         "language":"en"}
        """
        // The fixture takes a JSON map from file name to content, in base 64
        return try JSONEncoder().encode(["\(cv.identity).cv.json": file]).base64EncodedString()
    }

    /// Opens the stored CV from its row and waits for its form.
    @MainActor
    private func open(_ cv: StoredCV, in app: XCUIApplication) {
        let row = app.descendants(matching: .any).matching(identifier: "shell.row")
            .matching(NSPredicate(format: "label BEGINSWITH %@", cv.title + ", ")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30), "The list shows \(cv.title)")
        row.tap()
        XCTAssertTrue(app.textFields["editor.field.title"].waitForExistence(timeout: 30), "The form of \(cv.title) opens")
    }

    // MARK: Elements and waiting

    /// The text view of the PDF that holds the text: PDFKit shows the whole document's text as the value of one text
    /// view.
    private func text(containing value: String, in app: XCUIApplication) -> XCUIElement {
        app.textViews.matching(NSPredicate(format: "value CONTAINS[c] %@", value)).firstMatch
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// Waits until the menu shows `value`, the language: the system's menu gives it after its name, in its label.
    @MainActor
    private func wait(for menu: XCUIElement, toShow value: String) -> Bool {
        let shows = expectation(for: NSPredicate(format: "label ENDSWITH %@", ", " + value), evaluatedWith: menu)
        return XCTWaiter().wait(for: [shows], timeout: 30) == .completed
    }

    @MainActor
    private func waitUntilGone(_ element: XCUIElement) -> Bool {
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        return XCTWaiter().wait(for: [gone], timeout: 30) == .completed
    }

    @MainActor
    private func keepScreenshot(_ name: String, of app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
