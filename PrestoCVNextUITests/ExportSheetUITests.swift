import XCTest

/// Export opens a sheet over the open CV with its PDF, as the person will send it, and the number of its pages. A CV
/// without a name makes no PDF, and the sheet says why; a CV without an email or a phone makes its PDF, and the sheet
/// says what a recruiter will miss. A card names the language of the PDF's headings, and its menu picks another one,
/// which the CV keeps (#407, #699). Close takes the person back to the form. The sheet's pages are for the eye only, so
/// XCUITest sees nothing of them: the page count says a PDF was made, PDFPagesTests checks the pages show it, and the
/// screenshots keep how it looks.
final class ExportSheetUITests: RuntimeIssueFailingTestCase {

    /// A CV the launch fixture stores before the app starts, in English.
    private struct StoredCV {
        let identity: String
        let title: String
        let person: String
        /// The contact details, nil for a field the CV leaves empty.
        let email: String?
        let phone: String?
    }

    private let complete = StoredCV(
        identity: "6B1F6C1E-1B8C-4C1B-9D55-1F3B2C8B7A01", title: "Backend Engineer", person: "Mara Ellison",
        email: "mara.ellison@example.com", phone: "+49 30 1234567")
    private let withoutName = StoredCV(
        identity: "7C2A7D2F-2C9D-4D2C-8E66-2A4C3D9C8B02", title: "Data Analyst", person: "",
        email: "orla.penhaligon@example.com", phone: "+49 30 7654321")
    private let withoutEmail = StoredCV(
        identity: "8D3B8E30-3DAE-4E3D-9F77-3B5D4EAD9C03", title: "Site Manager", person: "Tobias Renn",
        email: nil, phone: "+49 30 2345678")

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Tests

    @MainActor
    func testSheetShowsThePDFOfTheCV() throws {
        let app = try launch(complete, largestText: false)
        open(complete, in: app)
        app.buttons["editor.export"].tap()

        let pages = app.staticTexts["export.pages"]
        XCTAssertTrue(pages.waitForExistence(timeout: 60), "The sheet counts the pages of the PDF")
        XCTAssertEqual(pages.label, "1 page")
        XCTAssertFalse(element("export.missing.warning.email", in: app).exists, "The CV holds an email")
        XCTAssertFalse(element("export.missing.warning.phone", in: app).exists, "The CV holds a phone")
        keepScreenshot("The PDF of a complete CV", of: app)

        let close = app.buttons["export.close"]
        close.tap()
        XCTAssertTrue(waitUntilGone(close), "Close takes the sheet away")
        XCTAssertTrue(app.textFields["editor.field.title"].exists, "The form of the CV shows again")
    }

    @MainActor
    func testNoNameShowsWhyAndMakesNoPDF() throws {
        let app = try launch(withoutName, largestText: false)
        open(withoutName, in: app)
        app.buttons["editor.export"].tap()

        XCTAssertTrue(
            element("export.missing.blocker.name", in: app).waitForExistence(timeout: 60), "The sheet asks for the name")
        XCTAssertFalse(app.staticTexts["export.pages"].exists, "No pages are counted without a PDF")
        keepScreenshot("A CV without a name", of: app)
    }

    @MainActor
    func testMissingEmailOnlyWarns() throws {
        let app = try launch(withoutEmail, largestText: false)
        open(withoutEmail, in: app)
        app.buttons["editor.export"].tap()

        XCTAssertTrue(app.staticTexts["export.pages"].waitForExistence(timeout: 60), "The PDF is made without an email")
        XCTAssertTrue(element("export.missing.warning.email", in: app).exists, "The sheet says the email is missing")
        XCTAssertFalse(element("export.missing.blocker.email", in: app).exists, "A missing email does not stop the PDF")
        keepScreenshot("A CV without an email", of: app)
    }

    @MainActor
    func testHeadingsLanguageIsChangedAndKeptInTheCV() throws {
        let app = try launch(complete, largestText: false)
        open(complete, in: app)
        app.buttons["editor.export"].tap()

        XCTAssertTrue(app.staticTexts["export.pages"].waitForExistence(timeout: 60), "The sheet counts the pages")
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

        let close = app.buttons["export.close"]
        close.tap()
        XCTAssertTrue(waitUntilGone(close), "Close takes the sheet away")
        app.buttons["editor.export"].tap()
        XCTAssertTrue(app.staticTexts["export.pages"].waitForExistence(timeout: 60), "The sheet counts the pages again")
        let kept = wait(for: app.buttons["export.headings.change"], toShow: "Italian")
        XCTAssertTrue(kept, "The CV keeps the language chosen")
    }

