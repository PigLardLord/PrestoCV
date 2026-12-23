import XCTest

/// The rows of the open CV's sections. A row the person adds comes into view with the cursor in its first field. A row
/// with something in it goes only once the person confirms, in a dialog that names it; a blank row goes at once. Delete is
/// behind a swipe, behind the minus edit mode shows on every row, in the row's context menu and among its VoiceOver
/// actions. The level of a skill and of a language are menus. On a narrow screen a new job, study, language,
/// certification or profile opens on a page of its own, and its row in the form names what was typed. What a form shows
/// without a touch, and at the largest text size, is in `EditorRowsTests` and `EditorFormTests`.
final class EditorRowsUITests: RuntimeIssueFailingTestCase {

    private let identity = "8D3A8E3A-3DAE-4E3D-9F77-3B5D4EAD9C03"
    private let title = "Site Foreman"

    /// Each section with the first field of a new row, the label VoiceOver reads for it, and a text to type in it.
    private let sections: [(name: String, first: String, label: String, text: String)] = [
        ("experiences", "editor.field.experienceRole", "Role", "Foreman"),
        ("education", "editor.field.educationDegree", "Degree", "Surveying"),
        ("skills", "editor.field.skillName", "Skill", "Welding"),
        ("languages", "editor.field.language", "Language", "German"),
        ("certifications", "editor.field.certificationName", "Certification", "Rigging"),
        ("profiles", "editor.field.profilePlatform", "Platform", "Mastodon"),
        ("interests", "editor.field.interest", "Interest", "Cycling"),
    ]

    /// The menu of a row of the section, where it has one.
    private let menus = ["skills": "editor.field.skillLevel", "languages": "editor.field.languageProficiency"]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Launching

    /// A store folder of its own with one CV holding `sections` (`XCUIApplication.storedCV`), in English, opened.
    /// `autosavePause`, in whole seconds, replaces the pause after typing before the text is stored.
    @MainActor
    private func launchAndOpen(
        holding sections: [String: String] = [:], largestText: Bool = false, autosavePause: String? = nil
    ) throws -> XCUIApplication {
        let cv = XCUIApplication.storedCV(identity: identity, title: title, sections: sections)
        let pause = autosavePause.map { ["-PrestoCVNextAutosavePause", $0] } ?? []
        let app = try XCUIApplication.seeded(
            [(identity, cv)], largestText: largestText, startsInFirst: true, arguments: pause)
        app.launch()
        app.waitForForm(of: title)
        return app
    }

    // MARK: Rows

