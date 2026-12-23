import XCTest

/// The editor while its text cannot be stored because another window changed or deleted the CV (#402, 5-11d): the
/// notice above the form says what to do and offers the ways out, the system Back is hidden until the person answered
/// it, and nothing typed is lost. The launch fixture `-PrestoCVNextOtherWindow` makes the first write of the open CV
/// meet the other window's change.
///
/// VoiceOver's announcement of a new status cannot be observed from a UI test; `testConflictReload` checks that the
/// status line the announcement reads changes instead.
final class EditorConflictUITests: RuntimeIssueFailingTestCase {
    /// A CV the launch fixture stores before the app starts.
    private struct StoredCV {
        let identity: String
        let title: String
        let person: String
        /// When it was last saved, as the store writes it.
        let saved: String
        var summary = ""
    }

    private let backendEngineer = StoredCV(
        identity: "6B1F6C1E-1B8C-4C1B-9D55-1F3B2C8B7A01", title: "Backend Engineer", person: "Mara Ellison",
        saved: "2026-01-02T00:00:00Z", summary: "I build payment systems.")
    private let dataAnalyst = StoredCV(
        identity: "7C2A7D2F-2C9D-4D2C-8E66-2A4C3D9C8B02", title: "Data Analyst", person: "Orla Penhaligon",
        saved: "2026-01-01T00:00:00Z")

    // MARK: English words

