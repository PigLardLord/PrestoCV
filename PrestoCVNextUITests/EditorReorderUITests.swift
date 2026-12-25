import XCTest

/// The order of a section's rows: a row moves up or down from its context menu, which stands in for its VoiceOver
/// actions (XCUITest has no call for a custom action), or by a drag of its handle once the person chooses Reorder in
/// the menu of the bar. A move the row cannot make is not offered. The skills are chips (#697): in edit mode they show
/// as rows with their names, which move by their handles.
final class EditorReorderUITests: RuntimeIssueFailingTestCase {

    private let identity = "5B0C2F7E-91D4-4C6A-8E3B-2A7D9F1C4E60"
    private let title = "Site Foreman"
    private let skills = ["Sketching", "Prototyping", "Research"]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Launching

    /// A CV with the three skills, in English, opened and scrolled until the last one is in view.
    @MainActor
    private func launchWithSkills() throws -> XCUIApplication {
        let rows = skills.map { "{\"name\":\"\($0)\"}" }
        let cv = XCUIApplication.storedCV(
            identity: identity, title: title, sections: ["skills": "[\(rows.joined(separator: ","))]"])
        let app = try XCUIApplication.seeded([(identity, cv)], startsInFirst: true)
        app.launch()
        app.waitForForm(of: title)
        app.scrollForm(until: field("Research", in: app), named: "The last skill")
        XCTAssertTrue(waitForOrder(skills, in: app), "The skills stand as stored: \(order(in: app))")
        return app
    }

