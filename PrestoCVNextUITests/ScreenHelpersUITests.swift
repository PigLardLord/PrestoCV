import UIKit
import XCTest

/// The helpers the screens' tests share to scroll the form and to say where an element lies (5-15c): `place(in:)` reads
/// where the middle of an element is against the window, `canBeTapped(in:)` adds that a tap would reach it,
/// `tapRoom(in:)` is the part of the form a tap lands on, clear of the bar, the band the system keeps at the window's
/// bottom edge, the keyboard and the Done button over it, and `scrollForm` fails the test where it cannot bring the
/// element into that room.
final class ScreenHelpersUITests: RuntimeIssueFailingTestCase {

    private let engineer = (identity: "6B1F6C1E-1B8C-4C1B-9D55-1F3B2C8B7A01", title: "Backend Engineer")

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
        try await super.tearDown()
    }

    // MARK: Tests

    /// A test ended by its time allowance never runs its `tearDown`, so the next one on the same simulator starts with
    /// the device as that test left it: the shared set-up is what puts it upright.
    func testSetUpPutsADeviceLeftOnItsSideUpright() async throws {
        XCTAssertTrue(ranSharedSetUp, "XCTest ran the shared set-up before this test")
        await MainActor.run { XCUIDevice.shared.orientation = .landscapeLeft }
        try await setUp()
        let size = await MainActor.run {
            let app = XCUIApplication()
            app.launch()
            return app.windows.firstMatch.frame.size
        }
        XCTAssertGreaterThan(size.height, size.width, "The app opens upright")
    }

    /// With the keyboard up, a field the form brings into view lies in the room the form leaves for a tap, clear of the
    /// keyboard and of the Done button over it where they show (a simulator with a hardware keyboard shows none), and a
    /// tap on it gives it the keyboard. XCTest's own `isHittable` said yes for the field under the Done button's strip,
    /// where the tap reached nothing.
    ///
    /// Without the keyboard, before it, the same field is brought inside the window, below the bar. An iPad is on its
    /// side: upright, its screen holds the whole page even at the largest text size, and nothing scrolls.
    @MainActor
    func testAnElementThatFitsIsWhollyBetweenTheBarAndTheKeyboard() throws {
        let app = try launchAndOpen(largestText: true)
        app.openDetails()
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCTAssertTrue(app.turn(to: .landscapeLeft), "The app turns to landscape")
        }
        XCTAssertFalse(app.keyboards.firstMatch.exists, "The page opens with the keyboard down")
        let website = app.textInput("editor.field.website")
        let bar = app.navigationBars.firstMatch
        XCTAssertFalse(website.exists && website.canBeTapped(in: app), "The field needs a drag to come into reach")
        app.scrollForm(until: website, named: "The website")
        XCTAssertEqual(website.place(in: app), .inside, "The field is inside the window")
        XCTAssertTrue(website.canBeTapped(in: app), "A tap reaches the field")
        XCTAssertGreaterThanOrEqual(website.frame.midY, bar.frame.maxY, "The field is not under the bar")

        let title = app.textInput("editor.field.title")
        app.scrollForm(until: title, named: "The title", forward: false)
        title.tap()
        XCTAssertTrue(title.waitUntilFocused(), "The first field takes the keyboard")

        app.scrollForm(until: website, named: "The website")

        XCTAssertEqual(website.place(in: app), .inside, "The field is inside the window")
        XCTAssertTrue(website.canBeTapped(in: app), "A tap reaches the field")
        XCTAssertGreaterThanOrEqual(website.frame.midY, bar.frame.maxY, "The field is not under the bar")
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists {
            XCTAssertLessThan(website.frame.midY, keyboard.frame.minY, "The field is not under the keyboard")
        }
        let done = app.buttons["keyboard.done"]
        if done.exists, done.isHittable {
            XCTAssertLessThan(website.frame.midY, done.frame.minY, "The field is not under the Done button")
        }
        XCTAssertEqual(website.place(within: app.tapRoom(in: app.openForm)), .inside,
                       "The field lies in the room the form leaves for a tap")

        website.tap()
        XCTAssertTrue(website.waitUntilFocused(), "A tap on the field gives it the keyboard")
    }

    /// A button whose middle lies in the band along the window's bottom edge, where the home indicator sits, is not in
    /// the room for a tap: XCTest's `isHittable` says yes there, and a tap reaches nothing (the add button of the
    /// skills, its middle at y 866.7 of an 874 pt iPhone, added no row and brought no keyboard). `scrollForm` brings it
    /// up, where a tap adds a certification that takes the keyboard. The CV has a dozen on an iPad, so that the form is
    /// longer than its screen; two are enough on an iPhone, where each one more is a drag more.
    @MainActor
    func testAButtonInTheBandAtTheBottomEdgeIsOutOfTheRoomForATap() throws {
        let names = ["Welding", "Rigging", "Surveying", "Scaffolding", "Bricklaying", "Plastering", "Tiling", "Roofing",
                     "Glazing", "Joinery", "Paving", "Drywalling"]
        let count = UIDevice.current.userInterfaceIdiom == .pad ? names.count : 2
        let certifications = "[" + names.prefix(count).map {
            #"{"name":"\#($0)","issuer":"","description":""}"#
        }.joined(separator: ",") + "]"
        let json = XCUIApplication.storedCV(
            identity: engineer.identity, title: engineer.title, sections: ["certifications": certifications])
        let app = try XCUIApplication.seeded([(engineer.identity, json)], startsInFirst: true)
        app.launch()
        app.waitForForm(of: engineer.title)
        let add = app.buttons["editor.add.certifications"]
        app.scrollForm(until: add, named: "The add button of the certifications")

        let window = app.windows.firstMatch.frame
        // 34 pt: the home indicator's band on an iPhone upright, where the tap of the failing run went
        bring(add, intoTheBandOf: 34, above: window.maxY, in: app)
        let room = app.tapRoom(in: app.openForm)
        XCTAssertEqual(add.place(within: room), .below,
                       "The middle of the button, at y \(add.frame.midY) of a window \(window.height) pt high, lies "
                       + "below the room for a tap, from \(room.minY) to \(room.maxY)")

        app.scrollForm(until: add, named: "The add button of the certifications")
        add.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 30),
                      "A tap adds a certification that takes the keyboard")
    }

    /// A scroll that ends without the element where a tap lands on it fails the test, instead of letting the next tap
    /// land elsewhere. An element that is not in the app is nowhere, and no tap reaches it.
    @MainActor
    func testAScrollThatCannotReachTheElementFailsTheTest() throws {
        let app = try launchAndOpen(largestText: false)
        let missing = app.buttons["An element that is not in the app"]
        XCTAssertEqual(missing.place(in: app), .missing, "An element that is not there has no place")
        XCTAssertFalse(missing.canBeTapped(in: app), "A tap cannot reach it")

        // Only the failure of the scroll is expected: any other, as a drag that fails, fails the test
        let options = XCTExpectedFailure.Options()
        options.issueMatcher = { $0.compactDescription.contains("comes into view") }
        XCTExpectFailure("The element is not in the app", options: options) {
            app.scrollForm(until: missing, named: "The element", drags: 2)
        }
    }

    // MARK: Moving the form

    /// Drags the form until the middle of `element` lies in the band `height` pt high above `bottom`, the window's
    /// bottom edge. Each drag covers the whole way to the middle of the band, measured again before it, so a drag that
    /// glides on is made up for by the next one. An element the form no longer holds went below.
    @MainActor
    private func bring(_ element: XCUIElement, intoTheBandOf height: CGFloat, above bottom: CGFloat,
                       in app: XCUIApplication) {
        // The form does not move for the first points of a drag, which the gesture needs to begin
        let threshold: CGFloat = 14
        var middle: CGFloat { element.exists ? element.frame.midY : .infinity }
        for _ in 0..<12 {
            let now = middle
            if now > bottom - height, now < bottom { break }
            let gap = now.isFinite ? bottom - height / 2 - now : -200
            dragForm(by: gap > 0 ? gap + threshold : gap - threshold, in: app)
        }
        let now = middle
        XCTAssertTrue(now > bottom - height && now < bottom,
                      "The middle of the element comes within \(height) pt above \(bottom): it lies at \(now)")
    }

    /// One slow drag of the form by `distance`, down to show what lies above, in the room for a tap: from near its top
    /// when the drag goes down, from its middle when it goes up, and never out of that room. Held at the end, so the
    /// form does not glide on.
    @MainActor
    private func dragForm(by distance: CGFloat, in app: XCUIApplication) {
        let form = app.openForm
        let room = app.tapRoom(in: form)
        let frame = form.frame
        let start = distance > 0 ? room.minY + 40 : room.midY
        let end = min(max(start + distance, room.minY + 10), room.maxY - 10)
        let origin = form.coordinate(withNormalizedOffset: .zero)
        let from = origin.withOffset(CGVector(dx: frame.width / 2, dy: start - frame.minY))
        let to = origin.withOffset(CGVector(dx: frame.width / 2, dy: end - frame.minY))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
    }

    // MARK: Launching

    @MainActor
    private func launchAndOpen(largestText: Bool) throws -> XCUIApplication {
        let json = XCUIApplication.storedCV(identity: engineer.identity, title: engineer.title)
        let app = try XCUIApplication.seeded(
            [(engineer.identity, json)], largestText: largestText, startsInFirst: true)
        app.launch()
        app.waitForForm(of: engineer.title)
        return app
    }
}
