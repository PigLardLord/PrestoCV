import XCTest

/// What a tap and a swipe on a row of the open CV do: a tap anywhere on a row types in it or opens its page, and
/// nothing beside a row deletes it.
final class EditorRowsTouchingUITests: RuntimeIssueFailingTestCase {

    /// The menus of a level, by section.
    private let menus = ["skills": "editor.field.skillLevel", "languages": "editor.field.languageProficiency"]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Swiping and tapping beside

    /// The words that name where the control stands: a menu reads its choice, a text view its text.
    @MainActor
    private func state(of element: XCUIElement) -> String {
        "\(element.label)|\(element.value as? String ?? "")"
    }

    /// Taps next to the control, at the corners of its frame, closing a menu one opens by the `choice` it stands at,
    /// and checks that no row went and no dialog asked.
    @MainActor
    private func assertTapsBesideDeleteNothing(
        _ control: XCUIElement, at choice: String, in app: XCUIApplication, kept: String
    ) {
        let before = state(of: control)
        for offset in [(0.97, 0.85), (0.6, 0.85), (0.03, 0.85), (0.97, 0.15)] {
            control.coordinate(withNormalizedOffset: CGVector(dx: offset.0, dy: offset.1)).tap()
            if app.buttons["Not set"].exists { app.buttons[choice].tap() }
            XCTAssertFalse(asksToDelete(in: app), "No dialog asks")
        }
        XCTAssertTrue(control.exists, "The control stays")
        XCTAssertEqual(state(of: control), before, "Nothing changed")
        XCTAssertTrue(holds(kept, in: app), "\(kept) stays")
    }

