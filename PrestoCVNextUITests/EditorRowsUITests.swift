import XCTest

/// The rows a person adds to the open CV's sections. A new row comes into view with the cursor in its first field. The
/// level of a language is a menu. On a narrow screen a new job, study, language, certification or profile opens on a
/// page of its own, and its row in the form names what was typed. The header of a section counts its rows. Skills and
/// interests are chips: `EditorChipsUITests`. What a form shows without a touch, and at the largest text size, is in `EditorRowsTests` and `EditorFormTests`.
final class EditorRowsUITests: RuntimeIssueFailingTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Adding

    /// A new study and language take the cursor in their first field: what the person types lands there. A study opens on a page of its own: its description takes text, loses it letter by letter and takes new
    /// text, and back shows the study in the form under what was typed. Return ends the entry of a language and
    /// adds nothing. The level of a language is a menu of words, the levels of the European framework. The add row
    /// takes a tap past its words too. `EditorRowsTests` checks the first field, its cursor and its label in all seven
    /// sections.
    @MainActor
    func testNewRowsTakeWhatIsTyped() throws {
        let app = try XCUIApplication.openRows()

        addAndName("education", in: "educationDegree", "Surveying", app)
        let description = app.textViews["editor.field.educationDescription"]
        XCTAssertTrue(description.exists, "A new study shows its description")
        typeClearAndTypeAgain(in: description, app)
        leavePage(of: "education", naming: "Surveying", in: app)

        addAndName("languages", in: "language", "German", pastTheWords: true, endsWithReturn: true, app)
        choose("B2 – Upper intermediate", label: "Proficiency", app)
        leavePage(of: "languages", naming: "German", in: app)
    }

    /// Adds a row to the section and types into it without a tap: the text lands in its first field.
    @MainActor
    private func addAndName(
        _ section: String, in field: String, _ text: String, pastTheWords: Bool = false, endsWithReturn: Bool = false,
        _ app: XCUIApplication
    ) {
        app.addRow(to: section, pastTheWords: pastTheWords)
        app.typeText(text)
        let first = app.textFields["editor.field.\(field)"]
        XCTAssertTrue(first.waitUntil(holds: text), "The new row of \(section) has the cursor")
        guard endsWithReturn else { return app.putKeyboardAway() }
        app.typeText("\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitUntilGone(), "Return closes the keyboard")
        XCTAssertTrue(first.waitUntil(holds: text), "Return adds no line to the field")
    }

    /// Goes back from the page of a row, where one is open, and checks that the row in the form names `text`.
    @MainActor
    private func leavePage(of section: String, naming text: String, in app: XCUIApplication) {
        guard app.entryPage.exists else { return }
        app.leaveEntryPage()
        let row = app.buttons["editor.entry.\(section)"]
        app.scrollForm(until: row, named: "The row of \(section)", forward: false)
        XCTAssertTrue(row.label.contains(text), "\(row.label) names \(text)")
    }

    @MainActor
    private func typeClearAndTypeAgain(in description: XCUIElement, _ app: XCUIApplication) {
        app.scrollForm(until: description, named: "The description of a study")
        description.tap()
        app.typeText("Thesis on triage")
        XCTAssertTrue(description.waitUntil(holds: "Thesis on triage"), "The description takes the text")
        app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "Thesis on triage".count))
        XCTAssertTrue(description.waitUntil(holds: ""), "The description empties")
        app.typeText("Second thought")
        XCTAssertTrue(description.waitUntil(holds: "Second thought"), "The description takes new text")
        app.putKeyboardAway()
    }

    /// Opens the menu of a language's level, checks that it offers no level too, picks `choice`, and checks that the menu
    /// shows it.
    @MainActor
    private func choose(_ choice: String, label: String, _ app: XCUIApplication) {
        let menu = app.buttons.matching(identifier: "editor.field.languageProficiency").firstMatch
        app.scrollForm(until: menu, named: "The menu \(label)")
        XCTAssertTrue(menu.label.contains(label), "\(menu.label) reads its name")
        menu.tap()
        XCTAssertTrue(app.buttons["Not set"].waitForExistence(timeout: 30), "The menu \(label) offers no level")
        app.buttons[choice].tap()
        let shows = NSPredicate { element, _ in
            guard let element = element as? XCUIElement else { return false }
            return element.label.contains(choice) || (element.value as? String) == choice
        }
        XCTAssertEqual(XCTWaiter().wait(for: [expectation(for: shows, evaluatedWith: menu)], timeout: 30), .completed,
                       "The menu \(label) shows \(choice)")
    }

    // MARK: Headers

    /// The header of a section reads its title, and the number of its rows in words once it has one (#696). The
    /// summary's header has no count.
    @MainActor
    func testAHeaderCountsTheRowsOfItsSection() throws {
        let app = try XCUIApplication.openRows()
        let summary = app.element("editor.header.summary")
        app.scrollForm(until: summary, named: "The header of the summary")
        XCTAssertEqual(summary.label, "Summary", "The summary has a header of its own")
        XCTAssertEqual(summary.value as? String ?? "", "", "The summary's header has no count")
        let skills = app.element("editor.header.skills")
        app.scrollForm(until: skills, named: "The header of the skills")
        XCTAssertEqual(skills.label, "Skills", "The header reads its title")
        XCTAssertEqual(skills.value as? String ?? "", "", "An empty section shows no count")

        for (text, count) in [("Welding", "1 entry"), ("Rigging", "2 entries")] {
            app.addRow(to: "skills")
            app.typeText(text)
            app.closeChip()
            app.scrollForm(until: skills, named: "The header of the skills", forward: false)
            XCTAssertEqual(skills.value as? String, count, "The header counts the rows, \(text) the last")
        }
    }

    // MARK: Return

    /// Return in a field of a row ends the entry at the largest text size, where the field wraps: it lets go of the
    /// focus, the keyboard closes and no line and no row is added. The normal size is in
    /// `testNewRowsTakeWhatIsTyped`, and the sheet of a chip in `EditorChipsUITests`.
    @MainActor
    func testReturnEndsTheEntryOfARowFieldAtTheLargestTextSize() throws {
        let app = try XCUIApplication.openRows(largestText: true)
        app.addRow(to: "experiences")

        app.typeText("Welding\n")

        let role = app.textInput("editor.field.experienceRole")
        XCTAssertTrue(role.waitUntilUnfocused(), "Return ends the entry of the field")
        XCTAssertTrue(app.keyboards.firstMatch.waitUntilGone(), "Return closes the keyboard")
        XCTAssertTrue(role.waitUntil(holds: "Welding"), "Return adds no line to the field")
        XCTAssertEqual(app.textFields.matching(identifier: "editor.field.experienceRole").count
                       + app.textViews.matching(identifier: "editor.field.experienceRole").count,
                    1, "Return adds no row")
    }
}
