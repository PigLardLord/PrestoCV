import XCTest

/// The page of a row on a narrow screen. Back from a job's page shows it in the form as a line that names it. The page
/// deletes its row once the person confirms, and closes. A language's line shows its level, and its context menu names
/// it. The menu of the back button goes from a page straight to the list, and a CV tapped right after it opens and
/// stays open. The edge swipe goes back from a page as Back does, and the CV stays open. On a wide screen the rows stay
/// in the form, so these tests are skipped there. Back twice, from a row's page or from the page of the personal
/// details, shows the list (#696). The page's title, its save status, the cursor of a new row and Cancel
/// at the question are in `EditorRowsTests`, the section's hint is in `EditorFormTests`, the order of its rows in
/// `MoveRowTests`.
final class EntryPageUITests: RuntimeIssueFailingTestCase {

    private let identity = "3F6B9D2A-7C41-4E8B-A5D0-6E2C8B1F9A47"
    private let title = "Crane Operator"
    private let otherIdentity = "8C2E4F71-9A3B-4D56-B1E0-2F7A6C9D3E85"
    private let otherTitle = "Site Surveyor"
    /// The job of the Crane Operator, as the store writes it.
    private let foreman = #"{"role":"Foreman","company":"Venn Build","location":"","description":"","#
        + #""start":{"year":2015},"end":{"year":2019},"current":false}"#

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Launching

    /// The Crane Operator with `sections`, in English, opened; with `another`, a second CV beside it. The app starts
    /// inside the CV; `fromTheList` starts it on the list and taps the row, as a person does. Skips the test unless the
    /// rows open on a page here.
    @MainActor
    private func launchAndOpen(
        sections: [String: String] = [:], withAnother another: Bool = false, fromTheList: Bool = false
    ) throws -> XCUIApplication {
        var cvs = [(identity, XCUIApplication.storedCV(identity: identity, title: title, sections: sections))]
        if another {
            cvs.append((otherIdentity, XCUIApplication.storedCV(identity: otherIdentity, title: otherTitle)))
        }
        let app = try XCUIApplication.seeded(cvs, startsInFirst: !fromTheList)
        app.launch()
        try XCTSkipUnless(app.opensOnAPage("experiences"), "A wide screen keeps the rows in the form")
        if fromTheList {
            app.openCV(titled: title)
        } else {
            app.waitForForm(of: title)
        }
        return app
    }

    // MARK: Rows

