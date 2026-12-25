import XCTest

/// Where an element lies against the window of its app, read from its frame.
enum ScreenPlace: Equatable {
    /// Not in the tree, or with no frame yet: a form builds only the rows near the screen.
    case missing
    case above
    case below
    /// Off a side of the window: a column the screen does not show.
    case beside
    case inside
}

extension XCUIElement {
    /// Where the middle of this element lies against the window of `app`.
    @MainActor
    func place(in app: XCUIApplication) -> ScreenPlace {
        place(within: app.windows.firstMatch.frame)
    }

    /// Where the middle of this element lies against `room`, a part of the screen such as the room a form leaves for a
    /// tap (`XCUIApplication.tapRoom(in:)`).
    @MainActor
    func place(within room: CGRect) -> ScreenPlace {
        guard exists else { return .missing }
        let frame = self.frame
        guard !frame.isNull, !frame.isInfinite, !frame.isEmpty, !room.isNull, !room.isEmpty else { return .missing }
        if frame.midY < room.minY { return .above }
        if frame.midY > room.maxY { return .below }
        if frame.midX < room.minX || frame.midX > room.maxX { return .beside }
        return .inside
    }

    /// Whether a tap would reach this element now. Asked of an element whose frame lies off the screen, XCTest's own
    /// `isHittable` can find no point to try and stops the test ("Activation point invalid"): a row a form keeps past
    /// its edge once the screen turns. So it is asked only of an element whose middle is on the screen.
    ///
    /// It sees neither the keyboard nor the Done button over it: `isHittable` says yes for a field that lies under
    /// them, and a tap there does not reach the field. A field of the form is brought where a tap reaches it by
    /// `scrollForm`, which keeps to the room the form leaves for a tap.
    @MainActor
    func canBeTapped(in app: XCUIApplication) -> Bool {
        place(in: app) == .inside && isHittable
    }
}

extension XCUIApplication {
    /// The page of a row, while one is open: on a narrow screen a job, a study, a language, a certification and a
    /// profile open on a page of their own.
    @MainActor
    var entryPage: XCUIElement {
        descendants(matching: .any).matching(identifier: "editor.entry.page").firstMatch
    }

    /// The page of the personal details, while it is open: the card at the top of the form and the menu's Rename open
    /// it, on every screen (#696).
    @MainActor
    var detailsPage: XCUIElement {
        descendants(matching: .any).matching(identifier: "editor.details.page").firstMatch
    }

    /// The card at the top of the CV's form, with the person's name and how to reach them: the form's first row, which
    /// a test waits for to know the form is open.
    @MainActor
    var editorCard: XCUIElement {
        descendants(matching: .any).matching(identifier: "editor.card").firstMatch
    }

    /// The form on the screen: the page of a row or of the personal details while one is open, else the CV's form.
    @MainActor
    var openForm: XCUIElement {
        if entryPage.exists { return entryPage }
        if detailsPage.exists { return detailsPage }
        return descendants(matching: .any).matching(identifier: "shell.detail.opened").firstMatch
    }

    /// The save status where the person reads it: in the bar, or, where the bar cannot hold it, at the top of the open
    /// form. The form under a page keeps its own, which a test must not take.
    @MainActor
    var saveStatus: XCUIElement {
        let inTheBar = navigationBars.staticTexts["editor.status"].firstMatch
        return inTheBar.exists ? inTheBar : openForm.staticTexts["editor.status"]
    }

    /// Opens the page of the personal details from the card, which the form scrolls back to, and waits for the CV's
    /// name, its first field.
    @MainActor
    func openDetails(file: StaticString = #filePath, line: UInt = #line) {
        let card = editorCard
        XCTAssertTrue(card.waitForExistence(timeout: 30), "The form shows the card", file: file, line: line)
        scrollForm(until: card, named: "The card", forward: false, file: file, line: line)
        card.tap()
        XCTAssertTrue(
            textInput("editor.field.title").waitForExistence(timeout: 30), "The card opens the personal details",
            file: file, line: line)
    }

    /// Goes back from the page of the personal details to the CV's form.
    @MainActor
    func leaveDetailsPage(file: StaticString = #filePath, line: UInt = #line) {
        let page = detailsPage
        backButton.tap()
        XCTAssertTrue(page.waitForNonExistence(timeout: 30), "Back closes the page", file: file, line: line)
    }

    /// Whether the rows of `section` open on a page of their own here: a job, a study, a language, a certification and a
    /// profile do on a narrow screen. A skill and an interest stay in the form.
    @MainActor
    func opensOnAPage(_ section: String) -> Bool {
        ["experiences", "education", "languages", "certifications", "profiles"].contains(section)
            && windows.firstMatch.horizontalSizeClass == .compact
    }

