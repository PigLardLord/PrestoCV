import XCTest

/// The rows a person adds to the open CV's sections. A new row comes into view with the cursor in its first field. The
/// level of a skill and of a language are menus. On a narrow screen a new job, study, language, certification or
/// profile opens on a page of its own, and its row in the form names what was typed. The header of a section counts its
/// rows. What a form shows without a touch, and at the largest text size, is in `EditorRowsTests` and `EditorFormTests`.
final class EditorRowsUITests: RuntimeIssueFailingTestCase {

    /// The menus of a level, by section.
    private let menus = ["skills": "editor.field.skillLevel", "languages": "editor.field.languageProficiency"]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Adding

    /// A new study, skill, language and interest take the cursor in their first field: what the person types lands
    /// there. A study opens on a page of its own: its description takes text, loses it letter by letter and takes new
    /// text, and back shows the study in the form under what was typed. The level of a skill, a row of the form, and of
    /// a language, on a page, are menus of words: "3 of 5", and the levels of the European framework. The add row takes
    /// a tap past its words too. `EditorRowsTests` checks the first field, its cursor and its label in all seven
    /// sections.
    @MainActor
    func testNewRowsTakeWhatIsTyped() throws {
        let app = try XCUIApplication.openRows()

        addAndName("education", in: "educationDegree", "Surveying", app)
        let description = app.textViews["editor.field.educationDescription"]
        XCTAssertTrue(description.exists, "A new study shows its description")
        typeClearAndTypeAgain(in: description, app)
        leavePage(of: "education", naming: "Surveying", in: app)

        // Checked while the new row is in view: the form loads only the rows on screen
        addAndName("skills", in: "skillName", "Welding", app)
        choose("3 of 5", in: "skills", label: "Level", app)

        addAndName("languages", in: "language", "German", app)
        choose("B2 – Upper intermediate", in: "languages", label: "Proficiency", app)
        leavePage(of: "languages", naming: "German", in: app)

        addAndName("interests", in: "interest", "Cycling", pastTheWords: true, app)
    }

    /// Adds a row to the section and types into it without a tap: the text lands in its first field.
    @MainActor
    private func addAndName(
        _ section: String, in field: String, _ text: String, pastTheWords: Bool = false, _ app: XCUIApplication
    ) {
        app.addRow(to: section, pastTheWords: pastTheWords)
        app.typeText(text)
        XCTAssertTrue(
            app.textFields["editor.field.\(field)"].waitUntil(holds: text), "The new row of \(section) has the cursor")
        app.putKeyboardAway()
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

    /// Opens the menu of the section's row, checks that it offers no level too, picks `choice`, and checks that the menu
    /// shows it.
    @MainActor
    private func choose(_ choice: String, in section: String, label: String, _ app: XCUIApplication) {
        let menu = app.buttons.matching(identifier: menus[section] ?? "").firstMatch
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

    /// Rows added one after another to a long section: the add button sits at the foot of the screen, and each new row
    /// still comes into view above the keyboard, with the cursor in its first field. Return ends the entry and adds
    /// nothing. A tap on a skill just typed puts the cursor in it. A row added while another is swiped open keeps both.
    /// Skills stay in the form on every screen.
    @MainActor
    func testSkillsAddedOneAfterAnother() throws {
        let app = try XCUIApplication.openRows()
        let names = app.textFields.matching(identifier: "editor.field.skillName")

        for number in 1...3 {
            app.addRow(to: "skills")
            assertTheNewSkillTakes("Welding \(number)", in: app)
            if number < 3 { app.putKeyboardAway() }
        }
        let third = app.skill("Welding 3")
        app.typeText("\n")
        XCTAssertTrue(third.waitUntilUnfocused(), "Return ends the entry of the field")
        XCTAssertTrue(app.keyboards.firstMatch.waitUntilGone(), "Return closes the keyboard")
        XCTAssertTrue(third.exists, "Return adds no line to the field")
        XCTAssertEqual(names.count, 3, "Return adds no row")

        for number in 1...3 {
            let field = app.skill("Welding \(number)")
            app.scrollForm(until: field, named: "The skill Welding \(number)")
            app.assertATap(at: CGVector(dx: 0.5, dy: 0.5), of: field, startsTyping: "Welding \(number)")
        }

        // Brought into reach before the swipe: a drag of the form would close the open row
        let add = app.buttons["editor.add.skills"]
        app.scrollForm(until: add, named: "The add button of skills")
        third.swipeLeft()
        XCTAssertTrue(app.buttons["Delete"].waitForExistence(timeout: 30), "The row is open")
        // The first tap beside an open row only closes it: the system swallows it, as for any swiped row. The next adds
        add.tap()
        XCTAssertTrue(app.buttons["Delete"].waitUntilGone(), "The first tap closes the open row")
        XCTAssertEqual(names.count, 3, "The first tap adds no row")
        add.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 30), "The second tap adds a row")
        assertTheNewSkillTakes("Welding 4", in: app)
        // The form moves up for the new row and lets go of the first ones, so all four cannot be counted
        XCTAssertEqual(
            names.allElementsBoundByIndex.suffix(2).map { $0.value as? String }, ["Welding 3", "Welding 4"],
            "The open row stays and one row is added after it")
    }

    /// Types `text` where the cursor is, and checks that a skill took it and stands above the keyboard.
    @MainActor
    private func assertTheNewSkillTakes(_ text: String, in app: XCUIApplication) {
        app.typeText(text)
        let field = app.skill(text)
        XCTAssertTrue(field.waitForExistence(timeout: 30), "The row of \(text) has the cursor")
        let inView = expectation(for: NSPredicate(format: "hittable == true"), evaluatedWith: field)
        XCTAssertEqual(XCTWaiter().wait(for: [inView], timeout: 30), .completed, "The row of \(text) is in view")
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
            app.putKeyboardAway()
            app.scrollForm(until: skills, named: "The header of the skills", forward: false)
            XCTAssertEqual(skills.value as? String, count, "The header counts the rows, \(text) the last")
        }
    }

    // MARK: Return

    /// Return in a field of a row ends the entry at the largest text size, where the field wraps: it lets go of the
    /// focus, the keyboard closes and no line and no row is added. The normal size is in
    /// `testSkillsAddedOneAfterAnother`.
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
