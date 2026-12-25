import XCTest

/// The dates of the rows. A period is a start and an end, each a month menu, with no month too, and a year typed on the
/// number pad; "currently here" hides the end and clears it. An end before the start is named once the person leaves the
/// period, and no longer once it is right. On a narrow screen the dates and the status line are on the page of the
/// row. How the dates are laid out, at the largest text size too, and what the switch hides are in `EditorFormTests`.
final class EditorDatesUITests: RuntimeIssueFailingTestCase {

    private let identity = "5B1F3C2E-7A4D-4F0B-9C6E-2D8A1E4B7C05"
    private let title = "Crane Operator"
    /// A date's month menu is a button and its year a text field, under one identifier.
    private let start = "editor.field.experiencePeriod.start"
    private let end = "editor.field.experiencePeriod.end"
    private let saved = "Saved on this device"
    private let oneFieldNotSaved = "One field is not saved: see the note under it. The rest is saved."

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Launching and moving

    /// One CV with one row, of `section`, in English, opened at that row: on its page, or in the form of a wide window.
    @MainActor
    private func launch(with row: String, in section: String) throws -> XCUIApplication {
        let cv = XCUIApplication.storedCV(identity: identity, title: title, sections: [section: "[\(row)]"])
        let app = try XCUIApplication.seeded([(identity, cv)], startsInFirst: true)
        app.launch()
        app.waitForForm(of: title)
        guard app.opensOnAPage(section) else { return app }
        let entry = app.element("editor.entry.\(section)")
        app.scrollForm(until: entry, named: "The row of \(section)")
        entry.tap()
        XCTAssertTrue(app.entryPage.waitForExistence(timeout: 30), "The row of \(section) opens its page")
        return app
    }

    @MainActor
    private func putKeyboardAway(in app: XCUIApplication) {
        app.buttons["keyboard.done"].tap()
        XCTAssertTrue(wait(for: NSPredicate(format: "exists == false"), app.keyboards.firstMatch), "Done puts it away")
    }

    @MainActor
    private func wait(for predicate: NSPredicate, _ element: XCUIElement) -> Bool {
        XCTWaiter().wait(for: [expectation(for: predicate, evaluatedWith: element)], timeout: 30) == .completed
    }

    // MARK: Dates

    /// Opens the month menu of the date, checks that it offers no month, and picks `month`.
    @MainActor
    private func pick(_ month: String, in date: String, _ app: XCUIApplication) {
        let menu = app.buttons.matching(identifier: date).firstMatch
        app.scrollForm(until: menu, named: "The month of \(date)")
        menu.tap()
        XCTAssertTrue(app.buttons["No month"].waitForExistence(timeout: 30), "The menu offers no month")
        app.buttons[month].tap()
        let shows = NSPredicate(format: "label CONTAINS %@ OR value == %@", month, month)
        XCTAssertTrue(wait(for: shows, menu), "The month of \(date) shows \(month): \(menu.label)")
    }

    /// Types `year` in place of the year of the date, on the number pad, and puts the keyboard away.
    @MainActor
    private func type(_ year: String, in date: String, _ app: XCUIApplication) {
        let field = app.textFields[date]
        app.scrollForm(until: field, named: "The year of \(date)")
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 30), "The year takes the keyboard")
        if app.windows.firstMatch.horizontalSizeClass != .regular {
            let letter = app.keyboards.keys.matching(NSPredicate(format: "label ==[c] %@", "a")).firstMatch
            XCTAssertFalse(letter.exists, "The year takes the number pad, which has no letters")
        }
        // An empty field gives its grey prompt as its value
        let shown = field.value as? String ?? ""
        let typed = shown == field.placeholderValue ? "" : shown
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: typed.count) + year)
        putKeyboardAway(in: app)
    }

    /// The start and the end of a job take a month from the menu and a year from the number pad. An end before the
    /// start is named once the person leaves the period, and no longer once it is right; then the CV is saved. The menu
    /// closes on the pick, so an end month picked before the start month is named at once: the year was left before,
    /// and nothing else is touched after the pick.
    ///
    /// The problem is named in the status line, which a UI test can read: the note under the period is for the eye, and
    /// VoiceOver reads it as custom content, which XCUITest does not show.
    @MainActor
    func testMonthsAndYearsAreStoredAndAnEndBeforeTheStartIsNamed() throws {
        let app = try launch(
            with: #"{"role":"Crane driver","company":"Venn Build","location":"","description":"","current":false}"#,
            in: "experiences")

        pick("March", in: start, app)
        type("2021", in: start, app)
        type("2021", in: end, app)
        assertStatus(saved, "An end year with no month is no problem", app)

        pick("January", in: end, app)
        assertStatus(oneFieldNotSaved, "The end month picked before the start is named", app)

        pick("June", in: end, app)
        assertStatus(saved, "Named no more once the month is right", app)

        type("2019", in: end, app)
        assertStatus(oneFieldNotSaved, "The end year before the start is named", app)

        type("2023", in: end, app)
        assertStatus(saved, "Named no more once the year is right", app)
        XCTAssertEqual(app.textFields[start].value as? String, "2021")
        XCTAssertEqual(app.textFields[start].label, "Start year", "VoiceOver reads the year by its label")
        XCTAssertEqual(app.textFields[end].value as? String, "2023")
    }

    /// The save status, under the title in the bar, comes to read `words`.
    @MainActor
    private func assertStatus(
        _ words: String, _ message: String, _ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let status = app.staticTexts["editor.status"]
        app.scrollForm(until: status, named: "The status line", forward: false, file: file, line: line)
        XCTAssertTrue(status.waitUntil(reads: words), "\(message): \(status.label)", file: file, line: line)
    }
}