    /// Closes a confirmation dialog without its action, and asserts that it closed within 30 s of the tap: by its Cancel
    /// where it has one, else by a tap outside it. On an iPhone a dialog asked from a button shows as a popover from that
    /// button, with no Cancel. The tap goes to the middle of the larger room above or below the popover, so the popover
    /// never covers it wherever its button sits. Asked from a sheet on an iPad, the tree holds three regions that dismiss,
    /// two of them three times the screen around it (#642): the room is measured on the screen only, and the region in
    /// front of the point takes the tap. `question` is a text of the dialog, which
    /// stands for the popover when the tree does not show one. When the question is still there 10 s after the tap, the
    /// test keeps what the screen held (the frames used, a screenshot, the app's tree, the system app's tree, each with
    /// its seconds after the tap), because the tap was once not delivered (#599), then waits for the rest of the 30 s.
    /// The capture has no time limit of its own: when it runs past the 30 s, the dialog passes if it is gone by the
    /// capture's end, and each part of the evidence is named with its seconds after the tap.
    @MainActor
    func cancelDialog(showing question: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let cancel = buttons["Cancel"]
        if cancel.exists {
            let deadline = Date().addingTimeInterval(30)
            cancel.tap()
            XCTAssertTrue(question.waitForNonExistence(timeout: max(0, deadline.timeIntervalSinceNow)),
                          "Cancel closes the dialog", file: file, line: line)
            return
        }
        let outside = otherElements.matching(identifier: "PopoverDismissRegion").firstMatch
        XCTAssertTrue(outside.waitForExistence(timeout: 5), "The dialog closes with a tap outside it", file: file,
                      line: line)
        let popover = popovers.firstMatch
        let fromPopover = popover.exists
        let dialog = fromPopover ? popover.frame : question.frame
        let origin = outside.frame.origin
        let region = outside.frame.intersection(windows.firstMatch.frame)
        let above = dialog.minY - region.minY
        let below = region.maxY - dialog.maxY
        XCTAssertGreaterThan(max(above, below), 44, "The dialog leaves room for a tap", file: file, line: line)
        let y = above > below ? region.minY + above / 2 : dialog.maxY + below / 2
        let deadline = Date().addingTimeInterval(30)
        outside.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: region.midX - origin.x, dy: y - origin.y)).tap()
        let tapped = Date()
        if question.waitForNonExistence(timeout: min(10, max(0, deadline.timeIntervalSinceNow))) { return }
        keepEvidenceOfAnOpenDialog(tap: CGPoint(x: region.midX, y: y), dialog: dialog, region: region,
                                   source: fromPopover ? "the popover" : "the question text", since: tapped)
        XCTAssertTrue(question.waitForNonExistence(timeout: max(0, deadline.timeIntervalSinceNow)),
                      "The dialog closes within 30 s of the tap outside it, or by the end of the capture",
                      file: file, line: line)
    }

    /// Attaches, to the test's result, what the app and the system held after a tap that did not close the dialog: the
    /// frames and the screenshot first, the two trees after (they are queries as slow as the one that took 27 s in the
    /// failing run), each named with its seconds after the tap.
    @MainActor
    private func keepEvidenceOfAnOpenDialog(tap: CGPoint, dialog: CGRect, region: CGRect, source: String,
                                            since tapped: Date) {
        XCTContext.runActivity(named: "The dialog stayed open after the tap outside it") { activity in
            func keep(_ attachment: XCTAttachment, _ name: String) {
                attachment.name = "\(name) (\(Self.seconds(since: tapped)) s after the tap)"
                attachment.lifetime = .keepAlways
                activity.add(attachment)
            }
            keep(XCTAttachment(string: "tap \(tap)\ndialog \(dialog), the frame of \(source)\nregion \(region)\n"
                + "state \(state.rawValue)"), "Tap, frames and state")
            keep(XCTAttachment(screenshot: XCUIScreen.main.screenshot()), "Screen")
            keep(XCTAttachment(string: debugDescription), "App tree")
            keep(XCTAttachment(string: XCUIApplication(bundleIdentifier: "com.apple.springboard").debugDescription),
                 "System app tree")
        }
    }

    private static func seconds(since date: Date) -> String {
        String(format: "%.1f", Date().timeIntervalSince(date))
    }

    /// Goes back from the page of a row to the CV's form, by the back button of the bar.
    @MainActor
    func leaveEntryPage(file: StaticString = #filePath, line: UInt = #line) {
        let page = entryPage
        backButton.tap()
        XCTAssertTrue(page.waitForNonExistence(timeout: 30), "Back closes the page", file: file, line: line)
    }

    /// The height of the band along the window's bottom edge that the system keeps for its own gesture, the swipe from
    /// the home indicator: a tap there reaches nothing in the app, while XCTest's `isHittable` says yes (on an 874 pt
    /// iPhone the add button of the skills, its middle at y 866.7, added no row). XCUITest tells neither the safe area
    /// nor where that band lies (XCTest and XCUIAutomation have no call for either), so the band is the smallest tap
    /// target, 44 pt: more than the 34 pt of the home indicator on an iPhone upright, and than the 20 or 21 pt on an
    /// iPad or on an iPhone on its side.
    static let systemGestureBand: CGFloat = 44

    /// The part of `area` where a tap lands on what lies in it: below the bar at its top, above the band the system
    /// keeps for its gesture at the window's bottom edge (`systemGestureBand`), and above the keyboard and the Done
    /// button over the keyboard. XCTest's `isHittable` sees none of them: on an iPhone with the keyboard up, a field
    /// whose middle lay under the Done button's strip read hittable, and a tap on it gave it no focus. With the keyboard
    /// up, the form's own frame ends at the bottom of that button, so the room ends at the button's top. With the
    /// keyboard down, the button stays in XCUITest's tree, folded away out of reach of a tap (`aboveTheKeyboard`), and
    /// takes no room. Null where no room is left.
    @MainActor
    func tapRoom(in area: XCUIElement) -> CGRect {
        let window = windows.firstMatch.frame
        let whole = area.exists ? window.intersection(area.frame) : window
        guard !whole.isNull, !whole.isEmpty else { return .null }
        var top = whole.minY
        var bottom = min(whole.maxY, window.maxY - Self.systemGestureBand)
        for bar in navigationBars.allElementsBoundByIndex where bar.exists {
            let frame = bar.frame
            // A bar over the area: not the bar of a column beside it, nor one off the screen
            guard frame.minX < whole.midX, frame.maxX > whole.midX, frame.midY > window.minY, frame.midY < whole.midY,
                  bar.isHittable
            else { continue }
            top = max(top, frame.maxY)
        }
        let keyboard = keyboards.firstMatch
        if keyboard.exists, !keyboard.frame.isEmpty {
            bottom = min(bottom, keyboard.frame.minY)
        }
        let done = buttons.matching(identifier: "keyboard.done").firstMatch
        if done.exists, done.isHittable, done.frame.midY > whole.midY {
            bottom = min(bottom, done.frame.minY)
        }
        guard bottom > top else { return .null }
        return CGRect(x: whole.minX, y: top, width: whole.width, height: bottom - top)
    }

    /// Scrolls the open form in steps shorter than the screen, so that no field is passed over, until the middle of
    /// the element lies in the room the form leaves for a tap (`tapRoom(in:)`) and a tap would reach it: on while it
    /// lies below the room, back while above, towards the middle of the room while something else covers it. One the
    /// form has not built is looked for `forward`, or back. The drag stays in the form, away from the list beside it.
    /// An element a bar holds, such as the save status under the CV's name while the bar can hold it (#696), stays on
    /// screen whatever the form's scroll: there is nothing to scroll. It gives up after `drags` drags.
    @MainActor
    func scrollForm(until element: XCUIElement, named name: String, forward: Bool = true, drags: Int = 15,
                    file: StaticString = #filePath, line: UInt = #line) {
        if isInABar(element) { return }
        for _ in 0..<drags {
            let room = tapRoom(in: openForm)
            let place = element.place(within: room)
            if place == .inside, element.isHittable { break }
            let on: Bool
            switch place {
            case .below: on = true
            case .above: on = false
            case .inside: on = element.frame.midY > room.midY
            case .missing, .beside: on = forward
            }
            dragForm(on: on)
        }
        let room = tapRoom(in: openForm)
        let place = element.place(within: room)
        XCTAssertTrue(place == .inside && element.isHittable,
                      "\(name) comes into view: \(Self.describe(place, against: room))", file: file, line: line)
    }

    /// Whether a bar holds the element, found by its identifier: no row of a form is in a bar.
    @MainActor
    private func isInABar(_ element: XCUIElement) -> Bool {
        guard element.exists, !element.identifier.isEmpty else { return false }
        return navigationBars.descendants(matching: .any).matching(identifier: element.identifier).firstMatch.exists
    }

    /// Where an element lies against the room for a tap, in words for a failure.
    private static func describe(_ place: ScreenPlace, against room: CGRect) -> String {
        // A null rectangle's edges are infinite, which no Int holds
        guard !room.isNull, !room.isEmpty else { return "the form leaves no room for a tap" }
        let span = "the room for a tap, from \(Int(room.minY)) to \(Int(room.maxY))"
        switch place {
        case .missing: return "it is not in the tree, or has no frame (\(span))"
        case .above: return "its middle lies above \(span)"
        case .below: return "its middle lies below \(span)"
        case .beside: return "its middle lies beside \(span)"
        case .inside: return "its middle lies in \(span), and a tap there does not reach it"
        }
    }

    /// Scrolls the open form in the same steps, on or back, until `shown` holds: for a place that "can be tapped" does
    /// not say, such as a whole field lying on the form.
    @MainActor
    func scrollForm(until shown: () -> Bool, named name: String, forward: Bool = true,
                    file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<15 {
            if shown() { break }
            dragForm(on: forward)
        }
        XCTAssertTrue(shown(), "\(name) comes into view", file: file, line: line)
    }

    /// One step of a scroll: a drag over three tenths of the form's height, up to go on, down to go back.
    @MainActor
    private func dragForm(on: Bool) {
        let form = openForm
        let low = form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        let high = form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        // Held at the end, so the form does not glide on
        (on ? low : high).press(forDuration: 0.05, thenDragTo: on ? high : low, withVelocity: .slow,
                                thenHoldForDuration: 0.2)
    }
}