    /// Opens the page of the only row of `section` from the CV's form, above or below what the form shows.
    @MainActor
    private func openRow(of section: String, forward: Bool, in app: XCUIApplication) {
        let row = app.buttons["editor.entry.\(section)"]
        app.scrollForm(until: row, named: "The row of \(section)", forward: forward)
        row.tap()
        XCTAssertTrue(app.entryPage.waitForExistence(timeout: 30), "A tap on the row opens its page")
        let status = app.navigationBars.staticTexts["editor.status"].firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 30), "The save status stands under the page's title (#698)")
        XCTAssertFalse(app.entryPage.staticTexts["editor.status"].exists, "The form does not repeat it")
    }

    /// The Delete of the dialog: the page's own Delete button, or the menu's, may stay in the tree.
    @MainActor
    private func dialogDelete(in app: XCUIApplication) -> XCUIElement? {
        app.buttons.matching(NSPredicate(format: "label == %@", "Delete")).allElementsBoundByIndex
            .last { $0.canBeTapped(in: app) }
    }

    @MainActor
    private func confirmDelete(in app: XCUIApplication) {
        let delete = dialogDelete(in: app)
        XCTAssertNotNil(delete, "The dialog offers Delete")
        delete?.tap()
    }

    /// The points between `button` and the dialog that asks `question`, from its question to its Delete, above or below
    /// the button: a popover from the button stands right beside it, with its arrow on it.
    @MainActor
    private func gap(between button: XCUIElement, andTheDialogOf question: XCUIElement, in app: XCUIApplication)
        -> CGFloat? {
        guard let action = dialogDelete(in: app) else { return nil }
        let top = min(question.frame.minY, action.frame.minY)
        let bottom = max(question.frame.maxY, action.frame.maxY)
        return max(button.frame.minY - bottom, top - button.frame.maxY)
    }

    @MainActor
    private func waitUntilGone(_ element: XCUIElement) -> Bool {
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        return XCTWaiter().wait(for: [gone], timeout: 30) == .completed
    }

    @MainActor
    private func waitUntilHittable(_ element: XCUIElement) -> Bool {
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND hittable == true"),
                                              object: element)
        return XCTWaiter().wait(for: [shown], timeout: 30) == .completed
    }

    /// Whether `element` is still there after five seconds. After a pop to the root by the back button's menu, the list
    /// writes its selection nil about half a second after the page closed on iOS 27.0, and at once on iOS 26.5; five
    /// seconds leave such a late write the time to close what the person opened.
    @MainActor
    private func stays(_ element: XCUIElement) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter().wait(for: [gone], timeout: 5) == .timedOut
    }

    /// The CV's form, while a CV is open.
    @MainActor
    private func cvForm(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "shell.detail.opened").firstMatch
    }

    /// Goes from a row's page straight to the list, by the menu of the back button. A plain press ends as a tap, which
    /// goes back one step and closes the menu, so the press slides off the button to keep the menu open. The menu's
    /// item is told apart from the bar's own back button, which takes the title of the screen before it, here also
    /// "My CVs" once the page has gone.
    @MainActor
    private func backToTheList(in app: XCUIApplication) {
        let back = app.backButton
        back.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 1.2, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.6)))
        let list = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", "My CVs", "BackButton"))
            .firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 30), "The menu of the back button offers the list")
        XCTAssertTrue(app.entryPage.exists, "The menu opens over the page")
        list.tap()
    }

    /// Swipes from the left edge to the right, as the system's Back gesture does, halfway down the screen under the
    /// bar, with the keyboard down.
    @MainActor
    private func swipeBackFromTheLeftEdge(in app: XCUIApplication) {
        let bar = app.navigationBars.firstMatch
        let top = bar.exists && bar.isHittable ? bar.frame.maxY : app.frame.minY
        let y = (top + app.frame.maxY) / 2
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let start = origin.withOffset(CGVector(dx: 0, dy: y))
        let end = origin.withOffset(CGVector(dx: app.frame.width * XCUIApplication.edgeSwipeEnd, dy: y))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    // MARK: A job

    /// The menu of the back button goes from a job's page straight to the list, and the CV tapped right after it,
    /// another one or the same, opens and stays open: no late write of the list's selection closes it. The edge swipe
    /// goes back from the page to the CV's form, as Back does. The page's Delete asks beside its button and names what
    /// goes; the row goes once the person confirms, and the page closes.
    @MainActor
    func testAJobOnItsPage() throws {
        let app = try launchAndOpen(sections: ["experiences": "[\(foreman)]"], withAnother: true)
        let job = app.buttons["editor.entry.experiences"]
        let role = app.textFields["editor.field.experienceRole"]

        XCTContext.runActivity(named: "To the list, then another CV") { _ in
            openRow(of: "experiences", forward: true, in: app)
            backToTheList(in: app)
            openRightAway(otherTitle, in: app)
            app.backButton.tap()
        }

        XCTContext.runActivity(named: "The edge swipe") { _ in
            let row = app.listRow(titled: title)
            XCTAssertTrue(waitUntilHittable(row), "Back shows the list")
            row.tap()
            XCTAssertTrue(waitUntilHittable(app.editorCard), "The row opens \(title)")
            openRow(of: "experiences", forward: true, in: app)
            XCTAssertEqual(role.value as? String, "Foreman", "The page holds the job left by the menu")

            swipeBackFromTheLeftEdge(in: app)
            XCTAssertTrue(waitUntilGone(app.entryPage), "The swipe closes the page")
            let form = cvForm(in: app)
            XCTAssertTrue(form.exists, "The CV's form shows")
            XCTAssertTrue(stays(form), "The CV stays open")
            XCTAssertTrue(job.label.contains("Foreman"), "\(job.label) names the job")
        }

        XCTContext.runActivity(named: "To the list, then the same CV") { _ in
            openRow(of: "experiences", forward: false, in: app)
            backToTheList(in: app)
            XCTAssertTrue(waitUntilGone(cvForm(in: app)), "No CV is open")
            openRightAway(title, in: app)
        }

        try XCTContext.runActivity(named: "Delete") { _ in
            openRow(of: "experiences", forward: true, in: app)
            try deleteTheJob(in: app)
            XCTAssertTrue(waitUntilGone(job), "The row goes once the person confirms")
        }
    }

    /// Opens the CV titled `title` as soon as the list shows, and checks that it stays open.
    @MainActor
    private func openRightAway(_ title: String, in app: XCUIApplication) {
        let row = app.listRow(titled: title)
        XCTAssertTrue(waitUntilHittable(row), "The list shows \(title)")
        row.tap()

        let name = app.navigationBars.staticTexts[title].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 30), "The row opens \(title)")
        XCTAssertTrue(stays(name), "\(title) stays open")
        XCTAssertTrue(waitUntilHittable(app.editorCard), "The form of \(title) still shows")
        app.waitForForm(of: title)
    }

    /// Deletes the job from its open page.
    @MainActor
    private func deleteTheJob(in app: XCUIApplication) throws {
        let delete = app.buttons["editor.entry.delete"]
        app.scrollForm(until: delete, named: "The Delete of the page")
        XCTAssertEqual(delete.label, "Delete job")
        let question = app.staticTexts["Delete “Foreman”?"]
        delete.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 30), "The dialog names the job")
        // The dialog is a popover from the page's Delete, with no Cancel: it stands by the button
        let distance = try XCTUnwrap(gap(between: delete, andTheDialogOf: question, in: app), "It offers Delete")
        // Two tap heights at most: from the form, the popover stood half a screen away
        XCTAssertLessThan(distance, 2 * 44, "The dialog stands by the page's Delete")
        confirmDelete(in: app)
        XCTAssertTrue(waitUntilGone(app.entryPage), "The page closes once the row goes")
    }

    // MARK: The line of a row

    /// A language's line shows its level beside its name. Its context menu, which stands in for its VoiceOver actions,
    /// names it, offers no move for a single row, and deletes it once the person confirms.
    @MainActor
    func testLanguageLineShowsItsLevelAndItsMenu() throws {
        let app = try launchAndOpen(sections: ["languages": #"[{"language":"German","proficiency":"a2"}]"#])
        openRow(of: "languages", forward: true, in: app)
        XCTAssertTrue(app.navigationBars.staticTexts["Language"].waitForExistence(timeout: 30), "The bar says Language")
        let menu = app.buttons.matching(identifier: "editor.field.languageProficiency").firstMatch
        app.scrollForm(until: menu, named: "The menu Proficiency")
        menu.tap()
        let level = "B2 – Upper intermediate"
        XCTAssertTrue(app.buttons[level].waitForExistence(timeout: 30), "The menu offers \(level)")
        XCTAssertTrue(app.buttons["Not set"].exists, "The menu offers no level")
        app.buttons[level].tap()
        app.leaveEntryPage()

        let language = app.buttons["editor.entry.languages"]
        app.scrollForm(until: language, named: "The row of the language", forward: false)
        XCTAssertTrue(language.label.contains("German"), "\(language.label) names the language")
        XCTAssertTrue(language.label.contains(level), "\(language.label) shows the level")

        language.press(forDuration: 1.2)
        let remove = app.buttons["Delete German"]
        XCTAssertTrue(remove.waitForExistence(timeout: 30), "The menu names the row")
        XCTAssertFalse(app.buttons["Move German Up"].exists, "A single row cannot move")
        XCTAssertFalse(app.buttons["Move German Down"].exists, "A single row cannot move")
        remove.tap()
        XCTAssertTrue(app.staticTexts["Delete “German”?"].waitForExistence(timeout: 30), "The dialog names the row")
        confirmDelete(in: app)
        XCTAssertTrue(waitUntilGone(language), "The row goes once the person confirms")
        XCTAssertFalse(app.entryPage.exists, "Deleting from the form opens no page")
    }

    // MARK: Going back

    /// Back from a row's page shows the form, and one more Back shows the list: the form does not come up a second time.
    @MainActor
    func testBackTwiceFromAPageShowsTheList() throws {
        let app = try launchAndOpen(sections: ["experiences": "[\(foreman)]"], fromTheList: true)
        openRow(of: "experiences", forward: true, in: app)
        app.leaveEntryPage()
        backFromTheFormToTheList(in: app)
    }

    /// The same from the page of the personal details, which the card opens.
    @MainActor
    func testBackTwiceFromTheDetailsShowsTheList() throws {
        let app = try launchAndOpen(fromTheList: true)
        app.openDetails()
        app.leaveDetailsPage()
        backFromTheFormToTheList(in: app)
    }

    /// One tap of Back on the form shows the list. One tap only: the fault this guards against needed two.
    @MainActor
    private func backFromTheFormToTheList(in app: XCUIApplication) {
        XCTAssertTrue(app.editorCard.waitForExistence(timeout: 30), "The form of \(title) is under the page")
        app.backButton.tap()
        XCTAssertTrue(waitUntilGone(cvForm(in: app)), "One Back closes the form")
        XCTAssertTrue(app.listRow(titled: title).waitForExistence(timeout: 30), "The list shows \(title)")
        XCTAssertTrue(app.buttons["shell.add"].isHittable, "The list answers taps")
    }
}
