import XCTest

/// What the coach's chat (#719) does under a finger, where a drag is the only scroll it takes as the person's own, over
/// two launches of the app, which a test in process cannot make, and with the keyboard over the search it starts from
/// (#718). The rest is in `CoachChatViewTests` and `TradeSearchViewTests`.
final class CoachChatUITests: RuntimeIssueFailingTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// At the largest text the choices reach past the room. The person has scrolled to the last one: when it is one too
    /// many, the note that says so takes room from the messages, and the choice stays where the person sees it.
    @MainActor
    func testAChoiceTooManyLeavesTheChoicesInSightAtTheLargestText() {
        let app = XCUIApplication()
        app.launchArguments += [
            "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
            "-PrestoCVNextTrades", "empty",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_GB",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        app.launch()
        let start = app.buttons["start.coach"]
        XCTAssertTrue(start.waitForExistence(timeout: 30), "The coach is not offered")
        start.tap()
        pickTheFirstLanguage(in: app)
        let noTrade = app.buttons["coach.trades.notListed"].firstMatch
        XCTAssertTrue(noTrade.waitForExistence(timeout: 15), "The search of the trade did not open")
        noTrade.tap()
        let last = app.buttons["Working on my own"].firstMatch
        let skip = app.buttons["coach.skip"].firstMatch
        XCTAssertTrue(skip.waitForExistence(timeout: 15), "The chat did not open")
        for _ in 0..<30 where !last.exists { skip.tap() }
        XCTAssertTrue(last.waitForExistence(timeout: 10), "The question on the qualities did not come")

        for name in ["Precision", "Reliability", "Teamwork"] {
            let choice = app.buttons[name].firstMatch
            bring(choice, named: name, in: app)
            choice.tap()
            XCTAssertTrue(choice.wait(for: \.isSelected, toEqual: true, timeout: 5), "\(name) is not chosen")
        }
        bring(last, named: "The last choice", in: app)
        last.tap()

        // The note is for the eye only, so the tree does not tell when it has come: the choice is watched for a while
        let end = Date().addingTimeInterval(3)
        while Date() < end {
            XCTAssertTrue(isInSight(last, in: app), "The last choice left the room: \(last.frame), \(room(in: app))")
        }
        XCTAssertFalse(last.isSelected, "A fourth choice was taken")
    }

    /// The search of the trade opens with the keyboard up, which hides the last rows: a drag puts it away, and
    /// the way without a trade is there to tap.
    @MainActor
    func testTheLastRowOfTheSearchIsReachedPastTheKeyboard() {
        let app = XCUIApplication()
        app.launchArguments += [
            "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns", "-PrestoCVNextTrades", "invented",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_GB"
        ]
        app.launch()
        let start = app.buttons["start.coach"]
        XCTAssertTrue(start.waitForExistence(timeout: 30), "The coach is not offered")
        start.tap()
        pickTheFirstLanguage(in: app)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 15), "The keyboard is not up")
        XCTAssertTrue(app.buttons["coach.trades.trade"].firstMatch.waitForExistence(timeout: 10), "No trade shows")

        let noTrade = app.buttons["coach.trades.notListed"].firstMatch
        let keyboard = app.keyboards.firstMatch
        for _ in 0..<10 where keyboard.exists || !noTrade.exists || noTrade.frame.maxY > app.frame.maxY - 44 {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -200)),
                       withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5), "A drag left the keyboard up")
        noTrade.tap()
        XCTAssertTrue(app.buttons["coach.skip"].firstMatch.waitForExistence(timeout: 10), "The questions did not start")
    }

    /// The questions left halfway are said on the first screen, after a new launch too: Resume goes on from the
    /// answers, and Delete asks first, then the coach starts from nothing.
    @MainActor
    func testQuestionsLeftHalfwayAreTakenUpAgainOrDeleted() {
        let app = XCUIApplication()
        app.launchArguments += [
            "-PrestoCVNextStorage", "coach-\(UUID().uuidString)", "-PrestoCVNextReadyDesigns",
            "-PrestoCVNextTrades", "empty",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_GB"
        ]
        app.launch()
        let start = app.buttons["start.coach"]
        XCTAssertTrue(start.waitForExistence(timeout: 30), "The coach is not offered")
        XCTAssertFalse(app.buttons["coach.unfinished.resume"].exists, "Nothing was left halfway")
        start.tap()
        pickTheFirstLanguage(in: app)
        let noTrade = app.buttons["coach.trades.notListed"].firstMatch
        XCTAssertTrue(noTrade.waitForExistence(timeout: 15), "The search of the trade did not open")
        noTrade.tap()
        XCTAssertTrue(app.buttons["coach.skip"].firstMatch.waitForExistence(timeout: 15), "The questions did not start")
        let field = field(in: app)
        XCTAssertTrue(field.waitForExistence(timeout: 15), "The chat did not open")
        field.tap()
        field.typeText("Marta Blu")
        app.buttons["coach.send"].firstMatch.tap()
        let answer = app.buttons["Marta Blu"].firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 10), "The answer is not in the chat")
        app.buttons["coach.close"].firstMatch.tap()

        let resume = app.buttons["coach.unfinished.resume"].firstMatch
        XCTAssertTrue(resume.waitForExistence(timeout: 10), "No notice after the chat closed")
        app.terminate()
        app.launch()
        XCTAssertTrue(resume.waitForExistence(timeout: 30), "No notice after a new launch")
        resume.tap()
        XCTAssertTrue(answer.waitForExistence(timeout: 15), "The chat did not go on from the answer")
        XCTAssertFalse(noTrade.exists, "The search came before the question left open")
        app.buttons["coach.close"].firstMatch.tap()

        let delete = app.buttons["coach.unfinished.delete"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 10), "No notice after the chat closed again")
        delete.tap()
        let confirm = app.buttons.matching(NSPredicate(
            format: "label == %@ AND identifier != %@", "Delete the answers", "coach.unfinished.delete")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 10), "Delete does not ask first")
        confirm.tap()
        XCTAssertTrue(resume.waitForNonExistence(timeout: 10), "The notice stayed")
        start.tap()
        XCTAssertTrue(app.buttons["coach.language"].firstMatch.waitForExistence(timeout: 15),
                      "The coach did not start from its first question")
        XCTAssertFalse(answer.exists, "The answers came back")
    }

    // MARK: Helpers

    /// Answers the first question of a new chat, the language of the CV, with the app's own.
    @MainActor
    private func pickTheFirstLanguage(in app: XCUIApplication) {
        let language = app.buttons["coach.language"].firstMatch
        XCTAssertTrue(language.waitForExistence(timeout: 15), "The chat does not ask for the language")
        language.tap()
    }

    /// The field where an answer is written: a text view, since it wraps, or a text field.
    @MainActor
    private func field(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "elementType IN %@", [
            XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue
        ])).firstMatch
    }

    /// The room of the messages, between the bar at the top and the field at the bottom.
    @MainActor
    private func room(in app: XCUIApplication) -> ClosedRange<CGFloat> {
        let field = field(in: app)
        let top = app.buttons["coach.skip"].firstMatch.frame.maxY
        return top...max(top, field.frame.minY)
    }

    /// Whether a line's height of the element at least lies in the room of the messages.
    @MainActor
    private func isInSight(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        let room = room(in: app)
        let frame = element.frame
        return min(frame.maxY, room.upperBound) - max(frame.minY, room.lowerBound) >= 44
    }

    /// Drags the messages in short steps until the middle of the element lies in their room.
    @MainActor
    private func bring(_ element: XCUIElement, named name: String, in app: XCUIApplication) {
        for _ in 0..<20 {
            let room = room(in: app)
            let middle = element.frame.midY
            if room.contains(middle) { return }
            let from = app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: app.frame.width - 12, dy: (room.lowerBound + room.upperBound) / 2))
            let step: CGFloat = middle > room.upperBound ? -100 : 100
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: step)),
                       withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTFail("\(name) did not come into the room of the messages: \(element.frame), \(room(in: app))")
    }
}
