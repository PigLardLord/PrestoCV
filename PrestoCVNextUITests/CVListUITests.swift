import XCTest

/// The gestures and the system's menus of the list column: a row is deleted by a swipe and renamed from the menu of a
/// long press, and the card opens the export. What the rows, the notices and the actions of VoiceOver say is in
/// `CVListViewTests`.
final class CVListUITests: RuntimeIssueFailingTestCase {

    /// A CV the launch fixture stores before the app starts.
    private struct StoredCV {
        let identity: String
        let title: String
        var person = ""
        var role = ""
        /// When it was last saved, as the store writes it.
        let saved: String
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Launching

    /// A store folder of its own with the given CVs, and files that are not CVs under the given identities.
    @MainActor
    private func launch(
        _ cvs: [StoredCV], corrupt: [String] = [], largestText: Bool = false
    ) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns", "-PrestoCVNextSeed", try seed(cvs, corrupt: corrupt),
        ]
        if largestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        return app
    }

    private func seed(_ cvs: [StoredCV], corrupt: [String]) throws -> String {
        var files: [String: String] = [:]
        for cv in cvs {
            files["\(cv.identity).cv.json"] = """
            {"schemaVersion":1,"id":"\(cv.identity)","revision":1,
             "createdAt":"2026-01-01T00:00:00Z","updatedAt":"\(cv.saved)","title":"\(cv.title)",
             "personal":{"fullName":"\(cv.person)","professionalTitle":"\(cv.role)","location":"","summary":""},
             "experiences":[],"education":[],"skills":[],"languages":[],"certifications":[],"profiles":[],"interests":[]}
            """
        }
        for identity in corrupt {
            files["\(identity).cv.json"] = "not a CV"
        }
        // The fixture takes a JSON map from file name to content, in base 64
        return try JSONEncoder().encode(files).base64EncodedString()
    }

    private let siteManager = StoredCV(
        identity: "2B000000-0000-4000-8000-000000000002", title: "Site Manager",
        person: "Ines Calloway", role: "Works Supervisor", saved: "2026-03-05T00:00:00Z")
    private let costEstimator = StoredCV(
        identity: "1A000000-0000-4000-8000-000000000001", title: "Cost Estimator",
        person: "Ines Calloway", role: "Quantity Surveyor", saved: "2026-01-05T00:00:00Z")

    // MARK: Elements

    private func rows(of app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: "shell.row")
    }

    /// The row whose label starts with the title: a row reads its label, then the person and role, then the time since
    /// its last save.
    private func row(titled title: String, in app: XCUIApplication) -> XCUIElement {
        rows(of: app).matching(NSPredicate(format: "label BEGINSWITH %@", title + ", ")).firstMatch
    }

    private func isCompact(_ app: XCUIApplication) -> Bool {
        app.windows.firstMatch.horizontalSizeClass != .regular
    }

    /// The menu of the row, opened by a long press, as the person opens it.
    @MainActor
    private func openMenu(of row: XCUIElement, in app: XCUIApplication) -> XCUIElement {
        row.press(forDuration: 1.2)
        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 30))
        return delete
    }

    /// Swipes up until the element can be tapped: at the largest text sizes the list is longer than the screen.
    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        var swipes = 0
        while !element.canBeTapped(in: app) && swipes < 6 {
            app.swipeUp()
            swipes += 1
        }
    }

    // MARK: The card and the page of the one CV (#694)

    /// On a phone the CV saved last is a card under its header, over the other CVs; its Export PDF opens the CV and
    /// then its export, and a line under the CVs says they stay on the phone.
    @MainActor
    func testCardExportOpensTheCVThenItsExport() throws {
        let app = try launch([costEstimator, siteManager])
        XCTAssertTrue(row(titled: "Site Manager", in: app).waitForExistence(timeout: 30))
        try XCTSkipIf(!isCompact(app), "Beside the editor the CVs are rows")
        XCTAssertTrue(app.staticTexts["Last edited"].exists, "The card has its header")
        XCTAssertTrue(app.staticTexts["Other CVs"].exists, "The other CVs have theirs")
        XCTAssertTrue(app.staticTexts["No account. Your CVs stay on this iPhone."].exists, "The line under the CVs")

        let export = app.buttons["list.card.export"]
        XCTAssertTrue(export.exists, "The card offers Export PDF")
        XCTAssertEqual(export.label, "Export PDF, Site Manager", "VoiceOver hears which CV it exports")
        export.tap()

        XCTAssertTrue(app.buttons["export.close"].waitForExistence(timeout: 60), "The export of the CV opens")
        XCTAssertTrue(app.staticTexts["editor.status"].exists, "Over the CV it exports")
    }

    /// Under the one CV, Duplicate and adapt makes a copy and opens it, and the list then holds both.
    @MainActor
    func testDuplicateAndAdaptOpensTheCopy() throws {
        let app = try launch([siteManager])
        XCTAssertTrue(row(titled: "Site Manager", in: app).waitForExistence(timeout: 30))
        try XCTSkipIf(!isCompact(app), "Beside the editor the CVs are rows")
        let adapt = app.buttons["list.duplicateAndAdapt"]
        scrollTo(adapt, in: app)
        XCTAssertTrue(adapt.label.hasPrefix("Duplicate and adapt"), "VoiceOver hears the title first: \(adapt.label)")
        adapt.tap()

        let copy = app.staticTexts.matching(NSPredicate(format: "label == %@", "Copy of Site Manager")).firstMatch
        XCTAssertTrue(app.editorCard.waitForExistence(timeout: 30), "The copy opens")
        XCTAssertTrue(copy.exists, "Under its own name")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["Other CVs"].waitForExistence(timeout: 30), "The list holds the CV and its copy")
    }

    // MARK: Delete and rename

    /// A swipe offers delete; the app asks first, naming the CV, and then the row leaves and the other CV stays. The
    /// other's menu, opened by a long press, holds every action; its rename starts from the stored title, and the row
    /// shows the new one.
    @MainActor
    func testDeleteAsksAndRemovesThenRenameShowsTheNewTitle() throws {
        let app = try launch([siteManager, costEstimator])
        let row = row(titled: "Site Manager", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 30))

        row.swipeLeft()
        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 30))
        delete.tap()

        XCTAssertTrue(app.staticTexts["Delete “Site Manager”?"].waitForExistence(timeout: 30))
        XCTAssertTrue(row.exists, "Nothing is deleted before the person confirms")
        app.buttons["Delete CV"].tap()

        XCTAssertTrue(row.waitForNonExistence(timeout: 30))
        let other = self.row(titled: "Cost Estimator", in: app)
        XCTAssertTrue(other.exists)

        _ = openMenu(of: other, in: app)
        for action in ["Duplicate", "Rename", "Delete"] {
            XCTAssertTrue(app.buttons[action].exists, "\(action) is in the menu")
        }
        app.buttons["Rename"].tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30))
        let field = alert.textFields.firstMatch
        XCTAssertEqual(field.value as? String, "Cost Estimator")
        if !app.keyboards.firstMatch.waitForExistence(timeout: 5) {
            field.tap()
        }
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20) + "Works Planner")
        alert.buttons["Rename"].tap()

        XCTAssertTrue(self.row(titled: "Works Planner", in: app).waitForExistence(timeout: 30))
        XCTAssertFalse(other.exists)
    }

    /// Deleting the CV that is open closes it: the detail says no CV is open.
    @MainActor
    func testDeleteTheSelectedClearsTheDetail() throws {
        let app = try launch([siteManager, costEstimator])
        let row = row(titled: "Site Manager", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        try XCTSkipIf(isCompact(app), "A compact screen shows the list or the detail, not both")
        row.tap()
        XCTAssertTrue(app.staticTexts["editor.status"].waitForExistence(timeout: 30))

        openMenu(of: row, in: app).tap()
        let confirm = app.buttons["Delete CV"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 30))
        confirm.tap()

        XCTAssertTrue(row.waitForNonExistence(timeout: 30))
        let empty = app.descendants(matching: .any).matching(identifier: "shell.detail.empty").firstMatch
        XCTAssertTrue(empty.waitForExistence(timeout: 30))
        XCTAssertFalse(app.staticTexts["editor.status"].exists)
    }

    // MARK: Accessibility

    /// At the largest accessibility size the notice and its button, the row, its menu and the rename stay usable.
    @MainActor
    func testListAtTheLargestTextSize() throws {
        let app = try launch([siteManager], corrupt: ["4E000000-0000-4000-8000-000000000003"], largestText: true)
        let notice = app.descendants(matching: .any).matching(identifier: "list.notice").firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 30))
        let hide = notice.buttons["Hide"]
        scrollTo(hide, in: app)
        XCTAssertTrue(hide.isHittable)
        XCTAssertTrue(app.staticTexts["list.notice.count"].exists)

        let row = row(titled: "Site Manager", in: app)
        scrollTo(row, in: app)
        XCTAssertTrue(row.isHittable)
        _ = openMenu(of: row, in: app)
        app.buttons["Rename"].tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30))
        XCTAssertTrue(alert.textFields.firstMatch.exists)
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 30))

        scrollTo(row, in: app)
        row.tap()
        XCTAssertTrue(app.staticTexts["editor.status"].waitForExistence(timeout: 30))
    }
}