    /// Adds a skill by its chip, types its name in the sheet the chip opens, and closes the sheet with its Done.
    @MainActor
    private func addSkill(_ name: String, in app: XCUIApplication) {
        let add = app.buttons["editor.add.skills"]
        app.scrollForm(until: add, named: "The add chip of the skills")
        add.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 30), "A new skill takes the keyboard")
        app.typeText(name)
        app.buttons["editor.chip.done"].tap()
        XCTAssertTrue(waitUntilGone(app.buttons["editor.chip.done"]), "Done closes the sheet of the skill")
    }

    // MARK: Moving

    /// The last skill offers Move up and no Move down, and moves one place up. Before each event XCTest waits, for up to
    /// two minutes, until the app's animations have ended: a row that could be dragged with edit mode off was lifted for
    /// a drag by the long press, and the lift stayed paused under the menu, so the tap on Move up waited the whole time
    /// (#584).
    ///
    /// Then, once the person chooses Reorder, the skills show as rows, and a drag of the last one's handle onto the
    /// first one's puts it first, and the editor holds it. The rows are brought clear of the form's edges first: a drag that ends near an edge
    /// scrolls the form instead of moving the row.
    @MainActor
    func testRowsMoveByTheMenuAndByADrag() throws {
        let app = try launchWithSkills()
        let research = field("Research", in: app)

        research.press(forDuration: 1.2)
        let up = app.buttons["Move Research Up"]
        XCTAssertTrue(up.waitForExistence(timeout: 30), "The menu names the row")
        XCTAssertFalse(app.buttons["Move Research Down"].exists, "The last row cannot move down")
        let tapped = Date()
        up.tap()
        let waited = Date().timeIntervalSince(tapped)
        XCTAssertLessThan(waited, 60, "The tap on Move up waits for no animation that never ends: \(Int(waited)) s")
        let movedUp = ["Sketching", "Research", "Prototyping"]
        guard waitForOrder(movedUp, in: app) else {
            XCTFail("Research moves one place up: \(order(in: app))")
            return
        }

        let done = app.startReordering()
        let keyboardsPutAway = bringClearOfTheEdges(
            from: field("Sketching", in: app), to: field("Prototyping", in: app), in: app)
        XCTAssertTrue(app.reorderHandles.firstMatch.waitForExistence(timeout: 30), "Reorder shows the rows' handles")
        // A skill added now would be a row with no name and no field to type one
        XCTAssertFalse(app.buttons["editor.add.skills"].exists, "The rows of the chips add none while they move")
        let moved = ["Prototyping", "Sketching", "Research"]
        if let failure = drag(
            "Prototyping", onto: "Sketching", until: moved, keyboardsPutAway: keyboardsPutAway, in: app) {
            XCTFail(failure)
            return
        }
        done.tap()
        // Done takes the handles away; the order the app shows then is still the moved one, not one it went back to
        XCTAssertTrue(waitUntilGone(app.reorderHandles.firstMatch), "Done leaves edit mode")
        XCTAssertEqual(order(in: app), moved, "The move stays once edit mode is left")

        // A row the list moved on its own and the editor never took would show where it was set down. A new skill makes
        // the chips show the editor's order, in which the skill added goes last
        addSkill("Design", in: app)
        XCTAssertTrue(field("Design", in: app).waitForExistence(timeout: 30), "The new skill shows among the chips")
        XCTAssertTrue(waitForOrderOfThoseOnScreen(moved + ["Design"], in: app),
                      "The editor holds the move: \(order(in: app))")
    }

    /// Reorder shows the skills as rows, and Done brings the chips back: a chip tapped then opens its sheet, which stays
    /// until the person closes it. The sheet belonged to the chips that Done brings back, and closed by itself within a
    /// second of opening. It takes a form longer than the screen, reordered from its foot: a short one never showed it.
    @MainActor
    func testAChipsSheetStaysOpenAfterReordering() throws {
        let cvs = ScreenshotLanguage.english.listCVs(now: .now)
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextEmptyStorage",
            "-PrestoCVNextReadyDesigns",
        ]
        app.launchArguments += try LaunchSeed.arguments(cvs)
        app.launch()
        app.openCV(titled: cvs[0].title)

        app.scrollForm(until: app.buttons["editor.add.interests"], named: "The add chip of the interests", drags: 40)
        let done = app.startReordering()
        XCTAssertTrue(app.reorderHandles.firstMatch.waitForExistence(timeout: 30), "Reorder shows the rows' handles")
        for _ in 0..<2 {
            let form = app.openForm
            form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.22)).press(
                forDuration: 0.05,
                thenDragTo: form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.82)),
                withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        done.tap()
        XCTAssertTrue(waitUntilGone(app.reorderHandles.firstMatch), "Done leaves edit mode")
        let chip = app.buttons.matching(identifier: "editor.chip.skill").firstMatch
        app.scrollForm(until: chip, named: "The first skill", forward: false)
        chip.tap()
        let close = app.buttons["editor.chip.done"]
        XCTAssertTrue(close.waitForExistence(timeout: 30), "The chip opens its sheet")
        XCTAssertFalse(close.waitForNonExistence(timeout: 5), "The sheet stays open until the person closes it")
        app.closeChip()
    }

    // MARK: Reading the order

    /// The skill that names `name`: its chip, or its row in edit mode, whose label may hold more than the name. No name
    /// of these tests holds another.
    @MainActor
    private func field(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "editor.chip.skill")
            .matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
    }

    /// The names of the skills on screen, in reading order: from the top, and along a line of chips from its start. A
    /// row of edit mode reads more than its name ("Remove, Research"), so each reads as the skill its label holds.
    @MainActor
    private func order(in app: XCUIApplication) -> [String] {
        let names = skills + ["Design"]
        return app.descendants(matching: .any).matching(identifier: "editor.chip.skill").allElementsBoundByIndex
            .sorted { ($0.frame.minY.rounded(), $0.frame.minX) < ($1.frame.minY.rounded(), $1.frame.minX) }
            .map(\.label)
            .map { label in names.first { label.contains($0) } ?? label }
    }

    /// The handle on the row of the skill: the one whose middle is nearest the middle of its field.
    @MainActor
    private func handle(of name: String, among handles: XCUIElementQuery,
                        in app: XCUIApplication) throws -> XCUIElement {
        let middle = field(name, in: app).frame.midY
        let onScreen = handles.allElementsBoundByIndex.filter(\.isHittable)
        return try XCTUnwrap(onScreen.min { abs($0.frame.midY - middle) < abs($1.frame.midY - middle) },
                             "The row of \(name) has a handle")
    }

    /// Drags the handle of one row onto the handle of another once, and waits for the rows to stand in `order`; nil when
    /// they do, else what was seen. It makes the gesture once: a starved app can lose it, and a row set down and put back
    /// a moment later leaves the same order at the end, so a second try could not be told from a lost gesture and would
    /// hide the revert (#738). The message names the orders seen while it waited (the rows of before, in any order), says
    /// whether the row ever left its place, and how many keyboards the scroll put away on the way.
    @MainActor
    private func drag(_ name: String, onto target: String, until order: [String], keyboardsPutAway: Int,
                      in app: XCUIApplication) -> String? {
        let before = self.order(in: app)
        let from: XCUIElement
        let to: XCUIElement
        do {
            from = try handle(of: name, among: app.reorderHandles, in: app)
            to = try handle(of: target, among: app.reorderHandles, in: app)
        } catch {
            return "No handle on screen for \(name) or \(target), the order is \(before): \(error)"
        }
        from.press(forDuration: 1, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.5)

        var seen: [[String]] = [before]
        let holds = NSPredicate { _, _ in
            let now = self.order(in: app)
            // Rows still being drawn read empty: only the rows of before, in some order, count as an order seen
            if now.sorted() == before.sorted(), seen.last != now { seen.append(now) }
            return now == order
        }
        let reached = XCTWaiter().wait(for: [expectation(for: holds, evaluatedWith: app)], timeout: 10) == .completed
        if app.keyboards.firstMatch.exists {
            return "A press on a handle put the keyboard up, orders seen \(seen)"
        }
        if reached { return nil }
        let left = seen.contains { $0 != before }
        let what = left ? "The row left its place and did not stay" : "The row never left its place (the gesture may not have reached the app)"
        return "\(what): orders seen in turn \(seen), asked for \(order), \(keyboardsPutAway) keyboards put away before"
    }

    @MainActor
    private func waitForOrder(_ names: [String], in app: XCUIApplication, timeout: TimeInterval = 30) -> Bool {
        let holds = NSPredicate { _, _ in self.order(in: app) == names }
        return XCTWaiter().wait(for: [expectation(for: holds, evaluatedWith: app)], timeout: timeout) == .completed
    }

    /// Waits until the skills on the screen, three or more, stand in the order they have in `names`.
    @MainActor
    private func waitForOrderOfThoseOnScreen(_ names: [String], in app: XCUIApplication) -> Bool {
        let holds = NSPredicate { _, _ in
            let seen = self.order(in: app)
            return seen.count >= 3 && seen == names.filter(seen.contains)
        }
        return XCTWaiter().wait(for: [expectation(for: holds, evaluatedWith: app)], timeout: 30) == .completed
    }

    // MARK: Waiting and moving

    @MainActor
    private func waitUntilGone(_ element: XCUIElement) -> Bool {
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        return XCTWaiter().wait(for: [gone], timeout: 30) == .completed
    }

    /// Scrolls the form in short steps until the rows from `top` to `bottom` stand clear of the bar and of the form's
    /// bottom edge, back while `top` is above the room and on while `bottom` is below it.
    /// Returns how many times it put the keyboard away.
    @MainActor
    @discardableResult
    private func bringClearOfTheEdges(from top: XCUIElement, to bottom: XCUIElement, in app: XCUIApplication) -> Int {
        let form = app.descendants(matching: .any).matching(identifier: "shell.detail.opened").firstMatch
        let margin: CGFloat = 88
        let upper = app.navigationBars.firstMatch.frame.maxY + margin
        let lower = form.frame.maxY - margin
        let higher = form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        let deeper = form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        var keyboardsPutAway = 0
        let topIsClear = { top.exists && top.isHittable && top.frame.minY > upper }
        let bottomIsClear = { bottom.exists && bottom.isHittable && bottom.frame.maxY < lower }
        for _ in 0..<20 {
            if topIsClear() && bottomIsClear() { break }
            // A press that the starved app took for a tap has put a field in focus: Done puts the keyboard away
            if app.keyboards.firstMatch.exists {
                app.buttons["keyboard.done"].tap()
                keyboardsPutAway += 1
                XCTAssertTrue(waitUntilGone(app.keyboards.firstMatch), "Done puts the keyboard away")
            }
            // Back moves the rows down, on moves them up; held at the end, so the form does not glide on
            let (from, to) = topIsClear() ? (deeper, higher) : (higher, deeper)
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertTrue(topIsClear() && bottomIsClear(),
                      "The skills stand clear of the form's edges (a press took for a tap put the keyboard up \(keyboardsPutAway) times)")
        return keyboardsPutAway
    }
}
