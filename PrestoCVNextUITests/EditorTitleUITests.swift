import XCTest

/// The open CV shows its name once (#641), small in the middle of the bar, with the save status under it (#696). The
/// form does not repeat the name. At the largest text size the bar keeps the name alone and the form's first line is
/// the status. A long name is cut by the bar, never the menu or Export. The menu offers Rename, which takes the person
/// to the title field, and Reorder, which turns on the rows' edit mode until Done. A wide window, where the list stands
/// beside the CV, shows the name in the detail's bar the same way.
final class EditorTitleUITests: RuntimeIssueFailingTestCase {

    private let engineer = (identity: "6B1F6C1E-1B8C-4C1B-9D55-1F3B2C8B7A01", title: "Backend Engineer")

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Tests

    /// The bar shows the name with the save status under it, in the middle of the bar over the form's column: on an
    /// iPad the bar runs on under the list beside the CV, so its own middle is not the column's. The form shows neither
    /// again: no cell stands above the card with the CV's title field but the header of its section, which XCUITest
    /// lists as a cell.
    @MainActor
    func testTheBarShowsTheNameOverTheStatus() throws {
        let app = try launchAndOpen(title: engineer.title)
        let bar = app.editorBar
        XCTAssertTrue(bar.waitForExistence(timeout: 30), "The editor has its bar")
        let status = bar.staticTexts["editor.status"]
        XCTAssertTrue(status.waitUntil(reads: "Saved on this device"), "The bar says where it is: \(status.label)")
        let name = bar.staticTexts.matching(NSPredicate(format: "label == %@", engineer.title)).firstMatch
        XCTAssertTrue(name.exists, "The bar shows the name: \(app.describeBars(showing: engineer.title))")
        XCTAssertLessThan(name.frame.midY, status.frame.midY, "The status stands under the name")
        let holdsTheTitle = NSPredicate(format: "identifier == %@", "editor.field.title")
        let titleCard = app.openForm.cells.containing(holdsTheTitle).firstMatch
        XCTAssertTrue(titleCard.exists, "The form holds the title field")
        XCTAssertEqual(
            name.frame.midX, titleCard.frame.midX, accuracy: 4,
            "The name stands in the middle of the bar, over the form's column \(titleCard.frame)")

        let again = app.openForm.staticTexts.matching(NSPredicate(format: "label == %@", engineer.title))
        XCTAssertEqual(
            again.count, 0, "The form does not repeat the name: \(again.allElementsBoundByIndex.map(\.frame))")
        XCTAssertFalse(app.openForm.staticTexts["editor.status"].exists, "The form does not repeat the status")
        let header = NSPredicate(format: "label == %@", "Personal details")
        let above = app.openForm.cells.allElementsBoundByIndex
            .filter { !$0.frame.isEmpty && $0.frame.maxY <= titleCard.frame.minY + 1 }
            .filter { $0.label != "Personal details" && !$0.staticTexts.matching(header).firstMatch.exists }
        XCTAssertEqual(
            above.map(\.frame), [], "The form starts with the title field at \(titleCard.frame): \(above.map(\.label))")
    }

    /// At the largest text size the bar cannot hold the status: the bar keeps the name, and the status is the form's
    /// first line. A long name stays whole in the field that holds it, and the menu and Export stay in reach beside the
    /// name the bar cuts.
    @MainActor
    func testAtTheLargestTextSizeTheStatusIsTheFormsFirstLine() throws {
        let long = "Senior Warehouse Logistics Coordinator for the Northern Distribution Hub"
        let app = try launchAndOpen(title: long, skills: 15, largestText: true)
        let bar = app.editorBar
        XCTAssertTrue(bar.waitForExistence(timeout: 30), "The editor has its bar")
        let status = app.openForm.staticTexts["editor.status"]
        XCTAssertTrue(status.waitUntil(reads: "Saved on this device"), "The form says where the text is")
        XCTAssertTrue(
            app.openForm.cells.firstMatch.staticTexts["editor.status"].exists, "The form's first line is the status")
        XCTAssertFalse(bar.staticTexts["editor.status"].exists, "The bar holds the name alone")

        let field = app.textInput("editor.field.title")
        XCTAssertTrue(field.waitForExistence(timeout: 30), "The form holds the title field")
        XCTAssertEqual(field.value as? String, long, "The title field holds the whole name")
        assertTheMenuAndExportWhole(beside: long, in: app, context: "at the largest text size")
    }

    /// A name longer than the bar is cut to "…" by the bar, in German, where the words are long: the menu and Export
    /// stay whole and in reach beside it, over the top of the form and once the form has scrolled.
    @MainActor
    func testALongNameLeavesTheMenuAndExportWhole() throws {
        let long = "Fachkraft für Lagerlogistik im Zentrallager Musterstadt Nord"
        let app = try launchAndOpen(title: long, skills: 15, language: ("de", "de_DE"))
        XCTAssertTrue(app.editorBar.waitForExistence(timeout: 30), "The editor has its bar")
        assertTheMenuAndExportWhole(beside: long, in: app, context: "over the top of the form")

        scrollToTheEnd(in: app)
        assertTheMenuAndExportWhole(beside: long, in: app, context: "once the form has scrolled")
    }

    /// A CV with no title shows the bar's word for it, as one with a name does.
    @MainActor
    func testAnUnnamedCVShowsUntitledCV() throws {
        let untitled = "Untitled CV"
        let app = try launchAndOpen(title: "", person: "")
        let bar = app.editorBar
        XCTAssertTrue(bar.waitForExistence(timeout: 30), "The editor has its bar")
        let name = bar.staticTexts.matching(NSPredicate(format: "label == %@", untitled)).firstMatch
        XCTAssertTrue(
            name.waitForExistence(timeout: 30),
            "The bar shows the word for a CV with no title: \(app.describeBars(showing: untitled))")
    }

