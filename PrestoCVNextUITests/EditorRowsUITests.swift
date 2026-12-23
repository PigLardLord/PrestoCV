import XCTest

/// The rows of the open CV's sections. A row the person adds comes into view with the cursor in its first field. A row
/// with something in it goes only once the person confirms, in a dialog that names it; a blank row goes at once. Delete is
/// behind a swipe, behind the minus edit mode shows on every row, in the row's context menu and among its VoiceOver
/// actions. Reorder, in the menu of the bar, turns edit mode on once a section has a row. The level of a language is a
/// menu, and every field stays tall enough to tap at the largest text size. On a narrow screen a new job, study,
/// language, certification or profile opens on a page of its own, and its row in the form names what was typed. Skills
/// and interests are chips (#697): a new one opens its sheet with the cursor in its name, and shows as a chip once the
/// sheet closes; the chips themselves are in `EditorChipsUITests`.
final class EditorRowsUITests: RuntimeIssueFailingTestCase {

    private let identity = "8D3A8E3A-3DAE-4E3D-9F77-3B5D4EAD9C03"
    private let title = "Site Foreman"

    /// Each section with the first field of a new row, the label VoiceOver reads for it, and a text to type in it.
    private let sections: [(name: String, first: String, label: String, text: String)] = [
        ("experiences", "editor.field.experienceRole", "Role", "Foreman"),
        ("education", "editor.field.educationDegree", "Degree", "Surveying"),
        ("skills", "editor.field.skillName", "Name", "Welding"),
        ("languages", "editor.field.language", "Language", "German"),
        ("certifications", "editor.field.certificationName", "Certification", "Rigging"),
        ("profiles", "editor.field.profilePlatform", "Platform", "Mastodon"),
        ("interests", "editor.field.interest", "Name", "Cycling"),
    ]

    /// The menu of a row of the section, where it has one: a skill's level is in the sheet of its chip.
    private let menus = ["skills": "editor.field.skillLevel", "languages": "editor.field.languageProficiency"]

    /// The identifier of a chip of each section whose rows are chips, and of its row in edit mode (#697).
    private let chips = ["skills": "editor.chip.skill", "interests": "editor.chip.interest"]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Launching

