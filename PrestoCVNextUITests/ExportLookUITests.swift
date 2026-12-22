import XCTest

/// The look of the PDF in the export sheet (#407, #699): under the small first page of the PDF, one card holds the
/// designs, then the colours, then the fonts, each a row of cards that scrolls sideways, on every device. A tap on a card
/// chooses it at once, the PDF is made again, and the CV keeps the choice. The launch is a first install, with the real
/// check of the bundled designs: the app checks them once it is open, and each joins the look once it passes (#566).
/// The look of a CV that leaves it to the design, or keeps one from an earlier version, `ExportSheetViewTests` reads in
/// process, and the look at the largest text size is in `ExportSheetUITests`.
final class ExportLookUITests: RuntimeIssueFailingTestCase {

    /// A CV the launch fixture stores before the app starts, in English, with its look.
    private struct StoredCV {
        let identity: String
        let title: String
        let design: String
        let palette: String
        let fonts: String
    }

    private let chosen = StoredCV(
        identity: "9E4C9F41-4EBF-4F4E-8A88-4C6E5FBE0D04", title: "Product Designer",
        design: "modern", palette: "ocean", fonts: "serif")
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: The look under the preview

    /// Every design joins the look, the look in use is the one chosen, and a tap changes it for good. The sheet stores
    /// the choice itself: closing it and going Back leaves nothing to discard, so nothing is asked.
    @MainActor
    func testChoiceIsShownAtOnceKeptInTheCVAndLeavingAsksNothing() throws {
        let app = try launch(chosen)
        openExport(chosen, in: app)

        waitForEveryDesign(in: app)
        XCTAssertTrue(reveal("look.design.modern", in: app).isSelected, "The design in use is chosen")
        XCTAssertFalse(app.buttons["look.design.minimal"].isSelected, "Only one design is chosen")
        XCTAssertTrue(reveal("look.palette.ocean", in: app).isSelected, "The colours in use are chosen")
        XCTAssertTrue(reveal("look.fonts.serif", in: app).isSelected, "The fonts in use are chosen")
        XCTAssertFalse(element("look.footer.kept", in: app).exists, "Every choice of the CV is one the app offers")
        XCTAssertFalse(app.buttons["export.look"].exists, "No line opens the look in a sheet of its own")
        keepScreenshot("The look under the preview", of: app)

        let plum = reveal("look.palette.plum", in: app)
        XCTAssertFalse(plum.isSelected, "Only one palette is chosen")
        plum.tap()
        XCTAssertTrue(waitUntilSelected(plum), "The colour tapped is chosen at once")
        XCTAssertFalse(app.buttons["look.palette.ocean"].isSelected, "It replaces the colour chosen before")
        XCTAssertTrue(app.buttons["export.preview.open"].waitForExistence(timeout: 60), "The PDF is made again")
        keepScreenshot("Plum chosen", of: app)

        let close = app.buttons["export.close"]
        close.tap()
        XCTAssertTrue(waitUntilGone(close), "Close takes the sheet away")
        app.buttons["editor.export"].tap()
        XCTAssertTrue(app.staticTexts["export.pages"].waitForExistence(timeout: 60), "The sheet counts the pages again")
        XCTAssertTrue(reveal("look.palette.plum", in: app).isSelected, "The CV keeps the colour chosen")

        close.tap()
        XCTAssertTrue(waitUntilGone(close), "Close takes the sheet away again")
        if app.isCompactWidth {
            XCTAssertTrue(app.backButton.waitForExistence(timeout: 10), "The editor has its Back")
            app.backButton.tap()
        }
        XCTAssertTrue(app.listRow(titled: chosen.title).waitForExistence(timeout: 30), "The list shows the CV")
        XCTAssertEqual(app.alerts.count, 0, "Leaving asks nothing")
        XCTAssertEqual(app.sheets.count, 0, "Leaving shows no question")
        XCTAssertEqual(app.dialogs.count, 0, "Leaving shows no dialog")
    }

    // MARK: Launching

    /// A store folder of its own with the CV, in English.
    @MainActor
    private func launch(_ cv: StoredCV) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextEmptyStorage",
            "-PrestoCVNextSeed", try seed(cv),
        ]
        app.launch()
        return app
    }

    private func seed(_ cv: StoredCV) throws -> String {
        // The store reads a CV from the file named by its identity; its look is the design and the codes it keeps
        let file = """
        {"schemaVersion":1,"id":"\(cv.identity)","revision":1,
         "createdAt":"2026-01-01T00:00:00Z","updatedAt":"2026-01-02T00:00:00Z","title":"\(cv.title)",
         "personal":{"fullName":"Ines Vartan","professionalTitle":"","email":"ines.vartan@example.com",
                     "phone":"+49 30 3456789","location":"","summary":""},
         "experiences":[],"education":[],"skills":[],"languages":[],"certifications":[],"profiles":[],"interests":[],
         "language":"en","design":{"design":"\(cv.design)","palette":"\(cv.palette)","fonts":"\(cv.fonts)"}}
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

    /// Opens the CV's export and waits for the PDF's page count.
    @MainActor
    private func openExport(_ cv: StoredCV, in app: XCUIApplication) {
        open(cv, in: app)
        app.buttons["editor.export"].tap()
        XCTAssertTrue(app.staticTexts["export.pages"].waitForExistence(timeout: 60), "The sheet counts the pages")
    }

    // MARK: Elements and waiting

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// Scrolls the export sheet, then the row of cards of the card's part, until the card can be tapped, and gives it
    /// back. The sheet scrolls down to the part, so that the card stands above the button at the bottom; a row scrolls
    /// sideways to a card beyond the screen's edge.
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
        let row = app.scrollViews.containing(.button, identifier: identifier).allElementsBoundByIndex.last
        for _ in 0..<6 {
            if item.isHittable { break }
            row?.swipeLeft(velocity: .slow)
        }
        XCTAssertTrue(item.exists && item.isHittable, "\(identifier) can be tapped")
        return item
    }

    @MainActor
    private func waitUntilSelected(_ element: XCUIElement) -> Bool {
        let chosen = expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: element)
        return XCTWaiter().wait(for: [chosen], timeout: 30) == .completed
    }

    /// Waits until the picker no longer says that more designs can join, then checks that every bundled design passed
    /// the real check and is offered (#566).
    @MainActor
    private func waitForEveryDesign(in app: XCUIApplication) {
        XCTAssertTrue(waitUntilGone(element("look.designs.checking", in: app)), "The check of the designs ends")
        for design in ["professional", "compact", "minimal", "modern"] {
            XCTAssertTrue(app.buttons["look.design.\(design)"].exists, "\(design) passes the check and joins the picker")
        }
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