    /// Rename, in the menu of the bar, takes the person to the CV's title field with the keyboard, also from the end of
    /// a long form.
    @MainActor
    func testRenameTakesThePersonToTheTitleField() throws {
        let app = try launchAndOpen(title: engineer.title, skills: 15)
        scrollToTheEnd(in: app)

        app.moreActionsItem("Rename").tap()

        let field = app.textInput("editor.field.title")
        XCTAssertTrue(field.waitUntilFocused(), "The title field takes the keyboard")
        XCTAssertTrue(field.waitUntilInReach(), "The title field is on screen")
        XCTAssertEqual(field.value as? String, engineer.title, "The field holds the name to change")
    }

    /// Reorder, in the menu of the bar, turns on edit mode: each row shows the minus that deletes it, and the bar shows
    /// Done, which turns edit mode off. Without a row, Reorder is off.
    @MainActor
    func testReorderTurnsEditModeOnUntilDone() throws {
        let empty = try launchAndOpen(title: engineer.title)
        XCTAssertFalse(empty.moreActionsItem("Reorder").isEnabled, "No row: Reorder is off")
        empty.terminate()

        let app = try launchAndOpen(title: engineer.title, skills: 2)
        XCTAssertFalse(app.editModeDone.exists, "Done shows only in edit mode")
        let done = app.startReordering()
        let minus = app.deleteControl(ofRow: "editor.field.skillName", holding: "Skill 1")
        app.scrollForm(until: minus, named: "The minus of the first skill")

        done.tap()
        XCTAssertTrue(minus.waitUntilGone(), "Done leaves edit mode")
        XCTAssertTrue(done.waitUntilGone(), "Done goes with edit mode")
    }

    /// Rename while the rows are in edit mode gives the title field the keyboard, and Done still leaves edit mode: the
    /// menu offers Reorder again. A test once reached this by a tap meant to close the menu, and Done stayed.
    @MainActor
    func testDoneLeavesEditModeAfterRename() throws {
        let app = try launchAndOpen(title: engineer.title, skills: 2)
        let done = app.startReordering()
        app.moreActionsItem("Rename").tap()
        XCTAssertTrue(app.textInput("editor.field.title").waitUntilFocused(), "The title field takes the keyboard")

        done.tap()
        XCTAssertTrue(done.waitUntilGone(), "Done goes with edit mode, with the keyboard up")
        XCTAssertTrue(app.moreActionsItem("Reorder").isEnabled, "Edit mode is off: Reorder is on again")
    }

    // MARK: Helpers

    /// Scrolls the form to its last row, the interests' add row. Swipes glide on: the even steps of
    /// `scrollForm(until:named:)` did not reach the end of fifteen skills on an iPhone.
    @MainActor
    private func scrollToTheEnd(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let end = app.buttons["editor.add.interests"]
        for _ in 0..<8 where !(end.exists && end.isHittable) {
            app.openForm.swipeUp()
        }
        app.scrollForm(until: end, named: "The end of the form", file: file, line: line)
    }

    /// The menu and Export are in the bar, whole and in reach, and no copy of `title` lies over either.
    @MainActor
    private func assertTheMenuAndExportWhole(
        beside title: String, in app: XCUIApplication, context: String, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let copies = app.navigationBars.staticTexts.matching(NSPredicate(format: "label == %@", title))
            .allElementsBoundByIndex.map(\.frame)
        for (identifier, words) in [("editor.more", "More actions"), ("editor.export", "Export")] {
            let button = app.navigationBars.buttons[identifier]
            XCTAssertTrue(button.exists && button.isHittable, "\(words) is in reach \(context)", file: file, line: line)
            XCTAssertTrue(button.isEnabled, "\(words) is on \(context)", file: file, line: line)
            let covered = copies.filter { $0.intersects(button.frame.insetBy(dx: 1, dy: 1)) }
            XCTAssertEqual(
                covered, [], "The name lies over \(words) at \(button.frame) \(context)", file: file, line: line)
        }
    }

    /// A store folder of its own with one CV titled `title`, holding `skills` skills so that the form is longer than
    /// any screen, in `language` and at the largest text size if asked, opened. A CV with no title and
    /// no person is the only row of the list, with no title to find it by.
    @MainActor
    private func launchAndOpen(
        title: String, person: String = "Dario Venn", skills: Int = 0, largestText: Bool = false,
        language: (code: String, locale: String) = ("en", "en_US")
    ) throws -> XCUIApplication {
        let names = (0..<skills).map { "{\"name\":\"Skill \($0 + 1)\"}" }
        let json = XCUIApplication.storedCV(
            identity: engineer.identity, title: title, person: person, sections: ["skills": "[\(names.joined(separator: ","))]"])
        let seed = try XCUIApplication.seed(["\(engineer.identity).cv.json": json])
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(\(language.code))", "-AppleLocale", language.locale, "-PrestoCVNextEmptyStorage",
            "-PrestoCVNextReadyDesigns", "-PrestoCVNextSeed", seed,
        ]
        if largestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        if title.isEmpty {
            let row = app.element("shell.row")
            XCTAssertTrue(row.waitForExistence(timeout: 30), "The list shows the CV without a title")
            row.tap()
            XCTAssertTrue(app.textInput("editor.field.title").waitForExistence(timeout: 30), "The form opens")
        } else {
            app.openCV(titled: title)
        }
        return app
    }
}
