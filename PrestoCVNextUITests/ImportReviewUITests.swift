import XCTest

/// The review of an import (#404, 5-13b) where the room and the system decide: the notice above the imported draft
/// leads to its sheet and back, upright and on its side, VoiceOver reaches it between the bar and the form, and at the
/// largest text size the notice, the form and every part of the sheet stay in reach. The texts come through the
/// system's pasteboard and paste button, as from another app.
///
/// What the notice and the sheet say, their order and Copy are in `ImportReviewViewsTests`, and that the first edit
/// ends the review in `ShellReviewTests` and in `ImportReviewViewsTests`. A UI test cannot observe that the sheet's
/// titles are headings, nor VoiceOver's announcement of the copy.
final class ImportReviewUITests: RuntimeIssueFailingTestCase {
    /// A CV with a value to check, a language whose level is not a CEFR level, and lines that fit no field.
    private let cvToCheckAndCopy = """
        Ada Lovelace
        Analyst
        Leeds

        Experience
        Analyst, Example Engines, 2019 – 2024
        Wrote the first programs for the engine.

        Languages
        French, fluent

        Hobbies: chess, sailing
        """

    /// The draft's name in the bar, in English.
    private let newCV = "New CV"

    // MARK: English words

    private let imported = "Imported from your CV"
    private let checkAndCopy = "Check every field before you send your CV. "
        + "Text that does not match any field was not added; you can copy it."

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// The tests that run next start upright, also after a test that turned the device stopped on a failure.
    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
        try await super.tearDown()
    }

    // MARK: Notice

    /// The notice stands above the form and says what to check and what to copy, and VoiceOver reaches it between the
    /// bar's title and the form. Review opens the sheet and Done closes it with the notice still there; on an iPhone on
    /// its side the notice scrolls inside, and upright again Dismiss ends the review.
    @MainActor
    func testNoticeLeadsToTheReview() throws {
        let app = importCV(cvToCheckAndCopy)
        let notice = element("import.review.notice", in: app)
        XCTAssertTrue(notice.waitForExistence(timeout: 30), "The imported draft opens with its notice")
        XCTAssertFalse(app.importBox.exists, "The editor takes the import's place")
        XCTAssertTrue(notice.staticTexts[checkAndCopy].exists, "The notice says what to check and what to copy")
        let card = app.editorCard
        XCTAssertLessThanOrEqual(notice.frame.maxY, card.frame.minY + 1, "The notice stands above the form")
        try assertVoiceOverReachesTheTitleThenTheNoticeThenTheForm(in: app)

        openReview(in: app)
        let done = app.buttons["import.review.done"]
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 30), "Done closes the sheet")
        XCTAssertTrue(notice.exists, "The review goes on after the sheet")

        // Only an iPhone has a compact height on its side
        if isCompact(app) {
            assertTheNoticeScrollsInLandscape(in: app)
            XCTAssertTrue(app.turn(to: .portrait), "The screen turned back")
        }
        app.buttons["import.review.notice.dismiss"].tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 30), "Dismiss ends the review")
    }

    /// On an iPhone on its side the notice takes at most a quarter of the editor and scrolls inside, with Review in
    /// reach, and the form stays in reach below it. No picture is kept: a screenshot in landscape comes out upright.
    @MainActor
    private func assertTheNoticeScrollsInLandscape(in app: XCUIApplication) {
        XCTAssertTrue(app.turn(to: .landscapeLeft), "The screen turned")
        XCTAssertEqual(app.windows.firstMatch.verticalSizeClass, .compact, "The iPhone turned")

        let editor = element("shell.detail.opened", in: app)
        let notice = app.scrollViews.containing(.any, identifier: "import.review.notice").firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 30), "The notice scrolls inside where the form is short of room")
        assertNotice(notice, of: editor, takesAtMost: 0.25, in: app)
        let review = app.buttons["import.review.notice.review"]
        guard scrollNotice(notice, toShow: review, named: "Review", in: app) else { return }
        XCTAssertTrue(review.isHittable, "Review comes into view inside the notice")
        assertTall(review, named: "Review")
        app.scrollForm(until: textInput("editor.field.summary", in: app), named: "The summary")
    }

    // MARK: From a value to its field

    /// A tap on a value to check closes the sheet and opens the page of its row, with the keyboard in the field, so
    /// that the person corrects it at once (#700).
    @MainActor
    func testAValueLeadsToItsField() throws {
        let app = importCV(cvToCheckAndCopy)
        openReview(in: app)
        let value = app.buttons["import.review.entry.1"]
        XCTAssertTrue(value.waitForExistence(timeout: 30), "The sheet lists the value to check")
        value.tap()

        XCTAssertTrue(app.buttons["import.review.done"].waitForNonExistence(timeout: 30), "The sheet closes")
        let field = textInput("editor.field.experienceRole", in: app)
        XCTAssertTrue(field.waitForExistence(timeout: 30), "The page of the row opens")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 30), "The keyboard opens")
        app.typeText("X")
        let typed = field.value as? String
        XCTAssertTrue(typed?.contains("X") == true, "The field has the focus: it reads \(typed ?? "nothing")")
    }

    /// A detail to check opens the page of the personal details with the keyboard in its field, under the fold or not.
    /// The correction is saved and the review stays, so the next value leads on: a language the draft does not hold
    /// brings the row that adds one into view. On an iPhone that row lies past the screen before; an iPad may show it.
    @MainActor
    func testEachValueLeadsOnAfterACorrection() throws {
        let jobs = (1...6).map { number in
            "Nurse, Example Clinic \(number), \(2010 + number) – \(2011 + number)\nCared for the patients of a ward."
        }
        let app = importCV("""
            Thomas Kiel
            Nurse
            Greater London
            thomas@example.com

            Experience
            \(jobs.joined(separator: "\n\n"))

            Languages
            French, fluent
            """)
        choose("Greater London", in: app)
        let place = textInput("editor.field.location", in: app)
        XCTAssertTrue(place.waitForExistence(timeout: 30), "The page of the personal details opens")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 30), "The keyboard opens")
        keepScreenshot("The place, chosen in the review", of: app)
        app.typeText("X")
        let typed = place.value as? String
        XCTAssertTrue(typed?.contains("X") == true, "The place has the focus: it reads \(typed ?? "nothing")")
        app.leaveDetailsPage()
        // Read on the CV: the page's own line stands above the fields, out of the screen once an iPhone's page scrolls
        XCTAssertTrue(app.saveStatus.waitUntil(reads: "Saved on this device"), "The correction is saved")

        let add = app.buttons["editor.add.languages"]
        if app.windows.firstMatch.frame.width < 600 {
            XCTAssertFalse(add.canBeTapped(in: app), "The languages lie past the screen before the review leads there")
        }
        choose("French", in: app)
        XCTAssertTrue(waitUntil(add, canBeTappedIn: app), "The row that adds a language comes into view: \(add.frame)")
        keepScreenshot("The languages, chosen in the review", of: app)
    }

    /// Whether a tap reaches `element` within thirty seconds: the form may still be moving when the element appears.
    @MainActor
    private func waitUntil(_ element: XCUIElement, canBeTappedIn app: XCUIApplication) -> Bool {
        let holds = NSPredicate { _, _ in element.canBeTapped(in: app) }
        return XCTWaiter().wait(for: [expectation(for: holds, evaluatedWith: app)], timeout: 30) == .completed
    }

    /// Opens the review and taps the value that holds `words`; the sheet closes.
    @MainActor
    private func choose(_ words: String, in app: XCUIApplication) {
        openReview(in: app)
        let isTheValue = NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "import.review.entry.", words)
        let value = app.buttons.matching(isTheValue).firstMatch
        XCTAssertTrue(app.buttons["import.review.entry.1"].waitForExistence(timeout: 30), "The sheet lists the values")
        // A list holds only the rows near its window, so the last values exist once the sheet has scrolled to them
        scrollSheet(until: value, named: words, in: app)
        keepScreenshot("The review, before \(words)", of: app)
        value.tap()
        XCTAssertTrue(app.buttons["import.review.done"].waitForNonExistence(timeout: 30), "The sheet closes")
    }

    @MainActor
    private func keepScreenshot(_ name: String, of app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    // MARK: Room

    /// With the keyboard open the notice has less room, and its X must still come into view and hide the notice at a
    /// tap: under the bar or the keys it would be out of a person's reach. The tap goes where the X shows, as a finger
    /// does: the frame of the inline bar reaches over the X at this size, and `isHittable` says no while a tap lands.
    @MainActor
    private func assertDismissHidesTheNoticeOverTheKeyboard(_ notice: XCUIElement, in app: XCUIApplication) {
        textInput("editor.field.summary", in: app).tap()
        XCTAssertTrue(app.buttons["keyboard.done"].waitForExistence(timeout: 30), "The keyboard opens")
        let dismiss = app.buttons["import.review.notice.dismiss"]
        guard scrollNotice(notice, toShow: dismiss, named: "Dismiss, over the keyboard,", in: app) else { return }
        keepScreenshot("Dismiss over the keyboard", of: app)
        XCTAssertLessThanOrEqual(dismiss.frame.maxY, app.keyboards.firstMatch.frame.minY, "Dismiss lies above the keys")
        dismiss.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(dismiss.waitForNonExistence(timeout: 30), "A tap on Dismiss hides the notice")
    }

    /// At the largest text size the notice takes at most half the editor and scrolls inside (#682), the form stays in
    /// reach, and the sheet opens tall, with every part and action in reach and the actions as tall as a tap target.
    /// The bar does not follow the form there: the draft's name stays in the bar, shown once.
    @MainActor
    func testReviewAtTheLargestTextSize() throws {
        let app = importCV(cvToCheckAndCopy, largestText: true)
        let editor = element("shell.detail.opened", in: app)
        let notice = app.scrollViews.containing(.any, identifier: "import.review.notice").firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 30), "The notice scrolls inside where the form is short of room")
        assertTheDraftShowsItsNameOnce(in: app, context: "as the draft opens")
        assertNotice(notice, of: editor, takesAtMost: 0.5, in: app)
        assertTheNoticeStartsWithItsWords(notice, of: editor, in: app)
        let review = app.buttons["import.review.notice.review"]
        guard scrollNotice(notice, toShow: review, named: "Review", in: app) else { return }
        assertTall(review, named: "Review")
        let dismiss = app.buttons["import.review.notice.dismiss"]
        guard scrollNotice(notice, toShow: dismiss, named: "Dismiss", in: app) else { return }
        assertTall(dismiss, named: "Dismiss")
        app.scrollForm(until: textInput("editor.field.summary", in: app), named: "The summary")
        assertTheDraftShowsItsNameOnce(in: app, context: "once the form has scrolled")
        guard scrollNotice(notice, toShow: review, named: "Review", in: app) else { return }

        review.tap()
        let done = app.buttons["import.review.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 30), "Review opens the sheet")
        if isCompact(app) {
            let window = app.windows.firstMatch.frame
            XCTAssertLessThan(sheetBar(in: app).frame.minY, window.minY + window.height * 0.2,
                              "The sheet opens tall: one row would show at half the screen")
        }
        let parts = [("import.review.entry.1", "The first value"), ("import.review.entry.2", "The second value"),
                     ("import.review.notImported", "The text not imported"), ("import.review.copy", "Copy"),
                     ("import.review.footer", "The footer")]
        for (identifier, name) in parts {
            scrollSheet(until: element(identifier, in: app), named: name, in: app)
        }
        assertTall(app.buttons["import.review.copy"], named: "Copy")
        assertTakesATapInItsBand(done, named: "Done")
        assertDismissHidesTheNoticeOverTheKeyboard(notice, in: app)
    }

    /// Before any scroll the notice shows its words from their title, over at least 0.4 of the room from there to the
    /// editor's end, or all of it when it is shorter: a quarter of the editor showed three words (#682). What to check
    /// starts in view under the title. The frames of
    /// the words and of the row under them are whole, wherever the scroll view cuts them. XCUITest's bar reaches below
    /// the first line, which the person sees through it.
    @MainActor
    private func assertTheNoticeStartsWithItsWords(
        _ notice: XCUIElement, of editor: XCUIElement, in app: XCUIApplication
    ) {
        // A query by a string longer than 128 characters is refused: the label goes in a predicate
        let words = notice.staticTexts.matching(NSPredicate(format: "label == %@", checkAndCopy)).firstMatch
        XCTAssertTrue(words.exists, "The notice reads \(notice.staticTexts.allElementsBoundByIndex.map(\.label))")
        XCTAssertTrue(words.frame.minY >= notice.frame.minY - 1 && words.frame.minY < notice.frame.maxY - 44,
                      "The check to make shows first: words \(words.frame), notice \(notice.frame)")
        let title = notice.staticTexts[imported]
        XCTAssertTrue(title.exists, "The notice says where the draft came from")
        XCTAssertLessThan(title.frame.minY, words.frame.minY, "The title reads before what to check")
        let start = title.frame.minY
        let shown = notice.frame.maxY - start
        let room = editor.frame.maxY - start
        let whole = app.buttons["import.review.notice.review"].frame.maxY - start
        XCTAssertGreaterThanOrEqual(shown, min(room * 0.4, whole) - 1,
                                    "The notice shows \(shown) of \(room) points below its first line, of \(whole) "
                                    + "it needs: title \(title.frame), words \(words.frame), notice \(notice.frame), "
                                    + "editor \(editor.frame)")
    }

    // MARK: VoiceOver

    /// VoiceOver reaches the bar's title, then the notice, then the form, as the person sees them (#641). The save
    /// status is read right after the title where the bar holds it, and as the form's first line otherwise (#696). The
    /// order is that of one snapshot of the whole app, whose tree XCUITest gives in the order of the accessibility
    /// elements.
    @MainActor
    private func assertVoiceOverReachesTheTitleThenTheNoticeThenTheForm(in app: XCUIApplication) throws {
        XCTAssertTrue(app.staticTexts["editor.status"].waitForExistence(timeout: 30), "The editor says where it is")
        let inTheBar = app.editorBar.staticTexts["editor.status"].exists
        let order = try elementsInOrder(of: app, titled: newCV)
        let title = try XCTUnwrap(order.firstIndex(of: "bar.title"), "The bar holds the title: \(order)")
        let notice = try XCTUnwrap(
            order.firstIndex(of: "import.review.notice"), "The editor holds the notice: \(order)")
        let status = try XCTUnwrap(order.firstIndex(of: "editor.status"), "The editor holds the status: \(order)")
        XCTAssertLessThan(title, notice, "The bar's title comes before the notice: \(order)")
        if inTheBar {
            XCTAssertLessThan(title, status, "The status follows the title in the bar: \(order)")
            XCTAssertLessThan(status, notice, "The bar's status comes before the notice: \(order)")
        } else {
            XCTAssertLessThan(notice, status, "The notice comes before the form's first line: \(order)")
        }
    }

    // MARK: Helpers

    /// Launches on an empty store, imports `text` from the first run, and waits for its draft in the editor.
    @MainActor
    private func importCV(_ text: String, largestText: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
        ]
        if largestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.copiesAtLaunch(text)
        app.launch()
        let start = app.buttons["start.import"]
        XCTAssertTrue(start.waitForExistence(timeout: 30), "The first run offers the import")
        start.tap()
        app.pasteInImport(text)
        app.scrollImport(until: app.importButton, named: "Import")
        app.importButton.tap()
        // At the largest text size the notice pushes the card below the screen, where the list makes no row yet
        let opened = largestText ? element("shell.detail.opened", in: app) : app.editorCard
        XCTAssertTrue(opened.waitForExistence(timeout: 30), "The draft opens")
        return app
    }

    /// The bar names the draft, and the form does not name it again.
    @MainActor
    private func assertTheDraftShowsItsNameOnce(
        in app: XCUIApplication, context: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(
            app.navigationBars.staticTexts[newCV].firstMatch.exists,
            "The bar names the draft \(context): \(app.describeBars(showing: newCV))", file: file, line: line)
        let again = app.openForm.staticTexts.matching(NSPredicate(format: "label == %@", newCV))
        let frames = again.allElementsBoundByIndex.map(\.frame)
        XCTAssertEqual(
            again.count, 0, "The form does not name the draft again \(context): \(frames)", file: file, line: line)
    }

    /// Opens the review's sheet from the notice.
    @MainActor
    private func openReview(in app: XCUIApplication) {
        let review = app.buttons["import.review.notice.review"]
        XCTAssertTrue(review.waitForExistence(timeout: 30), "The notice offers Review")
        review.tap()
        XCTAssertTrue(app.buttons["import.review.done"].waitForExistence(timeout: 30), "Review opens the sheet")
    }

    /// The bar of the review's sheet, which holds Done.
    private func sheetBar(in app: XCUIApplication) -> XCUIElement {
        app.navigationBars.containing(.button, identifier: "import.review.done").firstMatch
    }

    /// Scrolls the sheet on, with slow drags under its bar, until the element can be tapped. A medium sheet grows to
    /// its full height on the first drag. The drags go only on: a drag down at the top of a sheet closes it.
    @MainActor
    private func scrollSheet(until element: XCUIElement, named name: String, in app: XCUIApplication) {
        for _ in 0..<12 {
            if element.canBeTapped(in: app) { break }
            let bar = sheetBar(in: app).frame
            let window = app.windows.firstMatch
            let origin = window.coordinate(withNormalizedOffset: .zero)
            let x = bar.midX - window.frame.minX
            let low = min(bar.maxY + 260, window.frame.maxY - 60) - window.frame.minY
            let high = bar.maxY + 60 - window.frame.minY
            // Held at the end, so the list does not glide on
            origin.withOffset(CGVector(dx: x, dy: low)).press(
                forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: x, dy: high)), withVelocity: .slow,
                thenHoldForDuration: 0.2)
        }
        XCTAssertTrue(element.canBeTapped(in: app), "\(name) comes into view in the sheet")
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// The identifiers of all `app` holds, in the order the accessibility tree gives them, read at once from one
    /// snapshot; a static text with the label `title` inside a navigation bar reads "bar.title".
    @MainActor
    private func elementsInOrder(of app: XCUIApplication, titled title: String) throws -> [String] {
        var order: [String] = []
        func walk(_ snapshot: any XCUIElementSnapshot, inBar: Bool) {
            let isBar = inBar || snapshot.elementType == .navigationBar
            if isBar, snapshot.elementType == .staticText, snapshot.label == title {
                order.append("bar.title")
            } else if !snapshot.identifier.isEmpty {
                order.append(snapshot.identifier)
            }
            snapshot.children.forEach { walk($0, inBar: isBar) }
        }
        walk(try app.snapshot(), inBar: false)
        return order
    }

    /// The text input with this identifier, of either kind: a field of one line wraps at the largest text sizes, and
    /// XCUITest may then show it as a text view.
    private func textInput(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        let kinds = NSPredicate(
            format: "elementType == %lu OR elementType == %lu",
            XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue)
        return app.descendants(matching: .any).matching(identifier: identifier).matching(kinds).firstMatch
    }

    private func isCompact(_ app: XCUIApplication) -> Bool {
        app.windows.firstMatch.horizontalSizeClass != .regular
    }

    /// An action is at least as tall as the smallest tap target.
    private func assertTall(_ button: XCUIElement, named name: String) {
        XCTAssertTrue(button.waitForExistence(timeout: 30), "\(name) is there")
        XCTAssertGreaterThanOrEqual(button.frame.height, 43.99, "\(name) is at least 44 points tall")
    }

    /// A bar button of the system is drawn shorter than a tap target (36 points on an iPad), and the bar takes the taps
    /// around it: the button closes the sheet on a tap near the top of a 44-point band around its middle.
    @MainActor
    private func assertTakesATapInItsBand(_ button: XCUIElement, named name: String) {
        XCTAssertTrue(button.waitForExistence(timeout: 30), "\(name) is there")
        let reach = max(0, (44 - button.frame.height) / 2)
        // One point inside the band, since a frame comes as a float
        let top = button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
        top.withOffset(CGVector(dx: 0, dy: 1 - reach)).tap()
        XCTAssertTrue(button.waitForNonExistence(timeout: 30),
                      "\(name) takes a tap \(reach - 1) points above its frame of \(button.frame.height) points")
    }
}
