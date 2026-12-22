import XCTest

/// Export opens a sheet over the open CV with its PDF, as the person will send it, and the number of its pages. The
/// PDF opens on the whole screen, its headings take another language, which the CV keeps (#407), and Share opens the
/// system's share sheet with it. That sheet runs in another process, which XCUITest cannot read, so the test launches
/// with the stand-in a Debug build shows in its place: the PDF's file name and the ways a share sheet ends. The sheet's
/// pages are for the eye only, so XCUITest sees nothing of them: the page count says a PDF was made, PDFPagesTests
/// checks the pages show it, and the screenshots keep how it looks. What the sheet says of a CV that lacks a name, an
/// email or a phone, of a share that fails or sends, and in other languages, `ExportSheetViewTests` reads in process.
final class ExportSheetUITests: RuntimeIssueFailingTestCase {

    /// A CV the launch fixture stores before the app starts, in English.
    private struct StoredCV {
        let identity: String
        let title: String
        let person: String
        /// The contact details, nil for a field the CV leaves empty.
        let email: String?
        let phone: String?
        /// The look as the store's file writes it, nil for the look of a new CV.
        var design: String?
    }

    private let complete = StoredCV(
        identity: "6B1F6C1E-1B8C-4C1B-9D55-1F3B2C8B7A01", title: "Backend Engineer", person: "Mara Ellison",
        email: "mara.ellison@example.com", phone: "+49 30 1234567")
    private let withoutEmail = StoredCV(
        identity: "8D3B8E30-3DAE-4E3D-9F77-3B5D4EAD9C03", title: "Site Manager", person: "Tobias Renn",
        email: nil, phone: "+49 30 2345678", design: #"{"design":"modern","palette":"ocean","fonts":"serif"}"#)

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Tests

    /// One export from the form and back, twice: the PDF is made, read on the whole screen from its corner button and
    /// from a tap on its pages, shared once in vain, made again with its headings in Italian, and saved. Done then
    /// takes the person back to the form, and the sheet opens again with the language the CV kept.
    @MainActor
    func testThePDFIsReadThenItsHeadingsChangedThenSavedAndTheCVKeepsTheLanguage() throws {
        let app = try launch(complete, largestText: false)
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
        XCTAssertEqual(app.staticTexts["export.headings"].label, "Headings in Italian", "The CV keeps the language chosen")
        close.tap()
        XCTAssertTrue(waitUntilGone(close), "Close takes the sheet away")
        XCTAssertTrue(app.textFields["editor.field.title"].exists, "The form of the CV shows again")
    }

    /// At the largest text size everything stays in reach: Close and Share, the cards of the look, one under the other,
    /// and Change, which goes under its sentence, so that the middle of the row is the sentence.
    @MainActor
    func testTheSheetItsLookAndItsLanguageAreInReachAtTheLargestTextSize() throws {
        let app = try launch(withoutEmail, largestText: true)
        open(withoutEmail, in: app)
        app.buttons["editor.export"].tap()

        let pages = app.staticTexts["export.pages"]
        XCTAssertTrue(pages.waitForExistence(timeout: 60), "The sheet counts the pages")
        XCTAssertTrue(app.buttons["export.close"].isHittable, "Close can be tapped at the largest text size")

        let modern = reveal("look.design.modern", in: app)
        XCTAssertTrue(modern.isSelected, "The look shows the design in use at the largest text size")
        keepScreenshot("The look at the largest text size", of: app)
        let plum = reveal("look.palette.plum", in: app)
        plum.tap()
        XCTAssertTrue(waitUntilSelected(plum), "A card can be chosen at the largest text size")
        XCTAssertTrue(app.buttons["export.share"].isHittable, "The button at the bottom stays in reach")
        XCTAssertTrue(pages.waitForExistence(timeout: 60), "The PDF is made again")

        // The headings' language stands under the look: slow swipes, so that none passes over the line
        let change = app.buttons["export.headings.change"]
        let lines = app.scrollViews.containing(.staticText, identifier: "export.pages").firstMatch
        for _ in 0..<8 {
            if change.exists, change.isHittable { break }
            lines.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(change.exists && change.isHittable, "Change can be tapped at the largest text size")
        keepScreenshot("The sheet at the largest text size", of: app)
        assertTheDocumentLanguageIsOneControlThatOpensTheChoice(in: app)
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
        let headings = app.staticTexts["export.headings"]
        XCTAssertEqual(headings.label, "Headings in English", "The CV keeps English")
        XCTAssertEqual(
            app.staticTexts["export.headings.notTranslated"].label, "Your text is not translated.",
            "The sheet says the person's own text stays as written")
        let change = app.buttons["export.headings.change"]
        XCTAssertEqual(change.label, "Change headings language", "VoiceOver reads what Change changes")
        XCTAssertEqual(change.value as? String, "English", "VoiceOver reads the language in use")

        change.tap()
        let italian = app.buttons["Italian"]
        XCTAssertTrue(italian.waitForExistence(timeout: 10), "Change lists the languages by their names")
        keepScreenshot("The languages of the headings", of: app)
        italian.tap()
        XCTAssertTrue(wait(for: headings, toRead: "Headings in Italian"), "The sheet names the language chosen")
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
    private func launch(_ cv: StoredCV, largestText: Bool) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
            "-PrestoCVNextSeed", try seed(cv), "-PrestoCVNextShareStandIn",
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
        let design = cv.design.map { ",\"design\":\($0)" } ?? ""
        // The store reads a CV from the file named by its identity; the language is the PDF's
        let file = """
        {"schemaVersion":1,"id":"\(cv.identity)","revision":1,
         "createdAt":"2026-01-01T00:00:00Z","updatedAt":"2026-01-02T00:00:00Z","title":"\(cv.title)",
         "personal":{"fullName":"\(cv.person)","professionalTitle":"","email":\(email),"phone":\(phone),
                     "location":"","summary":""},
         "experiences":[],"education":[],"skills":[],"languages":[],"certifications":[],"profiles":[],"interests":[],
         "language":"en"\(design)}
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
        let named = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Change headings language"))
        XCTAssertTrue(named.firstMatch.waitForExistence(timeout: 10), "The sheet offers to change the headings language")
        XCTAssertEqual(named.count, 1, "VoiceOver reads the control once, not as a text and then a button")
        let change = named.firstMatch
        XCTAssertEqual(change.elementType, .button, "The control is the one that opens the choice")
        XCTAssertEqual(change.value as? String, "English", "The control says which language the CV is in")
        change.tap()
        XCTAssertTrue(app.buttons["German"].waitForExistence(timeout: 10), "The control opens the choice of the languages")
    }

    /// Scrolls the sheet until the card of the look stands above the button at the bottom, and gives it back. At the
    /// largest text sizes the cards stand one under the other, so the sheet alone scrolls.
    @MainActor
    private func reveal(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        let item = app.buttons[identifier]
        let sheet = app.scrollViews.containing(.staticText, identifier: "export.pages").firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10), "The export sheet is on screen")
        XCTAssertTrue(item.waitForExistence(timeout: 30), "\(identifier) is in the look")
        let share = app.buttons["export.share"]
        for _ in 0..<8 {
            if item.frame.maxY <= share.frame.minY { break }
            sheet.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(item.exists && item.isHittable, "\(identifier) can be tapped")
        return item
    }

    /// The text view of the PDF that holds the text: PDFKit shows the whole document's text as the value of one text
    /// view.
    private func text(containing value: String, in app: XCUIApplication) -> XCUIElement {
        app.textViews.matching(NSPredicate(format: "value CONTAINS[c] %@", value)).firstMatch
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    @MainActor
    private func wait(for element: XCUIElement, toRead label: String) -> Bool {
        let reads = expectation(for: NSPredicate(format: "label == %@", label), evaluatedWith: element)
        return XCTWaiter().wait(for: [reads], timeout: 30) == .completed
    }

    @MainActor
    private func waitUntilSelected(_ element: XCUIElement) -> Bool {
        let chosen = expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: element)
        return XCTWaiter().wait(for: [chosen], timeout: 30) == .completed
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