    /// Adds a row to the section from the CV's form, leaving the page of a row first where one is open, and waits for
    /// the keyboard of its first field. On a narrow screen the new row's page opens. `pastTheWords` taps the far end of
    /// the add row.
    @MainActor
    private func addRow(to section: String, pastTheWords: Bool = false, in app: XCUIApplication) {
        if app.entryPage.exists { app.leaveEntryPage() }
        let add = app.buttons["editor.add.\(section)"]
        app.scrollForm(until: add, named: "The add button of \(section)")
        if pastTheWords { tapPastTheWords(ofTheAddRow: section, in: app) } else { add.tap() }
        if app.opensOnAPage(section) {
            XCTAssertTrue(app.entryPage.waitForExistence(timeout: 30), "A new row of \(section) opens its page")
        }
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 30), "A new row of \(section) takes the keyboard")
    }

    /// The row that adds an entry is as wide as its words, after a green plus (#696; `TappableRowTests` measures its
    /// width): the form's row around it is at least as tall as the smallest tap target, and takes a tap at its far end,
    /// past the words.
    @MainActor
    private func tapPastTheWords(ofTheAddRow section: String, in app: XCUIApplication) {
        let holdsTheAddRow = NSPredicate(format: "identifier == %@", "editor.add.\(section)")
        let row = app.openForm.cells.containing(holdsTheAddRow).firstMatch
        XCTAssertTrue(row.exists, "The add row stands in a row of the form")
        // A frame comes as a float: 44 points read 43.99…
        XCTAssertGreaterThan(row.frame.height, 43.99, "The add row is tall enough to tap: \(row.frame)")
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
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
    private func putKeyboardAway(in app: XCUIApplication) {
        app.buttons["keyboard.done"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitUntilGone(), "Done puts the keyboard away")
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

    /// The field of the skill that reads `name`.
    @MainActor
    private func skill(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.textFields.matching(identifier: "editor.field.skillName").matching(NSPredicate(format: "value == %@", name))
            .firstMatch
    }

    @MainActor
    private func assertATap(
        at offset: CGVector, of field: XCUIElement, startsTyping place: String, in app: XCUIApplication
    ) {
        let frame = field.frame
        field.coordinate(withNormalizedOffset: offset).tap()
        let focused = expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: field)
        XCTAssertEqual(XCTWaiter().wait(for: [focused], timeout: 10), .completed,
                       "A tap on \(place) (frame \(frame)) puts the cursor in it")
        putKeyboardAway(in: app)
    }

    // MARK: Adding

    /// Each section adds a row whose first field takes the cursor: what the person types lands there. VoiceOver reads
    /// the field by its label. A new study shows its description and a new certification its year, which is empty. Where
    /// the row opened on a page, back shows it in the form under what was typed. The level of a skill and of a language
    /// are menus of words: "3 of 5", and the levels of the European framework. The description of a study takes text,
    /// loses it letter by letter, and takes new text. The add row takes a tap past its words too.
    @MainActor
    func testANewRowOfEachSection() throws {
        let app = try launchAndOpen()

        for section in sections {
            addRow(to: section.name, pastTheWords: section.name == "interests", in: app)
            app.typeText(section.text)
            let first = app.textFields[section.first]
            XCTAssertTrue(first.waitUntil(holds: section.text), "The new row of \(section.name) has the cursor")
            XCTAssertEqual(first.label, section.label, section.first)
            putKeyboardAway(in: app)
            // Checked while the new row is in view: the form loads only the rows on screen
            switch section.name {
            case "education":
                let description = app.textViews["editor.field.educationDescription"]
                XCTAssertTrue(description.exists, "A new study shows its description")
                typeClearAndTypeAgain(in: description, app)
            case "skills": choose("3 of 5", in: "skills", label: "Level", app)
            case "languages": choose("B2 – Upper intermediate", in: "languages", label: "Proficiency", app)
            case "certifications":
                let year = app.textFields["editor.field.certificationIssued"]
                XCTAssertTrue(year.exists, "A new certification shows its year")
                // XCUITest gives an empty field's grey prompt as its value
                XCTAssertEqual(year.placeholderValue, "Year", "An empty year shows its prompt")
                XCTAssertEqual(year.value as? String, year.placeholderValue, "An empty year is empty, never 0")
            default: break
            }
            leavePage(of: section.name, naming: section.text, in: app)
        }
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
        putKeyboardAway(in: app)
    }

    /// Rows added one after another to a long section: the add button sits at the foot of the screen, and each new row
    /// still comes into view above the keyboard, with the cursor in its first field. Return ends the entry and adds
    /// nothing. A tap on a skill just typed puts the cursor in it. A row added while another is swiped open keeps both.
    /// Skills stay in the form on every screen.
    @MainActor
    func testSkillsAddedOneAfterAnother() throws {
        let app = try launchAndOpen()
        let names = app.textFields.matching(identifier: "editor.field.skillName")

        for number in 1...3 {
            addRow(to: "skills", in: app)
            assertTheNewSkillTakes("Welding \(number)", in: app)
            if number < 3 { putKeyboardAway(in: app) }
        }
        let third = skill("Welding 3", in: app)
        app.typeText("\n")
        XCTAssertTrue(third.waitUntilUnfocused(), "Return ends the entry of the field")
        XCTAssertTrue(app.keyboards.firstMatch.waitUntilGone(), "Return closes the keyboard")
        XCTAssertTrue(third.exists, "Return adds no line to the field")
        XCTAssertEqual(names.count, 3, "Return adds no row")

        for number in 1...3 {
            let field = skill("Welding \(number)", in: app)
            app.scrollForm(until: field, named: "The skill Welding \(number)")
            assertATap(at: CGVector(dx: 0.5, dy: 0.5), of: field, startsTyping: "Welding \(number)", in: app)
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
        let field = skill(text, in: app)
        XCTAssertTrue(field.waitForExistence(timeout: 30), "The row of \(text) has the cursor")
        let inView = expectation(for: NSPredicate(format: "hittable == true"), evaluatedWith: field)
        XCTAssertEqual(XCTWaiter().wait(for: [inView], timeout: 30), .completed, "The row of \(text) is in view")
    }

    // MARK: Removing

    /// Delete is behind a swipe, a long press and the minus of edit mode. A row with text goes only once the person
    /// confirms, in a dialog that names it, and only that row goes; Cancel keeps it. A blank row goes at once. That
    /// every section shows the minus is in `EditorRowsTests`, and which rows are blank in `EditorRowTests`.
    @MainActor
    func testDeletingRowsAsksFirst() throws {
        let app = try launchAndOpen(holding: [
            "education": #"[{"degree":"Geodesy","school":"","description":"","current":false}]"#,
            "skills": #"[{"name":"Welding"},{"name":"Rigging"},{"name":"Surveying"},{"name":"Sketching"}]"#,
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

        XCTContext.runActivity(named: "The swipe of a skill between two others") { _ in
            let rigging = skill("Rigging", in: app)
            app.scrollForm(until: rigging, named: "The skill Rigging")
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
            XCTAssertTrue(skill("Welding", in: app).exists, "The row before stays")
            XCTAssertTrue(skill("Surveying", in: app).exists, "The row after stays")
            XCTAssertFalse(deletes(in: app).allElementsBoundByIndex.contains { $0.canBeTapped(in: app) },
                           "The row that came up is closed")
        }

        // VoiceOver's action "Delete <name>" is the context menu's button, which a UI test can reach: XCUITest has no
        // call for a custom action. The long press lands on the label above the field, away from its text
        XCTContext.runActivity(named: "The menu of a skill") { _ in
            let welding = skill("Welding", in: app)
            welding.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: -0.3)).press(forDuration: 1.2)
            let delete = app.buttons["Delete Welding"]
            XCTAssertTrue(delete.waitForExistence(timeout: 30), "The menu names the row")
            delete.tap()
            assertTheDialog(names: "Welding", in: app)
            confirmDelete(in: app)
            XCTAssertTrue(welding.waitUntilGone(), "The row goes once the person confirms")
        }

        XCTContext.runActivity(named: "The swipe of a blank skill") { _ in
            addRow(to: "skills", in: app)
            putKeyboardAway(in: app)
            let blank = app.textFields.matching(identifier: "editor.field.skillName")
                .matching(NSPredicate(format: "NOT (value IN %@)", ["Surveying", "Sketching"])).firstMatch
            app.scrollForm(until: blank, named: "The blank skill")
            blank.swipeLeft()
            tapTheDelete(ofTheRowNamed: "no name", in: app)
            XCTAssertTrue(blank.waitUntilGone(), "The blank row goes")
            XCTAssertFalse(app.staticTexts["Delete “Unnamed skill”?"].exists, "No dialog asks")
        }

        XCTContext.runActivity(named: "The minus of a skill") { _ in
            app.startReordering()
            let surveying = skill("Surveying", in: app)
            let minus = app.deleteControl(ofRow: "editor.field.skillName", holding: "Surveying")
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
            XCTAssertTrue(skill("Sketching", in: app).exists, "The other skill stays")
        }
    }

    /// Waits for the dialog that asks before the row of `name` goes, and returns its question.
    @MainActor
    @discardableResult
    private func assertTheDialog(names name: String, in app: XCUIApplication) -> XCUIElement {
        let question = app.staticTexts["Delete “\(name)”?"]
        XCTAssertTrue(question.waitForExistence(timeout: 30), "The dialog names \(name)")
        return question
    }

    // MARK: Staying

    /// What is typed is stored, and an app ended in the background does not lose it: the next launch on the same store
    /// folder lists the CV under its new title.
    @MainActor
    func testWhatIsTypedSurvivesTheAppBeingEndedInTheBackground() throws {
        let folder = "rows-\(UUID().uuidString)"
        let app = XCUIApplication()
        let file = XCUIApplication.storedCV(identity: identity, title: title)
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextStorage", folder,
            "-PrestoCVNextReadyDesigns", "-PrestoCVNextSeed", try XCUIApplication.seed(["\(identity).cv.json": file]),
        ]
        app.launch()
        app.openCV(titled: title)
        let field = app.textInput("editor.field.title")
        field.tap()
        field.append(" Lead")
        XCTAssertTrue(app.staticTexts["editor.status"].waitUntil(reads: "Saved on this device"), "The text is stored")

        app.terminate()
        app.launchArguments = [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextStorage", folder,
            "-PrestoCVNextReadyDesigns",
        ]
        app.launch()

        XCTAssertTrue(app.listRow(titled: "\(title) Lead").waitForExistence(timeout: 30), "The next launch lists the new title")
    }

    /// The swipe from the edge leaves like Back; before the pause that stores the text it stores it first. The pause is
    /// ten minutes here, so the title the list shows can only come from a write that leaving starts: the shell's store
    /// of the editor it lets go, or the list's store of the editors still alive before it reads. A wide window shows
    /// the list beside.
    @MainActor
    func testTheEdgeSwipeBeforeThePauseStoresThenLeaves() throws {
        let app = try launchAndOpen(autosavePause: "600")
        try XCTSkipUnless(app.isCompactWidth, "Only a narrow window has the edge swipe")
        let field = app.textInput("editor.field.title")
        field.tap()
        field.append(" Lead")
        XCTAssertTrue(app.staticTexts["editor.status"].waitUntil(reads: "Unsaved changes"), "The text waits for the pause")

        app.swipeBackFromTheLeftEdge()

        XCTAssertTrue(app.listRow(titled: "\(title) Lead").waitForExistence(timeout: 30), "The list shows the typed title")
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
            XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Delete “")).firstMatch.exists,
                           "No dialog asks")
        }
        XCTAssertTrue(control.exists, "The control stays")
        XCTAssertEqual(state(of: control), before, "Nothing changed")
        XCTAssertTrue(app.textFields.matching(NSPredicate(format: "value == %@", kept)).firstMatch.exists, "\(kept) stays")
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
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Delete “")).firstMatch.exists,
                       "Nothing is asked")
        XCTAssertEqual(state(of: control), before, "The control is unchanged")
        XCTAssertFalse(app.buttons["Not set"].exists, "No menu opened")
        XCTAssertTrue(app.textFields.matching(NSPredicate(format: "value == %@", kept)).firstMatch.exists, "\(kept) stays")
    }

    // MARK: Touching a row

    /// A tap anywhere on the field of a skill that is already in the list puts the cursor in it: on its label, above its
    /// text, on its text, and below it. Each tap is made with the keyboard away, so that it is the tap that focuses.
    /// Taps beside a level, and a swipe that starts on a level or on a study's description, delete and change nothing.
    /// The swipe opens the row to Delete; a study and a language open on a page on a narrow screen, where a row has no
    /// swipe actions to open.
    @MainActor
    func testTouchingAnExistingRow() throws {
        let app = try launchAndOpen(holding: [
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

        let welding = skill("Welding", in: app)
        // Two skills have a level each: the one beside Welding
        let level = app.openForm.cells.containing(NSPredicate(format: "value == %@", "Welding"))
            .buttons.matching(identifier: menus["skills"] ?? "").firstMatch
        XCTContext.runActivity(named: "A skill and its level") { _ in
            app.scrollForm(until: welding, named: "The skill Welding")
            for (place, offset) in [
                ("its upper part", 0.1), ("above its text", 0.3), ("its middle", 0.5), ("its lower part", 0.9),
            ] {
                assertATap(
                    at: CGVector(dx: 0.5, dy: offset), of: welding, startsTyping: "\(place) of the skill", in: app)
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

    // MARK: Return

    /// Return in a field of a row ends the entry at the largest text size, where the field wraps: it lets go of the
    /// focus, the keyboard closes and no line and no row is added. The normal size is in
    /// `testSkillsAddedOneAfterAnother`.
    @MainActor
    func testReturnEndsTheEntryOfARowFieldAtTheLargestTextSize() throws {
        let app = try launchAndOpen(largestText: true)
        addRow(to: "experiences", in: app)

        app.typeText("Welding\n")

        let role = app.textInput("editor.field.experienceRole")
        XCTAssertTrue(role.waitUntilUnfocused(), "Return ends the entry of the field")
        XCTAssertTrue(app.keyboards.firstMatch.waitUntilGone(), "Return closes the keyboard")
        XCTAssertTrue(role.waitUntil(holds: "Welding"), "Return adds no line to the field")
        XCTAssertEqual(app.textFields.matching(identifier: "editor.field.experienceRole").count
                       + app.textViews.matching(identifier: "editor.field.experienceRole").count,
                    1, "Return adds no row")
    }

    // MARK: Choosing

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
}
