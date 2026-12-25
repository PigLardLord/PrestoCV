import XCTest

/// The skills and the interests of the open CV, shown as chips side by side (#697): adding one, its sheet with the name
/// and the level, and removing it from the sheet and from its menu. Their order, and the minus of the edit mode, are in
/// `EditorReorderUITests` and `EditorRowsDeletingUITests`. What the chips show without a touch is in `EditorRowsTests`.
final class EditorChipsUITests: RuntimeIssueFailingTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Adding

    /// Skills added one after another: each opens its sheet with the cursor in a name that is in view, and shows as a
    /// chip once the sheet closes, by Done or by Return, which adds nothing. A tap on a chip opens its sheet again.
    @MainActor
    func testChipsAddedOneAfterAnother() throws {
        let app = try XCUIApplication.openRows()
        let chips = app.buttons.matching(identifier: "editor.chip.skill")

        for number in 1...4 {
            let name = "Welding \(number)"
            app.addRow(to: "skills")
            app.typeText(name)
            let field = app.textFields["editor.field.skillName"]
            XCTAssertTrue(field.waitUntil(holds: name), "The sheet of a new skill has the cursor in its name")
            XCTAssertTrue(field.isHittable, "The name is in view above the keyboard")
            if number < 4 {
                app.closeChip()
            } else {
                app.typeText("\n")
                XCTAssertTrue(app.buttons["editor.chip.done"].waitUntilGone(), "Return closes the sheet")
            }
            XCTAssertTrue(app.skill(name).waitForExistence(timeout: 30), "\(name) shows as a chip")
            XCTAssertEqual(chips.count, number, "One chip for each skill added")
        }

        let second = app.skill("Welding 2")
        app.scrollForm(until: second, named: "The chip Welding 2", forward: false)
        second.tap()
        XCTAssertTrue(app.textFields["editor.field.skillName"].waitUntil(holds: "Welding 2"), "A tap opens its sheet")
        app.closeChip()
        XCTAssertEqual(chips.count, 4, "Opening a chip adds none")
    }

    /// The level of a skill is a menu of words in its sheet, and the chip tells it to VoiceOver. An interest has a name
    /// only.
    @MainActor
    func testAChipTakesItsLevelInTheSheet() throws {
        let app = try XCUIApplication.openRows()
        app.addRow(to: "skills")
        app.typeText("Welding")
        let level = app.buttons["editor.field.skillLevel"]
        XCTAssertTrue(level.label.contains("Level"), "\(level.label) reads its name")
        level.tap()
        XCTAssertTrue(app.buttons["Not set"].waitForExistence(timeout: 30), "The menu offers no level")
        app.buttons["3 of 5"].tap()
        let shows = NSPredicate { element, _ in
            guard let element = element as? XCUIElement else { return false }
            return element.label.contains("3 of 5") || (element.value as? String) == "3 of 5"
        }
        XCTAssertEqual(XCTWaiter().wait(for: [expectation(for: shows, evaluatedWith: level)], timeout: 30), .completed,
                       "The menu shows the level")
        app.closeChip()
        XCTAssertTrue(app.skill("Welding").waitUntil(holds: "Level 3 of 5"), "The chip tells its level")

        app.addRow(to: "interests")
        app.typeText("Cycling")
        XCTAssertFalse(level.exists, "An interest has no level")
        app.closeChip()
        let interest = app.buttons["editor.chip.interest"]
        XCTAssertTrue(interest.waitForExistence(timeout: 30), "The interest shows as a chip")
        XCTAssertTrue(interest.label.contains("Cycling"), "\(interest.label) names the interest")
    }

    // MARK: Removing

    /// Deleting a chip asks first, from its sheet and from its menu: Cancel keeps it, Delete removes it.
    @MainActor
    func testRemovingAChipAsksFirst() throws {
        let app = try XCUIApplication.openRows(holding: ["skills": #"[{"name":"Welding"},{"name":"Rigging"}]"#])
        let welding = app.skill("Welding")
        app.scrollForm(until: welding, named: "The chip Welding")
        welding.tap()
        let delete = app.buttons["editor.chip.delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 30), "The sheet offers Delete")
        delete.tap()
        app.cancelDialog(showing: assertTheQuestion(names: "Welding", in: app))
        XCTAssertTrue(app.textFields["editor.field.skillName"].waitUntil(holds: "Welding"), "Cancel keeps the skill")
        delete.tap()
        confirm(assertTheQuestion(names: "Welding", in: app), in: app)
        XCTAssertTrue(app.buttons["editor.chip.done"].waitUntilGone(), "The sheet closes with its chip")
        XCTAssertTrue(welding.waitUntilGone(), "The chip goes")

        let rigging = app.skill("Rigging")
        XCTAssertTrue(rigging.exists, "The other chip stays")
        rigging.press(forDuration: 1.2)
        let inMenu = app.buttons["Delete Rigging"]
        XCTAssertTrue(inMenu.waitForExistence(timeout: 30), "The menu of a chip offers Delete")
        inMenu.tap()
        confirm(assertTheQuestion(names: "Rigging", in: app), in: app)
        XCTAssertTrue(rigging.waitUntilGone(), "The chip goes")
    }

    /// A new chip with nothing in it goes without a question.
    @MainActor
    func testABlankChipGoesAtOnce() throws {
        let app = try XCUIApplication.openRows()
        app.addRow(to: "interests")
        app.buttons["editor.chip.delete"].tap()
        XCTAssertTrue(app.buttons["editor.chip.done"].waitUntilGone(), "The sheet closes")
        XCTAssertFalse(app.staticTexts["Delete “Unnamed interest”?"].exists, "Nothing to confirm")
        XCTAssertEqual(app.buttons.matching(identifier: "editor.chip.interest").count, 0, "No chip is left")
    }

    /// The question that asks before the chip called `name` goes.
    @MainActor
    private func assertTheQuestion(names name: String, in app: XCUIApplication) -> XCUIElement {
        let question = app.staticTexts["Delete “\(name)”?"]
        XCTAssertTrue(question.waitForExistence(timeout: 30), "The question names the chip")
        XCTAssertTrue(app.staticTexts["This cannot be undone."].exists, "The question says it is final")
        return question
    }

    /// Taps the Delete of the open question: the last one on screen, over the sheet's own.
    @MainActor
    private func confirm(_ question: XCUIElement, in app: XCUIApplication) {
        let deletes = app.buttons.matching(NSPredicate(format: "label == %@", "Delete")).allElementsBoundByIndex
        guard let delete = deletes.last(where: { $0.isHittable }) else { return XCTFail("The question offers Delete") }
        delete.tap()
        XCTAssertTrue(question.waitUntilGone(), "The question closes")
    }
}