    /// A store folder of its own with one CV whose sections are empty, in English, opened. `autosavePause`, in whole
    /// seconds, replaces the pause after typing before the text is stored.
    @MainActor
    private func launchAndOpen(largestText: Bool = false, autosavePause: String? = nil) throws -> XCUIApplication {
        let app = XCUIApplication()
        // The store reads a CV from the file named by its identity; the fixture takes a JSON map from file name to
        // content, in base 64
        let cv = """
        {"schemaVersion":1,"id":"\(identity)","revision":1,
         "createdAt":"2026-01-01T00:00:00Z","updatedAt":"2026-01-02T00:00:00Z","title":"\(title)",
         "personal":{"fullName":"Dario Venn","professionalTitle":"","location":"","summary":""},
         "experiences":[],"education":[],"skills":[],"languages":[],"certifications":[],"profiles":[],"interests":[]}
        """
        let seed = try JSONEncoder().encode(["\(identity).cv.json": cv]).base64EncodedString()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
            "-PrestoCVNextSeed", seed,
        ]
        if largestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launchArguments += autosavePause.map { ["-PrestoCVNextAutosavePause", $0] } ?? []
        app.launch()
        let row = app.descendants(matching: .any).matching(identifier: "shell.row")
            .matching(NSPredicate(format: "label BEGINSWITH %@", title + ", ")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30), "The list shows \(title)")
        row.tap()
        XCTAssertTrue(app.textFields["editor.field.title"].waitForExistence(timeout: 30), "The form of \(title) opens")
        return app
    }

    // MARK: Rows

    /// Adds a row to the section from the CV's form, leaving the page of a row first where one is open, and waits for
    /// the keyboard of its first field. On a narrow screen the new row's page opens.
    @MainActor
    private func addRow(to section: String, in app: XCUIApplication) {
        if app.entryPage.exists { app.leaveEntryPage() }
        let add = app.buttons["editor.add.\(section)"]
        app.scrollForm(until: add, named: "The add button of \(section)")
        add.tap()
        if app.opensOnAPage(section) {
            XCTAssertTrue(app.entryPage.waitForExistence(timeout: 30), "A new row of \(section) opens its page")
        }
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 30), "A new row of \(section) takes the keyboard")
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

    /// Adds a row, types in its first field, and puts the keyboard away; the sheet of a chip closes with its Done.
    @MainActor
    private func addRow(to section: String, typing text: String, in app: XCUIApplication) {
        addRow(to: section, in: app)
        app.typeText(text)
        endEntry(of: section, in: app)
    }

    /// Puts the keyboard away, or, for a chip, closes its sheet with its Done.
    @MainActor
    private func endEntry(of section: String, in app: XCUIApplication) {
        guard chips[section] != nil else { return putKeyboardAway(in: app) }
        app.buttons["editor.chip.done"].tap()
        XCTAssertTrue(app.buttons["editor.chip.done"].waitUntilGone(), "Done closes the sheet of the chip")
    }

    /// The chip of the section that names `name` (#697); in edit mode, its row, whose label holds more than the name
    /// while the row is open to its Delete. No name of these tests holds another.
    @MainActor
    private func chip(_ name: String, of section: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: chips[section] ?? "")
            .matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
    }

    @MainActor
    private func putKeyboardAway(in app: XCUIApplication) {
        app.buttons["keyboard.done"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitUntilGone(), "Done puts the keyboard away")
    }

    /// The Delete of the dialog: the swipe's own Delete, closed once tapped, may stay in the tree.
    @MainActor
    private func confirmDelete(in app: XCUIApplication) {
        let delete = app.buttons.matching(NSPredicate(format: "label == %@", "Delete")).allElementsBoundByIndex
            .last { $0.canBeTapped(in: app) }
        XCTAssertNotNil(delete, "The dialog offers Delete")
        delete?.tap()
    }

    // MARK: Adding

    /// Each section adds a row whose first field takes the cursor: what the person types lands there. VoiceOver reads
    /// the field by its label. A new study shows its description and a new certification its year, which is empty. Where
    /// the row opened on a page, back shows it in the form under what was typed.
    @MainActor
    func testAddRowFocusesItsFirstField() throws {
        let app = try launchAndOpen()

        for section in sections {
            addRow(to: section.name, in: app)
            app.typeText(section.text)
            let first = app.textFields[section.first]
            XCTAssertTrue(first.waitUntil(holds: section.text), "The new row of \(section.name) has the cursor")
            XCTAssertEqual(first.label, section.label, section.first)
            endEntry(of: section.name, in: app)
            // Checked while the new row is in view: the form loads only the rows on screen
            switch section.name {
            case "education":
                let description = app.textViews["editor.field.educationDescription"]
                XCTAssertTrue(description.exists, "A new study shows its description")
            case "certifications":
                let year = app.textFields["editor.field.certificationIssued"]
                XCTAssertTrue(year.exists, "A new certification shows its year")
                // XCUITest gives an empty field's grey prompt as its value
                XCTAssertEqual(year.placeholderValue, "Year", "An empty year shows its prompt")
                XCTAssertEqual(year.value as? String, year.placeholderValue, "An empty year is empty, never 0")
            case "skills", "interests":
                let shown = chip(section.text, of: section.name, in: app)
                XCTAssertTrue(shown.waitForExistence(timeout: 30), "The new \(section.name) shows as a chip")
            default: break
            }
            leavePage(of: section.name, naming: section.text, in: app)
        }
    }

    /// Skills added one after another: each opens its sheet with the cursor in its name, in view, and stays as a chip
    /// once the sheet closes. Skills stay in the form on every screen.
    @MainActor
    func testAddedRowsOfALongSectionComeIntoView() throws {
        let app = try launchAndOpen()

        for number in 1...4 {
            addRow(to: "skills", in: app)
            let text = "Welding \(number)"
            app.typeText(text)
            let skill = app.textFields.matching(identifier: "editor.field.skillName")
                .matching(NSPredicate(format: "value == %@", text)).firstMatch
            XCTAssertTrue(skill.waitForExistence(timeout: 30), "Skill \(number) has the cursor")
            let inView = expectation(for: NSPredicate(format: "hittable == true"), evaluatedWith: skill)
            XCTAssertEqual(XCTWaiter().wait(for: [inView], timeout: 30), .completed, "Skill \(number) is in view")
            endEntry(of: "skills", in: app)
            XCTAssertTrue(chip(text, of: "skills", in: app).waitForExistence(timeout: 30), "Skill \(number) is a chip")
        }
    }

    // MARK: Removing

    /// The Delete of a chip's sheet: a chip with text goes only once the person confirms, in a dialog that names it,
    /// and the sheet closes with it. Cancel keeps it.
    @MainActor
    func testRemoveAsksAndNamesTheRow() throws {
        let app = try launchAndOpen()
        addRow(to: "skills", typing: "Welding", in: app)
        let skill = chip("Welding", of: "skills", in: app)
        let question = app.staticTexts["Delete “Welding”?"]

        skill.tap()
        app.buttons["editor.chip.delete"].tap()
        XCTAssertTrue(question.waitForExistence(timeout: 30), "The dialog names the chip")
        XCTAssertTrue(app.staticTexts["This cannot be undone."].exists)
        app.cancelDialog(showing: question)
        XCTAssertTrue(app.textFields["editor.field.skillName"].waitUntil(holds: "Welding"), "Cancel keeps the chip")

        app.buttons["editor.chip.delete"].tap()
        XCTAssertTrue(question.waitForExistence(timeout: 30))
        confirmDelete(in: app)
        XCTAssertTrue(app.buttons["editor.chip.done"].waitUntilGone(), "The sheet closes with the chip")
        XCTAssertTrue(skill.waitUntilGone(), "The chip goes once the person confirms")
    }

    /// A chip with nothing in it goes at once: there is nothing to lose, so no dialog asks.
    @MainActor
    func testBlankRowGoesAtOnce() throws {
        let app = try launchAndOpen()
        addRow(to: "interests", in: app)
        let interests = app.descendants(matching: .any).matching(identifier: "editor.chip.interest")

        app.buttons["editor.chip.delete"].tap()

        XCTAssertTrue(app.buttons["editor.chip.done"].waitUntilGone(), "The sheet closes")
        XCTAssertEqual(interests.count, 0, "The blank chip goes")
        XCTAssertFalse(app.staticTexts["Delete “Unnamed interest”?"].exists, "No dialog asks")
    }

    /// VoiceOver's action "Delete <name>" is the context menu's button, which a UI test can reach: XCUITest has no call
    /// for a custom action. A skill stays in the form on every screen; the menu of a row on a page is in
    /// `EntryPageUITests`.
    @MainActor
    func testRowDeleteByAccessibilityAction() throws {
        let app = try launchAndOpen()
        addRow(to: "skills", typing: "Welding", in: app)
        let skill = chip("Welding", of: "skills", in: app)

        skill.press(forDuration: 1.2)
        let delete = app.buttons["Delete Welding"]
        XCTAssertTrue(delete.waitForExistence(timeout: 30), "The menu names the chip")
        delete.tap()

        XCTAssertTrue(app.staticTexts["Delete “Welding”?"].waitForExistence(timeout: 30))
        confirmDelete(in: app)
        XCTAssertTrue(skill.waitUntilGone(), "The chip goes once the person confirms")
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

    /// The swipe from the left edge leaves like Back, once the text is stored; a wide window shows the list beside.
    @MainActor
    func testTheEdgeSwipeLeavesLikeBack() throws {
        let app = try launchAndOpen()
        try XCTSkipUnless(app.isCompactWidth, "Only a narrow window has the edge swipe")
        let field = app.textInput("editor.field.title")
        field.tap()
        field.append(" Lead")
        XCTAssertTrue(app.staticTexts["editor.status"].waitUntil(reads: "Saved on this device"), "The text is stored")
        putKeyboardAway(in: app)

        app.swipeBackFromTheLeftEdge()

        XCTAssertTrue(app.listRow(titled: "\(title) Lead").waitForExistence(timeout: 30), "The edge swipe leaves to the list")
    }

    /// The swipe from the edge before the pause that stores the text stores it first, then leaves. The pause is ten
    /// minutes here, so the title the list shows can only come from a write that leaving starts: the shell's store of
    /// the editor it lets go, or the list's store of the editors still alive before it reads.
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

    // MARK: Describing

    /// The description of a study takes text, loses it letter by letter, and takes new text.
    @MainActor
    func testEducationDescriptionCanBeTypedClearedAndTypedAgain() throws {
        let app = try launchAndOpen()
        addRow(to: "education", in: app)
        // The new row holds the keyboard, which covers the lower part of the page where the scroll's drag starts
        putKeyboardAway(in: app)
        let description = app.textViews["editor.field.educationDescription"]
        app.scrollForm(until: description, named: "The description of a study")
        description.tap()

        app.typeText("Thesis on triage")
        XCTAssertTrue(description.waitUntil(holds: "Thesis on triage"), "The description takes the text")
        app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "Thesis on triage".count))
        XCTAssertTrue(description.waitUntil(holds: ""), "The description empties")
        app.typeText("Second thought")
        XCTAssertTrue(description.waitUntil(holds: "Second thought"), "The description takes new text")
    }

    // MARK: Removing more

    /// The control of a section's row in the form: the row that opens a page where the section opens on one, the first
    /// field where it stays in place.
    @MainActor
    private func control(of section: String, in app: XCUIApplication) -> XCUIElement {
        if app.opensOnAPage(section) { return app.buttons["editor.entry.\(section)"] }
        if let chip = chips[section] { return app.descendants(matching: .any).matching(identifier: chip).firstMatch }
        let first = sections.first { $0.name == section }?.first ?? ""
        return app.textFields[first]
    }

    /// Adds a row of the section with this text, goes back to the form, and swipes the row to Delete.
    @MainActor
    private func swipeToDelete(_ section: String, typing text: String, in app: XCUIApplication) -> XCUIElement {
        addRow(to: section, typing: text, in: app)
        if app.entryPage.exists { app.leaveEntryPage() }
        let row = control(of: section, in: app)
        app.scrollForm(until: row, named: "The row of \(section)", forward: false)
        row.swipeLeft()
        app.buttons["Delete"].tap()
        return row
    }

    @MainActor
    private func assertDeletedAfterTheQuestion(_ section: String, typing text: String) throws {
        let app = try launchAndOpen()
        let row = swipeToDelete(section, typing: text, in: app)
        let question = app.staticTexts["Delete “\(text)”?"]
        XCTAssertTrue(question.waitForExistence(timeout: 30), "The dialog names the row")
        XCTAssertTrue(row.exists, "The row stays until the person confirms")

        confirmDelete(in: app)

        XCTAssertTrue(row.waitUntilGone(), "The row goes once the person confirms")
    }

    @MainActor
    func testAnEducationIsDeletedAfterTheQuestion() throws {
        try assertDeletedAfterTheQuestion("education", typing: "Surveying")
    }

    @MainActor
    func testACertificationIsDeletedAfterTheQuestion() throws {
        try assertDeletedAfterTheQuestion("certifications", typing: "Rigging")
    }

    @MainActor
    func testASocialLinkIsDeletedAfterTheQuestion() throws {
        try assertDeletedAfterTheQuestion("profiles", typing: "Mastodon")
    }

    /// A certification with nothing in it goes at once: no dialog asks.
    @MainActor
    func testABlankCertificationIsDeletedAtOnce() throws {
        let app = try launchAndOpen()
        addRow(to: "certifications", in: app)
        putKeyboardAway(in: app)
        if app.entryPage.exists { app.leaveEntryPage() }
        let row = control(of: "certifications", in: app)
        app.scrollForm(until: row, named: "The row of certifications", forward: false)

        row.swipeLeft()
        app.buttons["Delete"].tap()

        XCTAssertTrue(row.waitUntilGone(), "The blank row goes")
        XCTAssertFalse(app.staticTexts["Delete “Unnamed certification”?"].exists, "No dialog asks")
    }

    // MARK: Removing in edit mode

    /// A store folder of its own with one CV holding these sections (`XCUIApplication.storedCV`), in English, opened.
    @MainActor
    private func launchAndOpen(holding sections: [String: String]) throws -> XCUIApplication {
        let cv = XCUIApplication.storedCV(identity: identity, title: title, sections: sections)
        let app = try XCUIApplication.seeded([(identity, cv)])
        app.launch()
        app.openCV(titled: title)
        return app
    }


    /// Taps the minus of a row, then the Delete it opens at the end of the row, as a swipe does. A Delete opened before
    /// and closed since may stay in the tree: the one tapped is the one a tap reaches.
    @MainActor
    private func delete(byTheMinus minus: XCUIElement, named name: String, in app: XCUIApplication) {
        app.scrollForm(until: minus, named: "The minus of \(name)")
        minus.tap()
        let deletes = app.buttons.matching(NSPredicate(format: "label == %@", "Delete"))
        let opened = NSPredicate { _, _ in deletes.allElementsBoundByIndex.contains { $0.canBeTapped(in: app) } }
        XCTAssertEqual(XCTWaiter().wait(for: [expectation(for: opened, evaluatedWith: app)], timeout: 30), .completed,
                       "The minus of \(name) opens the row to its Delete")
        deletes.allElementsBoundByIndex.last { $0.canBeTapped(in: app) }?.tap()
    }

    /// The skill that reads `name`: its chip, or its row in edit mode.
    @MainActor
    private func skill(_ name: String, in app: XCUIApplication) -> XCUIElement {
        chip(name, of: "skills", in: app)
    }

    /// In edit mode every row of every section shows the minus that deletes it: in place, or on the line that opens its
    /// page.
    @MainActor
    func testEditShowsTheMinusOnTheRowsOfEverySection() throws {
        let app = try launchAndOpen(holding: [
            "experiences": #"[{"role":"Foreman","company":"Venn Build","location":"","description":"","current":false}]"#,
            "education": #"[{"degree":"Surveying","school":"North College","description":"","current":false}]"#,
            "skills": #"[{"name":"Welding"}]"#,
            "languages": #"[{"language":"German","proficiency":"b2"}]"#,
            "certifications": #"[{"name":"Rigging","issuer":"Crane Board","description":""}]"#,
            "profiles": #"[{"platform":"Mastodon","link":"https://example.com/portfolio/dario-venn"}]"#,
            "interests": #"["Cycling"]"#,
        ])
        app.startReordering()

        // In the order of the form, since a form builds only the rows near the screen
        for section in sections {
            let row = app.opensOnAPage(section.name) ? "editor.entry.\(section.name)" : chips[section.name] ?? section.first
            let minus = app.deleteControl(ofRow: row, holding: section.text)
            app.scrollForm(until: minus, named: "The minus of \(section.text) in \(section.name)")
        }
    }

    /// The minus of a skill with text opens its Delete, which asks first in a dialog that names the skill, while the
    /// skill stays. Cancel keeps it; Delete takes it, and only it.
    @MainActor
    func testTheMinusAsksAndNamesTheRow() throws {
        let app = try launchAndOpen(holding: ["skills": #"[{"name":"Welding"},{"name":"Rigging"}]"#])
        app.startReordering()
        let welding = app.deleteControl(ofRow: "editor.chip.skill", holding: "Welding")
        let question = app.staticTexts["Delete “Welding”?"]

        delete(byTheMinus: welding, named: "Welding", in: app)
        XCTAssertTrue(question.waitForExistence(timeout: 30), "The dialog names the row")
        XCTAssertTrue(skill("Welding", in: app).exists, "The row stays until the person confirms")
        app.cancelDialog(showing: question)
        XCTAssertTrue(skill("Welding", in: app).exists, "Cancel keeps the row")

        delete(byTheMinus: welding, named: "Welding", in: app)
        XCTAssertTrue(question.waitForExistence(timeout: 30))
        confirmDelete(in: app)
        XCTAssertTrue(skill("Welding", in: app).waitUntilGone(), "The row goes once the person confirms")
        XCTAssertTrue(skill("Rigging", in: app).exists, "The other skill stays")
    }

    /// A CV whose only row is one interest has Reorder on; the minus of that row deletes it, and it shows no handle,
    /// since one row has nowhere to move.
    @MainActor
    func testTheMinusDeletesALoneRow() throws {
        let app = try launchAndOpen(holding: ["interests": #"["Cycling"]"#])
        app.startReordering()
        let cycling = app.deleteControl(ofRow: "editor.chip.interest", holding: "Cycling")
        app.scrollForm(until: cycling, named: "The minus of Cycling")
        XCTAssertFalse(app.reorderHandles.firstMatch.exists, "A lone row shows no handle")

        delete(byTheMinus: cycling, named: "Cycling", in: app)
        XCTAssertTrue(app.staticTexts["Delete “Cycling”?"].waitForExistence(timeout: 30), "The dialog names the row")
        confirmDelete(in: app)
        XCTAssertTrue(cycling.waitUntilGone(), "The lone row goes")
    }

    /// A blank row goes from its minus at once: there is nothing to lose, so no dialog asks. A blank chip goes when its
    /// sheet closes, so the blank row is a certification's.
    @MainActor
    func testTheMinusDeletesABlankRowAtOnce() throws {
        let app = try launchAndOpen()
        addRow(to: "certifications", in: app)
        putKeyboardAway(in: app)
        if app.entryPage.exists { app.leaveEntryPage() }
        app.startReordering()
        let row = app.opensOnAPage("certifications") ? "editor.entry.certifications" : "editor.field.certificationName"
        let blank = app.deleteControl(ofRow: row)

        delete(byTheMinus: blank, named: "the blank certification", in: app)

        XCTAssertTrue(blank.waitUntilGone(), "The blank row goes")
        XCTAssertFalse(app.staticTexts["Delete “Unnamed certification”?"].waitForExistence(timeout: 2), "No dialog asks")
    }

    // MARK: Swiping and tapping beside

    /// Adds a row of the section with this text, leaves it open (on a narrow screen its page), and returns the app with
    /// the row's menu.
    @MainActor
    private func launchWithARowOf(_ section: String, typing text: String) throws -> (XCUIApplication, XCUIElement) {
        let app = try launchAndOpen()
        addRow(to: section, typing: text, in: app)
        let menu = app.buttons.matching(identifier: menus[section] ?? "").firstMatch
        app.scrollForm(until: menu, named: "The menu of \(section)")
        return (app, menu)
    }

    /// The words that name where the control stands: a menu reads its choice, a text view its text.
    @MainActor
    private func state(of element: XCUIElement) -> String {
        "\(element.label)|\(element.value as? String ?? "")"
    }

    /// Taps next to the control, at the corners of its frame, and checks that no row went and no dialog asked.
    @MainActor
    private func assertTapsBesideDeleteNothing(_ control: XCUIElement, in app: XCUIApplication, kept: String) {
        let before = state(of: control)
        for offset in [(0.97, 0.85), (0.6, 0.85), (0.03, 0.85), (0.97, 0.15)] {
            control.coordinate(withNormalizedOffset: CGVector(dx: offset.0, dy: offset.1)).tap()
            if app.buttons["Not set"].exists { app.buttons["Not set"].tap() }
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

    @MainActor
    func testATapBesideTheLanguagePickerDeletesNothing() throws {
        let (app, picker) = try launchWithARowOf("languages", typing: "German")
        assertTapsBesideDeleteNothing(picker, in: app, kept: "German")
    }

    /// A language opens on a page on a narrow screen, where a row has no swipe actions to open.
    @MainActor
    func testASwipeFromTheLanguagePickerOpensTheRowAndChangesNothing() throws {
        let (app, picker) = try launchWithARowOf("languages", typing: "German")
        assertSwipeFromOpensTheRowAndChangesNothing(
            picker, in: app, kept: "German", opensActions: !app.opensOnAPage("languages"))
    }

    /// A study's description is a page's field on a narrow screen, where a row has no swipe actions to open.
    @MainActor
    func testASwipeFromTheDescriptionOpensTheRowAndChangesNothing() throws {
        let app = try launchAndOpen()
        addRow(to: "education", typing: "Surveying", in: app)
        let description = app.textViews["editor.field.educationDescription"]
        app.scrollForm(until: description, named: "The description of a study")
        description.tap()
        app.typeText("Thesis on triage")
        putKeyboardAway(in: app)

        assertSwipeFromOpensTheRowAndChangesNothing(
            description, in: app, kept: "Surveying", opensActions: !app.opensOnAPage("education"))
    }

    // MARK: Tapping a chip

    /// A tap anywhere on a chip opens its sheet (#656): at its ends, in its middle, and above and under its capsule,
    /// where its tap target reaches. The sheet shows the chip's name.
    @MainActor
    func testATapAnywhereOnAnExistingSkillStartsTyping() throws {
        let app = try launchAndOpen(holding: ["skills": #"[{"name":"Welding"},{"name":"Rigging"}]"#])
        let welding = skill("Welding", in: app)
        app.scrollForm(until: welding, named: "The skill Welding")
        let frame = welding.frame

        for (place, dx, dy) in [("its start", 0.08, 0.5), ("its middle", 0.5, 0.5), ("its end", 0.92, 0.5),
                                ("above its capsule", 0.5, 0.06), ("under its capsule", 0.5, 0.94)] {
            welding.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: dy)).tap()
            let name = app.textFields["editor.field.skillName"]
            XCTAssertTrue(name.waitUntil(holds: "Welding"), "A tap on \(place) of the chip (frame \(frame)) opens its sheet")
            endEntry(of: "skills", in: app)
        }
    }

    // MARK: Neighbours

    /// Deleting the middle of three chips keeps the others, in their order.
    @MainActor
    func testDeletingARowKeepsItsNeighboursAndTheNextRowComesUpClosed() throws {
        let app = try launchAndOpen()
        for name in ["Welding", "Rigging", "Surveying"] { addRow(to: "skills", typing: name, in: app) }
        skill("Rigging", in: app).press(forDuration: 1.2)
        let delete = app.buttons["Delete Rigging"]
        XCTAssertTrue(delete.waitForExistence(timeout: 30), "The menu names the chip")
        delete.tap()
        XCTAssertTrue(app.staticTexts["Delete “Rigging”?"].waitForExistence(timeout: 30))

        confirmDelete(in: app)

        XCTAssertTrue(skill("Rigging", in: app).waitUntilGone(), "The chip goes")
        let left = app.buttons.matching(identifier: "editor.chip.skill").allElementsBoundByIndex.map(\.label)
        XCTAssertEqual(left, ["Welding", "Surveying"], "The others stay, in their order")
    }

    // MARK: Return

    /// Return in the name of a chip ends the entry: the sheet closes with the keyboard, the chip reads the name with no
    /// line added, and no other chip comes, at the normal and the largest size.
    @MainActor
    private func assertReturnEndsTheEntry(largestText: Bool) throws {
        let app = try launchAndOpen(largestText: largestText)
        addRow(to: "skills", in: app)

        app.typeText("Welding\n")

        XCTAssertTrue(app.buttons["editor.chip.done"].waitUntilGone(), "Return closes the sheet")
        XCTAssertTrue(app.keyboards.firstMatch.waitUntilGone(), "Return closes the keyboard")
        XCTAssertTrue(skill("Welding", in: app).waitForExistence(timeout: 30), "Return adds no line to the name")
        XCTAssertEqual(app.buttons.matching(identifier: "editor.chip.skill").count, 1, "Return adds no chip")
    }

    @MainActor
    func testReturnEndsTheEntryOfARowFieldInsteadOfAddingALine() throws {
        try assertReturnEndsTheEntry(largestText: false)
    }

    @MainActor
    func testReturnEndsTheEntryOfARowFieldAtTheLargestTextSize() throws {
        try assertReturnEndsTheEntry(largestText: true)
    }

    // MARK: Choosing

    /// The level of a skill and of a language are menus of words: "3 of 5" in the sheet of the skill's chip, whose chip
    /// then reads it, and the levels of the European framework.
    @MainActor
    func testLevelAndProficiencyPickers() throws {
        let app = try launchAndOpen()
        addRow(to: "skills", in: app)
        app.typeText("Welding")
        choose("3 of 5", in: "skills", label: "Level", app)
        endEntry(of: "skills", in: app)
        let welding = skill("Welding", in: app)
        XCTAssertTrue(welding.waitForExistence(timeout: 30), "The skill is a chip")
        XCTAssertEqual(welding.value as? String, "Level 3 of 5", "VoiceOver reads the level of the chip")
        addRow(to: "languages", typing: "German", in: app)
        choose("B2 – Upper intermediate", in: "languages", label: "Proficiency", app)
    }

    /// Opens the menu of the section's row, checks that it offers no level too, picks `choice`, and checks that the menu
    /// shows it.
    @MainActor
    private func choose(_ choice: String, in section: String, label: String, _ app: XCUIApplication) {
        let menu = app.buttons.matching(identifier: menus[section] ?? "").firstMatch
        // The level of a skill is in the sheet of its chip, over the form: the form's scroll does not reach it
        if chips[section] == nil { app.scrollForm(until: menu, named: "The menu \(label)") }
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

    // MARK: Accessibility

    /// The row that adds an entry is as wide as its words, after a green plus (#696; `TappableRowTests` measures its
    /// width): the form's row around it is at least as tall as the smallest tap target, and a tap at its far end, past
    /// the words, adds the entry.
    @MainActor
    func testTheAddRowTakesATapAnywhereOnItsRow() throws {
        let app = try launchAndOpen()
        let add = app.buttons["editor.add.experiences"]
        app.scrollForm(until: add, named: "The add row of the experiences")
        let holdsTheAddRow = NSPredicate(format: "identifier == %@", "editor.add.experiences")
        let row = app.openForm.cells.containing(holdsTheAddRow).firstMatch
        XCTAssertTrue(row.exists, "The add row stands in a row of the form")
        // A frame comes as a float: 44 points read 43.99…
        XCTAssertGreaterThan(row.frame.height, 43.99, "The add row is tall enough to tap: \(row.frame)")

        row.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 30), "A tap past the words adds a job")
    }

    /// With no skill yet, the chip that adds one is alone in its row, which reads as one button as wide as the row
    /// (#697): the point assistive technologies tap is still on the chip, so an activation opens the sheet.
    @MainActor
    func testALoneAddChipIsActivatedWhereItIsDrawn() throws {
        let app = try launchAndOpen()
        let add = app.buttons["editor.add.skills"]
        app.scrollForm(until: add, named: "The chip that adds a skill")
        add.tap()
        XCTAssertTrue(app.buttons["editor.chip.done"].waitForExistence(timeout: 30), "The sheet of the new skill opens")
    }

    /// At the largest text size the first field of each new row, its menu and its section's add button can be reached,
    /// and are at least as tall as the smallest tap target; so is the row in the form, where the new row opened on a
    /// page.
    @MainActor
    func testRowsAtTheLargestTextSize() throws {
        let app = try launchAndOpen(largestText: true)

        for section in sections {
            addRow(to: section.name, in: app)
            if let chip = chips[section.name] {
                // The sheet of a chip opens at full height at these sizes, with its name and its level in view
                app.typeText(section.text)
                var fields = [app.textInput(section.first)]
                if let menu = menus[section.name] { fields.append(app.buttons.matching(identifier: menu).firstMatch) }
                for field in fields {
                    XCTAssertGreaterThan(field.frame.height, 43.99, "\(field.identifier) is tall enough to tap")
                }
                endEntry(of: section.name, in: app)
                checkTall([(chip, self.chip(section.text, of: section.name, in: app)),
                           ("editor.add.\(section.name)", app.buttons["editor.add.\(section.name)"])], in: app)
                continue
            }
            putKeyboardAway(in: app)
            // In the order of the form or the page, since the form only scrolls on
            var targets = [(section.first, app.textFields[section.first])]
            if let menu = menus[section.name] {
                targets.append((menu, app.buttons.matching(identifier: menu).firstMatch))
            }
            checkTall(targets, in: app)
            targets = []
            if app.entryPage.exists {
                app.leaveEntryPage()
                let row = "editor.entry.\(section.name)"
                app.scrollForm(until: app.buttons[row], named: row, forward: false)
                targets.append((row, app.buttons[row]))
            }
            targets.append(("editor.add.\(section.name)", app.buttons["editor.add.\(section.name)"]))
            checkTall(targets, in: app)
        }
    }

    /// Scrolls to each target in turn and checks that it is at least as tall as the smallest tap target.
    @MainActor
    private func checkTall(_ targets: [(String, XCUIElement)], in app: XCUIApplication) {
        for (name, target) in targets {
            app.scrollForm(until: target, named: name)
            // A frame comes as a float: 44 points read 43.99…
            XCTAssertGreaterThan(target.frame.height, 43.99, "\(name) is tall enough to tap")
        }
    }
}