    @MainActor
    func testSheetAtTheLargestTextSize() throws {
        let app = try launch(withoutEmail, largestText: true)
        open(withoutEmail, in: app)
        app.buttons["editor.export"].tap()

        XCTAssertTrue(app.staticTexts["export.pages"].waitForExistence(timeout: 60), "The sheet counts the pages")
        XCTAssertTrue(app.buttons["export.close"].isHittable, "Close can be tapped at the largest text size")
        // The pages fill the screen at this size: the lines under them are reached by scrolling, in the column that
        // holds the headings' card. The look's picker lies above the headings, its items in rows, so it takes more than one
        // swipe; slow ones, so that none passes over the line.
        let change = app.buttons["export.headings.change"]
        let lines = app.scrollViews.containing(.staticText, identifier: "export.headings").firstMatch
        for _ in 0..<8 where !(change.exists && change.isHittable) {
            lines.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(change.exists && change.isHittable, "Change can be tapped at the largest text size")
        keepScreenshot("The sheet at the largest text size", of: app)
    }

    /// The sheet is the only place the document language is chosen (#407): the editor has no such row. The line names
    /// the language once, and Change is the one control that opens the choice.
    @MainActor
    func testTheSheetNamesTheDocumentLanguageOnceOnTheControl() throws {
        let app = try launch(complete, largestText: false)
        open(complete, in: app)
        app.buttons["editor.export"].tap()
        XCTAssertTrue(app.staticTexts["export.pages"].waitForExistence(timeout: 60), "The sheet counts the pages")
        assertTheDocumentLanguageIsOneControlThatOpensTheChoice(in: app)
    }

    /// At the accessibility sizes the menu goes under the name of the card.
    @MainActor
    func testTheDocumentLanguageOpensTheChoiceAtTheLargestTextSize() throws {
        let app = try launch(complete, largestText: true)
        open(complete, in: app)
        app.buttons["editor.export"].tap()
        XCTAssertTrue(app.staticTexts["export.pages"].waitForExistence(timeout: 60), "The sheet counts the pages")
        let change = app.buttons["export.headings.change"]
        let lines = app.scrollViews.containing(.staticText, identifier: "export.headings").firstMatch
        for _ in 0..<8 where !(change.exists && change.isHittable) {
            lines.swipeUp(velocity: .slow)
        }
        assertTheDocumentLanguageIsOneControlThatOpensTheChoice(in: app)
    }

    /// The phone speaks Italian and the CV is in English: the sheet says so in Italian and the PDF is made in English.
    @MainActor
    func testAnEnglishCVOnAnItalianPhoneIsExportedInEnglish() throws {
        let app = try launch(complete, largestText: false, italian: true)
        open(complete, in: app)
        app.buttons["editor.export"].tap()

        XCTAssertTrue(
            wait(for: app.buttons["export.headings.change"], toShow: "Inglese"),
            "The sheet says in Italian that the headings are in English")
        XCTAssertEqual(app.staticTexts["export.headings"].label, "Lingua dei titoli", "The card speaks the phone's")
        let send = app.buttons["export.share"]
        XCTAssertTrue(send.waitForExistence(timeout: 30), "The sheet has a button for the PDF")
        XCTAssertEqual(send.label, "Invia o salva il PDF", "The button is labelled in the phone's language")
        XCTAssertTrue(app.staticTexts["export.pages"].waitForExistence(timeout: 60), "The PDF is made")
        XCTAssertTrue(send.isEnabled, "The button is ready once the PDF is made")
    }

    // MARK: Launching

    /// A store folder of its own with the CV, in English.
    @MainActor
    private func launch(_ cv: StoredCV, largestText: Bool, italian: Bool = false) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", italian ? "(it)" : "(en)", "-AppleLocale", italian ? "it_IT" : "en_US",
            "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
            "-PrestoCVNextSeed", try seed(cv),
        ]
        if largestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        return app
    }

    private func seed(_ cv: StoredCV) throws -> String {
        let email = cv.email.map { "\"\($0)\"" } ?? "null"
        let phone = cv.phone.map { "\"\($0)\"" } ?? "null"
        // The store reads a CV from the file named by its identity; the language is the PDF's
        let file = """
        {"schemaVersion":1,"id":"\(cv.identity)","revision":1,
         "createdAt":"2026-01-01T00:00:00Z","updatedAt":"2026-01-02T00:00:00Z","title":"\(cv.title)",
         "personal":{"fullName":"\(cv.person)","professionalTitle":"","email":\(email),"phone":\(phone),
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

    @MainActor
    private func assertTheDocumentLanguageIsOneControlThatOpensTheChoice(in app: XCUIApplication) {
        let named = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Change headings language"))
        XCTAssertTrue(named.firstMatch.waitForExistence(timeout: 10), "The sheet offers to change the headings language")
        XCTAssertEqual(named.count, 1, "VoiceOver reads the control once, not as a text and then a button")
        let change = named.firstMatch
        XCTAssertEqual(change.elementType, .button, "The control is the one that opens the choice")
        XCTAssertEqual(
            change.label, "Change headings language, English", "The control says which language the CV is in")
        change.tap()
        XCTAssertTrue(app.buttons["German"].waitForExistence(timeout: 10), "The control opens the choice of the languages")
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