    private let saved = "Saved on this device"
    private let changedElsewhere = "Not saved: this CV was changed elsewhere in the app."
    private let deletedElsewhere = "Not saved: this CV was deleted elsewhere in the app."
    /// What the person types at the end of the summary, a field of the form (the CV's name is on the page of the
    /// personal details, #696), and the summary it makes.
    private let typed = " I lead a team."
    private let edited = "I build payment systems. I lead a team."
    /// The copy of the edited CV, as the list names it.
    private let copyTitle = "Copy of Backend Engineer"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
        try await super.tearDown()
    }

    // MARK: Conflict

    @MainActor
    func testConflictReload() throws {
        let app = try launch(otherWindow: "conflict")
        try blocked(by: changedElsewhere, in: app)
        let reload = app.buttons["editor.notice.reload"]
        assertTall(reload, named: "Reload")
        assertTall(app.buttons["editor.notice.saveAsCopy"], named: "Save as a copy")
        keepScreenshot("The notice of a conflict", of: app)

        reload.tap()

        XCTAssertTrue(waitUntil(status(of: app), reads: saved), "The stored version is saved and shown")
        XCTAssertTrue(waitUntilGone(element("editor.notice", in: app)), "The notice goes once the text is the stored one")
        XCTAssertEqual(
            textInput("editor.field.summary", in: app).value as? String, backendEngineer.summary,
            "Reload shows the stored summary, without the change typed here")
    }

    @MainActor
    func testConflictSaveAsCopy() throws {
        let app = try launch(otherWindow: "conflict")
        try blocked(by: changedElsewhere, in: app)

        app.buttons["editor.notice.saveAsCopy"].tap()

        XCTAssertTrue(waitUntil(status(of: app), reads: saved), "The copy is saved")
        XCTAssertTrue(waitUntilGone(element("editor.notice", in: app)), "The notice goes once the copy is saved")
        XCTAssertEqual(
            textInput("editor.field.summary", in: app).value as? String, edited, "The copy keeps the text typed")
        XCTAssertTrue(
            app.navigationBars.staticTexts[copyTitle].firstMatch.waitForExistence(timeout: 30),
            "The bar names the open CV as the copy's row")
        showList(in: app)
        XCTAssertTrue(row(titled: copyTitle, in: app).waitForExistence(timeout: 30), "The list shows the copy")
        XCTAssertTrue(
            row(titled: backendEngineer.title, in: app).exists, "The CV the other window changed is still listed")
    }

    // MARK: Deleted elsewhere

    @MainActor
    func testDeletedElsewhereSaveAsCopy() throws {
        let app = try launch(otherWindow: "deleted")
        try blocked(by: deletedElsewhere, in: app)
        let copy = app.buttons["editor.notice.saveAsCopy"]
        assertTall(copy, named: "Save as a copy")
        assertTall(app.buttons["editor.notice.discard"], named: "Discard")
        keepScreenshot("The notice of a CV deleted elsewhere", of: app)

        copy.tap()

        XCTAssertTrue(waitUntil(status(of: app), reads: saved), "The copy is saved")
        XCTAssertTrue(waitUntilGone(element("editor.notice", in: app)), "The notice goes once the copy is saved")
        XCTAssertTrue(
            app.navigationBars.staticTexts[copyTitle].firstMatch.waitForExistence(timeout: 30),
            "The editor now holds the copy")
        showList(in: app)
        XCTAssertTrue(row(titled: copyTitle, in: app).waitForExistence(timeout: 30), "The list shows the copy")
        XCTAssertTrue(
            waitUntilGone(row(titled: backendEngineer.title, in: app)), "The CV the other window deleted is not listed")
    }

    @MainActor
    func testDeletedElsewhereDiscard() throws {
        let app = try launch(otherWindow: "deleted")
        try blocked(by: deletedElsewhere, in: app)

        app.buttons["editor.notice.discard"].tap()

        XCTAssertTrue(waitUntilGone(element("editor.notice", in: app)), "Discard closes the editor")
        if isCompact(app) {
            XCTAssertTrue(
                row(titled: dataAnalyst.title, in: app).waitForExistence(timeout: 30), "The list shows once the editor closed")
        } else {
            XCTAssertTrue(
                element("shell.detail.empty", in: app).waitForExistence(timeout: 30), "The detail shows nothing selected")
        }
        XCTAssertTrue(
            waitUntilGone(row(titled: backendEngineer.title, in: app)), "The CV the other window deleted is not listed")
        XCTAssertFalse(row(titled: copyTitle, in: app).exists, "Discard stores nothing")
    }

    // MARK: Leaving

    @MainActor
    func testBackIsHiddenWhileBlocked() throws {
        let app = try launch(otherWindow: "conflict")
        try blocked(by: changedElsewhere, in: app)

        if isCompact(app) {
            XCTAssertFalse(
                app.backButton.exists, "No Back while the text cannot be stored: the bar holds \(app.barButtonIdentifiers)")
            let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
            let farEdge = app.coordinate(withNormalizedOffset: CGVector(dx: XCUIApplication.edgeSwipeEnd, dy: 0.5))
            edge.press(forDuration: 0.05, thenDragTo: farEdge)
            XCTAssertTrue(element("editor.notice", in: app).exists, "The swipe from the edge does not leave the editor")
            let list = row(titled: dataAnalyst.title, in: app)
            XCTAssertFalse(list.exists && list.isHittable, "The list does not come into view")
        } else {
            row(titled: dataAnalyst.title, in: app).tap()
            XCTAssertTrue(element("editor.notice", in: app).exists, "Another row does not replace the editor")
        }
        XCTAssertEqual(
            textInput("editor.field.summary", in: app).value as? String, edited, "The text typed is still in the editor")

        app.buttons["editor.notice.reload"].tap()
        XCTAssertTrue(waitUntil(status(of: app), reads: saved), "The stored version is saved and shown")
        if isCompact(app) {
            let back = app.backButton
            XCTAssertTrue(
                back.waitForExistence(timeout: 30),
                "Back comes back once the text is stored: the bar holds \(app.barButtonIdentifiers)")
            back.tap()
        }
        open(dataAnalyst, in: app)
        XCTAssertTrue(
            app.navigationBars.staticTexts[dataAnalyst.title].firstMatch.waitForExistence(timeout: 30),
            "Another CV opens once the editor can be left")
    }

    @MainActor
    func testNoticeScrollsInLandscape() throws {
        let app = try launch(otherWindow: "conflict", largestText: true)
        try XCTSkipUnless(isCompact(app), "Only an iPhone has a compact height on its side")
        try blocked(by: changedElsewhere, in: app)

        XCTAssertTrue(app.turn(to: .landscapeLeft), "The screen turned")
        XCTAssertEqual(app.windows.firstMatch.verticalSizeClass, .compact, "The iPhone turned")

        let editor = element("shell.detail.opened", in: app)
        let notice = app.scrollViews.containing(.any, identifier: "editor.notice").firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 30), "The notice scrolls inside where the form is short of room")
        // At the largest text size the notice takes half the editor, on its side too (#682)
        assertNotice(notice, of: editor, takesAtMost: 0.5, in: app)
        let reload = app.buttons["editor.notice.reload"]
        guard scrollNotice(notice, toShow: reload, named: "Reload", in: app) else { return }
        XCTAssertTrue(reload.isHittable, "Reload comes into view inside the notice")
        assertTall(reload, named: "Reload")
        keepScreenshot("The notice in landscape at the largest text size", of: app)
        app.scrollForm(until: textInput("editor.field.summary", in: app), named: "The summary")

        reload.tap()
        XCTAssertTrue(waitUntilGone(element("editor.notice", in: app)), "The notice goes once the text is the stored one")
    }

    /// At the largest text size, upright, the notice drawn as a card takes at most half the editor, so that the form stays
    /// in reach (#682), and the way to take, Save as a copy, may stand below its lower edge on first view: it comes into
    /// view by a scroll inside the notice and can be tapped there (#702), on an iPhone and an iPad.
    @MainActor
    func testPreferredActionIsReachableAtTheLargestTextSize() throws {
        let app = try launch(otherWindow: "conflict", largestText: true)
        try blocked(by: changedElsewhere, in: app)

        let editor = element("shell.detail.opened", in: app)
        let notice = app.scrollViews.containing(.any, identifier: "editor.notice").firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 30), "The notice scrolls inside where the form is short of room")
        assertNotice(notice, of: editor, takesAtMost: 0.5, in: app)
        let saveAsCopy = app.buttons["editor.notice.saveAsCopy"]
        guard scrollNotice(notice, toShow: saveAsCopy, named: "Save as a copy", in: app) else { return }
        XCTAssertTrue(saveAsCopy.isHittable, "Save as a copy comes into view inside the notice and can be tapped")
    }

    /// With the notice above the form in landscape at the largest text size, every action of the notice comes into
    /// reach inside it: the notice stays in a band of its own above the form, and the form does not carry it under its
    /// bar (Reload was not hittable when the notice sat in the form's top inset, #641).
    @MainActor
    func testEveryNoticeButtonIsHittableInLandscape() throws {
        let app = try launch(otherWindow: "conflict", largestText: true)
        try XCTSkipUnless(isCompact(app), "Only an iPhone has a compact height on its side")
        try blocked(by: changedElsewhere, in: app)

        XCTAssertTrue(app.turn(to: .landscapeLeft), "The screen turned")
        XCTAssertEqual(app.windows.firstMatch.verticalSizeClass, .compact, "The iPhone turned")

        let notice = app.scrollViews.containing(.any, identifier: "editor.notice").firstMatch
        let band = notice.exists ? notice : element("editor.notice", in: app)
        XCTAssertTrue(band.waitForExistence(timeout: 30), "The notice shows above the form")
        // With the form scrolled, its rows pass under whatever lies over the top of it: the notice stays in reach
        let form = element("shell.detail.opened", in: app)
        let from = form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9))
        let to = form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        for _ in 0..<3 { from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2) }
        for (identifier, name) in [("editor.notice.reload", "Reload"), ("editor.notice.saveAsCopy", "Save as a copy")] {
            let button = app.buttons[identifier]
            guard scrollNotice(band, toShow: button, named: name, in: app) else { return }
            XCTAssertTrue(button.isHittable, "\(name) is in reach in landscape: \(button.frame), notice \(band.frame)")
        }
    }

    // MARK: Helpers

    /// Opens Backend Engineer, types at the end of its summary, and waits for the status the other window's change gives,
    /// with the notice above the form. The keyboard is put away, so that only the notice and the form remain. While the
    /// person types, the form may scroll the status line at its top off the screen, where a form shows no row: it is
    /// brought back before it is read.
    @MainActor
    private func blocked(by words: String, in app: XCUIApplication) throws {
        open(backendEngineer, in: app)
        XCTAssertTrue(waitUntil(status(of: app), reads: saved), "The CV opens stored")
        let summary = textInput("editor.field.summary", in: app)
        app.scrollForm(until: summary, named: "The summary")
        append(typed, to: summary)
        XCTAssertTrue(element("editor.notice", in: app).waitForExistence(timeout: 30), "The notice says what to do")
        let done = app.buttons["keyboard.done"]
        // Folded away with the keyboard down, the button stays in the tree out of reach of a tap
        if done.exists, done.isHittable { done.tap() }
        scrollBackUntilHittable(status(of: app), named: "The status line", in: app)
        XCTAssertTrue(waitUntil(status(of: app), reads: words), "The status line says why the text is not stored")
    }

    @MainActor
    private func launch(otherWindow change: String, largestText: Bool = false) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
            "-PrestoCVNextSeed", try seed([backendEngineer, dataAnalyst]),
            "-PrestoCVNextOtherWindow", change,
        ]
        if largestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        return app
    }

    /// The seed of the launch fixture: the stored files of `cvs`, as base64 of a JSON object by file name.
    private func seed(_ cvs: [StoredCV]) throws -> String {
        var files: [String: String] = [:]
        for cv in cvs {
            files["\(cv.identity).cv.json"] = """
                {"schemaVersion":1,"id":"\(cv.identity)","revision":1,\
                "createdAt":"2026-01-01T00:00:00Z","updatedAt":"\(cv.saved)","title":"\(cv.title)",\
                "personal":{"fullName":"\(cv.person)","professionalTitle":"","location":"","summary":"\(cv.summary)"},\
                "experiences":[],"education":[],"skills":[],"languages":[],"certifications":[],"profiles":[],\
                "interests":[]}
                """
        }
        return try JSONEncoder().encode(files).base64EncodedString()
    }

    @MainActor
    private func open(_ cv: StoredCV, in app: XCUIApplication) {
        let row = row(titled: cv.title, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 30), "The list shows \(cv.title)")
        row.tap()
        XCTAssertTrue(app.editorCard.waitForExistence(timeout: 30), "The form of \(cv.title) opens")
    }

    /// The list, from the editor: a compact screen goes back to it, a regular one shows it beside the editor.
    private func showList(in app: XCUIApplication) {
        guard isCompact(app) else { return }
        let back = app.backButton
        XCTAssertTrue(
            back.waitForExistence(timeout: 30), "Back shows once the text is stored: the bar holds \(app.barButtonIdentifiers)")
        back.tap()
    }

    private func row(titled title: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "shell.row")
            .matching(NSPredicate(format: "label BEGINSWITH %@", title + ", ")).firstMatch
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// The text input with this identifier, of either kind: a field of one line wraps at the largest text sizes, and
    /// XCUITest may then show it as a text view.
    private func textInput(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        let kinds = NSPredicate(
            format: "elementType == %lu OR elementType == %lu",
            XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue)
        return app.descendants(matching: .any).matching(identifier: identifier).matching(kinds).firstMatch
    }

    private func status(of app: XCUIApplication) -> XCUIElement {
        app.staticTexts["editor.status"]
    }

    private func isCompact(_ app: XCUIApplication) -> Bool {
        app.windows.firstMatch.horizontalSizeClass != .regular
    }

    /// Keeps a picture of the screen with the result, for the review of what the person sees.
    @MainActor
    private func keepScreenshot(_ name: String, of app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Every action of the notice is at least as tall as the smallest tap target.
    private func assertTall(_ button: XCUIElement, named name: String) {
        XCTAssertTrue(button.waitForExistence(timeout: 30), "The notice offers \(name)")
        XCTAssertGreaterThanOrEqual(button.frame.height, 43.99, "\(name) is at least 44 points tall")
    }

    @MainActor
    private func waitUntil(_ element: XCUIElement, reads label: String) -> Bool {
        let reads = expectation(for: NSPredicate(format: "label == %@", label), evaluatedWith: element)
        return XCTWaiter().wait(for: [reads], timeout: 30) == .completed
    }

    @MainActor
    private func waitUntilGone(_ element: XCUIElement) -> Bool {
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        return XCTWaiter().wait(for: [gone], timeout: 30) == .completed
    }

    /// Scrolls the form back in steps shorter than the screen until the element shows, to be read, not tapped. Not
    /// `scrollForm`, whose drag back starts higher, at three tenths of the editor: this one starts below the notice
    /// above the form, which scrolls by itself where the form is short of room and would keep the drag.
    @MainActor
    private func scrollBackUntilHittable(_ element: XCUIElement, named name: String, in app: XCUIApplication) {
        let form = self.element("shell.detail.opened", in: app)
        let notice = app.scrollViews.containing(.any, identifier: "editor.notice").firstMatch
        let area = form.frame
        let start = max(area.midY, notice.exists ? notice.frame.maxY + 24 : area.midY)
        let end = area.minY + area.height * 0.9
        XCTAssertGreaterThan(end, start, "The form shows below the notice")
        let corner = form.coordinate(withNormalizedOffset: .zero)
        let from = corner.withOffset(CGVector(dx: area.width / 2, dy: start - area.minY))
        let to = corner.withOffset(CGVector(dx: area.width / 2, dy: end - area.minY))
        for _ in 0..<15 where !(element.exists && element.isHittable) {
            // Held at the end, so the form does not glide on
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertTrue(element.exists && element.isHittable, "\(name) comes into view")
    }

    /// Puts the cursor after the text of the field and types: a tap near its end, past the last word, and low in the
    /// field, on its last line where the field wraps. A tap at the middle of a field of two lines lands at the end of
    /// the first.
    @MainActor
    private func append(_ text: String, to field: XCUIElement) {
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.9)).tap()
        field.typeText(text)
    }
}
