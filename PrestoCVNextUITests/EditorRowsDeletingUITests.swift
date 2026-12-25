import XCTest

/// The rows a person deletes from the open CV's sections, and what stays. A row with something in it goes only once
/// the person confirms, in a dialog that names it; a blank row goes at once. Delete is behind a swipe, behind the minus
/// edit mode shows on every row, in the row's context menu and among its VoiceOver actions. What the person typed stays
/// when they leave the editor or the system ends the app.
final class EditorRowsDeletingUITests: RuntimeIssueFailingTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Removing

    /// The row of a certification: its field where the row holds it, the button of its page on a narrow window.
    @MainActor
    private func certification(_ name: String, in app: XCUIApplication) -> XCUIElement {
        guard app.opensOnAPage("certifications") else {
            return app.textFields.matching(identifier: "editor.field.certificationName")
                .matching(NSPredicate(format: "value == %@", name)).firstMatch
        }
        return app.buttons.matching(identifier: "editor.entry.certifications")
            .matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
    }

    /// Every Delete in the tree. One opened before and closed since may stay there: the one to tap is the one a tap
    /// reaches.
    @MainActor
    private func deletes(in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label == %@", "Delete"))
    }

    /// Taps the Delete that a swipe or a minus opens at the end of the row of `name`.
    @MainActor
    private func tapTheDelete(ofTheRowNamed name: String, in app: XCUIApplication) {
        let deletes = deletes(in: app)
        let opened = NSPredicate { _, _ in deletes.allElementsBoundByIndex.contains { $0.canBeTapped(in: app) } }
        XCTAssertEqual(XCTWaiter().wait(for: [expectation(for: opened, evaluatedWith: app)], timeout: 30), .completed,
                       "The row of \(name) opens to its Delete")
        deletes.allElementsBoundByIndex.last { $0.canBeTapped(in: app) }?.tap()
    }

    /// The Delete of the dialog: the swipe's own Delete, closed once tapped, may stay in the tree.
    @MainActor
    private func confirmDelete(in app: XCUIApplication) {
        let delete = deletes(in: app).allElementsBoundByIndex.last { $0.canBeTapped(in: app) }
        XCTAssertNotNil(delete, "The dialog offers Delete")
        delete?.tap()
    }

    /// Waits for the dialog that asks before the row of `name` goes, and returns its question.
    @MainActor
    @discardableResult
    private func assertTheDialog(names name: String, in app: XCUIApplication) -> XCUIElement {
        let question = app.staticTexts["Delete “\(name)”?"]
        XCTAssertTrue(question.waitForExistence(timeout: 30), "The dialog names \(name)")
        return question
    }

    /// Delete is behind a swipe, a long press and the minus of edit mode. A row with text goes only once the person
    /// confirms, in a dialog that names it, and only that row goes; Cancel keeps it. A blank row goes at once. That
    /// every section shows the minus is in `EditorRowsTests`, and which rows are blank in `EditorRowTests`.
    @MainActor
    func testDeletingRowsAsksFirst() throws {
        let app = try XCUIApplication.openRows(holding: [
            "education": #"[{"degree":"Geodesy","school":"","description":"","current":false}]"#,
            "skills": #"[{"name":"Surveying"},{"name":"Sketching"}]"#,
            "certifications": "[" + ["Welding", "Rigging", "Crane"].map {
                #"{"name":"\#($0)","issuer":"","description":""}"#
            }.joined(separator: ",") + "]",
        ])

        XCTContext.runActivity(named: "The swipe of a study") { _ in
            let study = app.opensOnAPage("education")
                ? app.buttons["editor.entry.education"] : app.textFields["editor.field.educationDegree"]
            app.scrollForm(until: study, named: "The row of education")
            study.swipeLeft()
            tapTheDelete(ofTheRowNamed: "Geodesy", in: app)
            assertTheDialog(names: "Geodesy", in: app)
            XCTAssertTrue(study.exists, "The row stays until the person confirms")
            confirmDelete(in: app)
            XCTAssertTrue(study.waitUntilGone(), "The row goes once the person confirms")
        }

        XCTContext.runActivity(named: "The swipe of a certification between two others") { _ in
            let rigging = certification("Rigging", in: app)
            app.scrollForm(until: rigging, named: "The certification Rigging")
            rigging.swipeLeft()
            tapTheDelete(ofTheRowNamed: "Rigging", in: app)
            let question = assertTheDialog(names: "Rigging", in: app)
            XCTAssertTrue(app.staticTexts["This cannot be undone."].exists)
            app.cancelDialog(showing: question)
            XCTAssertTrue(rigging.exists, "Cancel keeps the row")

            rigging.swipeLeft()
            tapTheDelete(ofTheRowNamed: "Rigging", in: app)
            assertTheDialog(names: "Rigging", in: app)
            confirmDelete(in: app)
            XCTAssertTrue(rigging.waitUntilGone(), "The row goes")
            XCTAssertTrue(certification("Welding", in: app).exists, "The row before stays")
            XCTAssertTrue(certification("Crane", in: app).exists, "The row after stays")
            XCTAssertFalse(deletes(in: app).allElementsBoundByIndex.contains { $0.canBeTapped(in: app) },
                           "The row that came up is closed")
        }

        // VoiceOver's action "Delete <name>" is the context menu's button, which a UI test can reach: XCUITest has no
        // call for a custom action. Where the row is a field, the long press lands on the label above it, not its text
        XCTContext.runActivity(named: "The menu of a certification") { _ in
            let welding = certification("Welding", in: app)
            let height = app.opensOnAPage("certifications") ? 0.5 : -0.3
            welding.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: height)).press(forDuration: 1.2)
            let delete = app.buttons["Delete Welding"]
            XCTAssertTrue(delete.waitForExistence(timeout: 30), "The menu names the row")
            delete.tap()
            assertTheDialog(names: "Welding", in: app)
            confirmDelete(in: app)
            XCTAssertTrue(welding.waitUntilGone(), "The row goes once the person confirms")
        }

        XCTContext.runActivity(named: "The swipe of a blank certification") { _ in
            app.addRow(to: "certifications")
            let blank: XCUIElement
            if app.opensOnAPage("certifications") {
                app.leaveEntryPage()
                blank = app.buttons.matching(identifier: "editor.entry.certifications")
                    .matching(NSPredicate(format: "NOT (label CONTAINS %@)", "Crane")).firstMatch
            } else {
                app.putKeyboardAway()
                blank = app.textFields.matching(identifier: "editor.field.certificationName")
                    .matching(NSPredicate(format: "value != %@", "Crane")).firstMatch
            }
            app.scrollForm(until: blank, named: "The blank certification")
            blank.swipeLeft()
            tapTheDelete(ofTheRowNamed: "no name", in: app)
            XCTAssertTrue(blank.waitUntilGone(), "The blank row goes")
            XCTAssertFalse(app.staticTexts["Delete “Unnamed certification”?"].exists, "No dialog asks")
        }

        XCTContext.runActivity(named: "The minus of a skill") { _ in
            app.startReordering()
            let surveying = app.skill("Surveying")
            let minus = app.deleteControl(ofRow: "editor.chip.skill", holding: "Surveying")
            app.scrollForm(until: minus, named: "The minus of Surveying")
            minus.tap()
            tapTheDelete(ofTheRowNamed: "Surveying", in: app)
            let question = assertTheDialog(names: "Surveying", in: app)
            XCTAssertTrue(surveying.exists, "The row stays until the person confirms")
            app.cancelDialog(showing: question)
            XCTAssertTrue(surveying.exists, "Cancel keeps the row")

            app.scrollForm(until: minus, named: "The minus of Surveying")
            minus.tap()
            tapTheDelete(ofTheRowNamed: "Surveying", in: app)
            assertTheDialog(names: "Surveying", in: app)
            confirmDelete(in: app)
            XCTAssertTrue(surveying.waitUntilGone(), "The row goes once the person confirms")
            XCTAssertTrue(app.skill("Sketching").exists, "The other skill stays")
        }
    }

    // MARK: Staying

    /// What is typed is stored, and an app ended in the background does not lose it: the next launch on the same store
    /// folder lists the CV under its new title.
    @MainActor
    func testWhatIsTypedSurvivesTheAppBeingEndedInTheBackground() throws {
        let folder = "rows-\(UUID().uuidString)"
        let app = XCUIApplication()
        let file = XCUIApplication.storedCV(identity: RowsCV.identity, title: RowsCV.title)
        let seed = try XCUIApplication.seed(["\(RowsCV.identity).cv.json": file])
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextStorage", folder,
            "-PrestoCVNextReadyDesigns", "-PrestoCVNextSeed", seed,
        ]
        app.launch()
        app.openCV(titled: RowsCV.title)
        app.openDetails()
        let field = app.textInput("editor.field.title")
        field.tap()
        field.append(" Lead")
        XCTAssertTrue(app.saveStatus.waitUntil(reads: "Saved on this device"), "The text is stored")

        app.terminate()
        app.launchArguments = [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextStorage", folder,
            "-PrestoCVNextReadyDesigns",
        ]
        app.launch()

        XCTAssertTrue(app.listRow(titled: "\(RowsCV.title) Lead").waitForExistence(timeout: 30),
                      "The next launch lists the new title")
    }

    /// The swipe from the edge leaves like Back; before the pause that stores the text it stores it first. The pause is
    /// ten minutes here, so the title the list shows can only come from a write that leaving starts: the shell's store
    /// of the editor it lets go, or the list's store of the editors still alive before it reads. A wide window shows
    /// the list beside.
    @MainActor
    func testTheEdgeSwipeBeforeThePauseStoresThenLeaves() throws {
        let app = try XCUIApplication.openRows(autosavePause: "600")
        try XCTSkipUnless(app.isCompactWidth, "Only a narrow window has the edge swipe")
        app.openDetails()
        let field = app.textInput("editor.field.title")
        field.tap()
        field.append(" Lead")
        XCTAssertTrue(app.saveStatus.waitUntil(reads: "Unsaved changes"), "The text waits for the pause")
        app.putKeyboardAway()
        app.leaveDetailsPage()

        app.swipeBackFromTheLeftEdge()

        XCTAssertTrue(app.listRow(titled: "\(RowsCV.title) Lead").waitForExistence(timeout: 30),
                      "The list shows the typed title")
    }
}