    /// Swipes left from the control's right end, far enough to open the row's actions, and checks that the row opened
    /// with its Delete, nothing was asked and the control changed nothing.
    @MainActor
    private func assertSwipeFromOpensTheRowAndChangesNothing(
        _ control: XCUIElement, in app: XCUIApplication, kept: String, opensActions: Bool
    ) {
        let before = state(of: control)
        let start = control.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: -160, dy: 0)))

        if opensActions {
            XCTAssertTrue(app.buttons["Delete"].waitForExistence(timeout: 30), "The swipe opens the row to Delete")
        }
        XCTAssertFalse(asksToDelete(in: app), "Nothing is asked")
        XCTAssertEqual(state(of: control), before, "The control is unchanged")
        XCTAssertFalse(app.buttons["Not set"].exists, "No menu opened")
        XCTAssertTrue(holds(kept, in: app), "\(kept) stays")
    }

    /// Whether a dialog asks to delete a row.
    @MainActor
    private func asksToDelete(in app: XCUIApplication) -> Bool {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Delete “")).firstMatch.exists
    }

    /// Whether a field on the screen still holds the text.
    @MainActor
    private func holds(_ text: String, in app: XCUIApplication) -> Bool {
        app.textFields.matching(NSPredicate(format: "value == %@", text)).firstMatch.exists
    }

    // MARK: Touching a row

    /// A tap anywhere on the field of a skill that is already in the list puts the cursor in it: on its label, above
    /// its text, on its text, and below it. Each tap is made with the keyboard away, so that the tap itself focuses.
    /// Taps beside a level, and a swipe that starts on a level or on a study's description, delete and change nothing.
    /// The swipe opens the row to Delete; a study and a language open on a page on a narrow screen, where a row has no
    /// swipe actions to open.
    @MainActor
    func testTouchingAnExistingRow() throws {
        let app = try XCUIApplication.openRows(holding: [
            "education": #"[{"degree":"Geodesy","school":"","description":"Thesis on triage","current":false}]"#,
            "skills": #"[{"name":"Welding"},{"name":"Rigging"}]"#,
            "languages": #"[{"language":"German","proficiency":"b2"}]"#,
        ])

        XCTContext.runActivity(named: "A study's description") { _ in
            openPage(of: "education", in: app)
            let description = app.textViews["editor.field.educationDescription"]
            app.scrollForm(until: description, named: "The description of a study")
            assertSwipeFromOpensTheRowAndChangesNothing(
                description, in: app, kept: "Geodesy", opensActions: !app.opensOnAPage("education"))
            closeTheOpenRow(or: "education", in: app)
        }

        let welding = app.skill("Welding")
        // Two skills have a level each: the one beside Welding
        let level = app.openForm.cells.containing(NSPredicate(format: "value == %@", "Welding"))
            .buttons.matching(identifier: menus["skills"] ?? "").firstMatch
        XCTContext.runActivity(named: "A skill and its level") { _ in
            app.scrollForm(until: welding, named: "The skill Welding")
            for (place, offset) in [
                ("its upper part", 0.1), ("above its text", 0.3), ("its middle", 0.5), ("its lower part", 0.9),
            ] {
                app.assertATap(
                    at: CGVector(dx: 0.5, dy: offset), of: welding, startsTyping: "\(place) of the skill")
            }
            app.scrollForm(until: level, named: "The level of Welding")
            assertTapsBesideDeleteNothing(level, at: "Not set", in: app, kept: "Welding")
        }

        XCTContext.runActivity(named: "A language's level") { _ in
            openPage(of: "languages", in: app)
            let picker = app.buttons.matching(identifier: menus["languages"] ?? "").firstMatch
            app.scrollForm(until: picker, named: "The level of German")
            assertTapsBesideDeleteNothing(picker, at: "B2 – Upper intermediate", in: app, kept: "German")
            assertSwipeFromOpensTheRowAndChangesNothing(
                picker, in: app, kept: "German", opensActions: !app.opensOnAPage("languages"))
            closeTheOpenRow(or: "languages", in: app)
        }

        XCTContext.runActivity(named: "A swipe from a skill's level") { _ in
            app.scrollForm(until: level, named: "The level of Welding", forward: false)
            assertSwipeFromOpensTheRowAndChangesNothing(level, in: app, kept: "Welding", opensActions: true)
        }
    }

    /// The first touch of a form is a tap on a field's label. With one study and one language on an iPad, the form's own
    /// focus dropped what such a tap gave it, and no cursor came.
    @MainActor
    func testTheFirstTapOnAFieldsLabelStartsTyping() throws {
        let app = try XCUIApplication.openRows(holding: [
            "education": #"[{"degree":"Geodesy","school":"","description":"Thesis on triage","current":false}]"#,
            "languages": #"[{"language":"German","proficiency":"b2"}]"#,
        ])
        openPage(of: "languages", in: app)
        let language = app.textFields["editor.field.language"]
        app.scrollForm(until: language, named: "The language German")
        for time in ["the first time", "again, after Done"] {
            app.assertATap(
                at: CGVector(dx: 0.5, dy: 0.1), of: language, startsTyping: "the label of the language, \(time)")
        }
    }

    /// Opens the page of the section's row, where the section opens on one.
    @MainActor
    private func openPage(of section: String, in app: XCUIApplication) {
        guard app.opensOnAPage(section) else { return }
        let row = app.buttons["editor.entry.\(section)"]
        app.scrollForm(until: row, named: "The row of \(section)")
        row.tap()
        XCTAssertTrue(app.entryPage.waitForExistence(timeout: 30), "A tap on the row of \(section) opens its page")
    }

    /// Leaves the page of the section's row, or closes the row a swipe left open in the form: the system swallows the
    /// first tap beside it.
    @MainActor
    private func closeTheOpenRow(or section: String, in app: XCUIApplication) {
        guard !app.opensOnAPage(section) else { return app.leaveEntryPage() }
        app.buttons["editor.add.\(section)"].tap()
        XCTAssertTrue(app.buttons["Delete"].waitUntilGone(), "A tap beside the open row closes it")
    }
}
