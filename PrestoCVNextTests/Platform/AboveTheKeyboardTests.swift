#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

/// Whether the bar above the keyboard is shown, which the test changes as the focus would.
@MainActor
@Observable
private final class BarShown {
    var value = true
}

/// Whether the view has heard the test's own notice: from then on, it hears the keyboard's notices too.
@MainActor
private final class Heard {
    var value = false
}

/// How many times the view was told that the bar folded away.
@MainActor
private final class Folds {
    var count = 0
}

/// A view with the Done bar put above the keyboard, and a text beside it that VoiceOver always reaches.
private struct ViewWithTheBar: View {
    static let text = "The view under the bar"
    /// A notice of the tests only, which the view listens to beside the keyboard's.
    static let ping = Notification.Name("AboveTheKeyboardTests.ping")
    let shown: BarShown
    let heard: Heard
    let folds: Folds

    var body: some View {
        Text(verbatim: Self.text)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .aboveTheKeyboard(shown: shown.value) {
                KeyboardDoneBar("import.done") {}
            } folded: {
                folds.count += 1
            }
            .onReceive(NotificationCenter.default.publisher(for: Self.ping)) { _ in heard.value = true }
    }
}

/// The tree SwiftUI builds for VoiceOver, read in the app the tests run in.
@MainActor
private enum VoiceOverTree {
    /// Turns the tree on and gives back how to put the setting back as it was. With no assistive technology on,
    /// SwiftUI builds no tree, and a walk finds no element. The switch is the one VoiceOver turns on, in the
    /// simulator's accessibility library; it is for tests only.
    static func turnOn() throws -> () -> Void {
        let root = ProcessInfo.processInfo.environment["IPHONE_SIMULATOR_ROOT"] ?? ""
        let library = try #require(dlopen(root + "/usr/lib/libAccessibility.dylib", RTLD_NOW), "The library opens")
        let turn = try #require(dlsym(library, "_AXSApplicationAccessibilitySetEnabled"), "The library turns it on")
        // Without knowing how it was, the setting could not be put back: the test stops before changing it
        let isOn = try #require(dlsym(library, "_AXSApplicationAccessibilityEnabled"), "The library tells if it is on")
        typealias IsOn = @convention(c) () -> Bool
        typealias Turn = @convention(c) (Bool) -> Void
        let wasOn = unsafeBitCast(isOn, to: IsOn.self)()
        let setOn = unsafeBitCast(turn, to: Turn.self)
        setOn(true)
        return { setOn(wasOn) }
    }

    /// The names of the elements VoiceOver reaches under `view`: a node hidden with its children is skipped, and an
    /// element is read as one stop, without going into it. Only the names: SwiftUI's elements give no identifier to
    /// this walk.
    static func names(under view: UIView) -> [String] {
        var found: [String] = []
        visit(view, into: &found)
        return found
    }

    private static func visit(_ node: NSObject, into found: inout [String]) {
        guard !node.accessibilityElementsHidden else { return }
        if node.isAccessibilityElement {
            found.append(node.accessibilityLabel ?? "")
            return
        }
        for child in children(of: node) {
            visit(child, into: &found)
        }
    }

    /// The children VoiceOver reads of a node: the elements it lists, else those it counts, else a view's subviews.
    private static func children(of node: NSObject) -> [NSObject] {
        if let listed = node.accessibilityElements, !listed.isEmpty {
            return listed.compactMap { $0 as? NSObject }
        }
        let count = node.accessibilityElementCount()
        if count != NSNotFound, count > 0 {
            return (0..<count).compactMap { node.accessibilityElement(at: $0) as? NSObject }
        }
        return (node as? UIView)?.subviews ?? []
    }
}

/// One test at a time: the keyboard's notices go to every view on screen, so a test that posts them would keep the bar
/// of another test's view in place.
@Suite(
    "aboveTheKeyboard: VoiceOver reaches the Done button while the bar is shown or rides down with the keyboard",
    .serialized
)
@MainActor
struct AboveTheKeyboardTests {
    private let title: LocalizedStringResource = "import.done"

    /// Once the keyboard is down, the bar stays in the view, folded away: VoiceOver must not stop on a button that no
    /// tap reaches. UI tests cannot check it: XCUITest lists the folded button all the same.
    @Test("Shown, folded, shown again: VoiceOver finds the Done button, then not, then again")
    func voiceOverReachesDoneOnlyWhileShown() async throws {
        let restore = try VoiceOverTree.turnOn()
        defer { restore() }
        let shown = BarShown()
        let (host, window) = try await present(shown)
        defer { window.isHidden = true }

        let whileShown = try await walk(host.view) { done(in: $0) == 1 }
        #expect(done(in: whileShown) == 1, "While shown, VoiceOver reaches one Done button: \(whileShown)")

        shown.value = false
        let folded: ([String]) -> Bool = { done(in: $0) == 0 && $0.contains(ViewWithTheBar.text) }
        var whileFolded = try await walk(host.view, until: folded)
        if folded(whileFolded) {
            // Once the bar has folded, the button must stay out of reach, not only leave the tree for a moment
            whileFolded = try await watch(host.view, while: folded)
        }
        #expect(done(in: whileFolded) == 0, "Folded, VoiceOver does not reach Done: \(whileFolded)")
        #expect(whileFolded.contains(ViewWithTheBar.text), "Folded, the tree is still there: \(whileFolded)")

        shown.value = true
        let shownAgain = try await walk(host.view) { done(in: $0) == 1 }
        #expect(done(in: shownAgain) == 1, "Shown again, VoiceOver reaches Done: \(shownAgain)")
    }

    /// The view passes the keyboard's "will show" and "will hide" on: the focus leaves while the keyboard still rises,
    /// so its "did show" comes while it goes down; the bar stays through it and folds once the keyboard is down (#584).
    /// Had the view missed the "will show", the bar would fold as soon as the focus left; had it missed the
    /// "will hide", at that "did show". The test lets the view draw the bar not shown before posting the "did show":
    /// the view's listeners read `shown` as of the last draw, and a notice posted before it finds the bar still shown.
    @Test("The bar stays while the keyboard goes down, through a late did-show, and folds once it is down")
    func barStaysWhileTheKeyboardGoesDown() async throws {
        let restore = try VoiceOverTree.turnOn()
        defer { restore() }
        let shown = BarShown()
        let (host, window) = try await present(shown)
        defer { window.isHidden = true }
        let whileShown = try await walk(host.view) { done(in: $0) == 1 }
        #expect(done(in: whileShown) == 1, "While shown, VoiceOver reaches one Done button: \(whileShown)")
        post(UIResponder.keyboardWillShowNotification, in: window)

        shown.value = false
        post(UIResponder.keyboardWillHideNotification, in: window)
        let focusLeft = try await watch(host.view) { done(in: $0) == 1 }
        #expect(done(in: focusLeft) == 1, "As the focus leaves, the bar stays while the keyboard moves: \(focusLeft)")
        let goingDown = try await watch(host.view, doing: {
            post(UIResponder.keyboardDidShowNotification, in: window)
        }, while: { done(in: $0) == 1 })
        #expect(done(in: goingDown) == 1, "Through the late did-show, the bar stays: \(goingDown)")

        post(UIResponder.keyboardDidHideNotification, in: window)
        let down = try await walk(host.view) { done(in: $0) == 0 && $0.contains(ViewWithTheBar.text) }
        #expect(done(in: down) == 0, "Once the keyboard is down, the bar folds: \(down)")
    }

    /// The view passes the focus on: the keyboard's "will show" can come before SwiftUI gives the field the focus, so
    /// the bar, not shown at that notice, is shown over a rising keyboard; it stays while the keyboard goes down and
    /// folds once it is down (#584). Had the view missed the focus, the bar would count as shown over no keyboard and
    /// fold as soon as the focus left.
    @Test("The keyboard's will-show before the focus: the bar still stays while the keyboard goes down")
    func barStaysWhenTheKeyboardComesBeforeTheFocus() async throws {
        let restore = try VoiceOverTree.turnOn()
        defer { restore() }
        let shown = BarShown()
        shown.value = false
        let (host, window) = try await present(shown)
        defer { window.isHidden = true }
        post(UIResponder.keyboardWillShowNotification, in: window)

        shown.value = true
        let focused = try await walk(host.view) { done(in: $0) == 1 }
        #expect(done(in: focused) == 1, "With the focus, VoiceOver reaches Done: \(focused)")
        shown.value = false
        post(UIResponder.keyboardWillHideNotification, in: window)
        let goingDown = try await watch(host.view) { done(in: $0) == 1 }
        #expect(done(in: goingDown) == 1, "While the keyboard goes down, the bar stays: \(goingDown)")

        post(UIResponder.keyboardDidHideNotification, in: window)
        let down = try await walk(host.view) { done(in: $0) == 0 && $0.contains(ViewWithTheBar.text) }
        #expect(done(in: down) == 0, "Once the keyboard is down, the bar folds: \(down)")
    }

    /// The view passes the keyboard's "did show" on: when the focus moves to a field of another view, UIKit sends the
    /// keyboard's "will show" before the focus leaves this view, and the keyboard stays up; the bar stays until the
    /// "did show" that follows, and folds then, as nothing moves it any more (#584). Had the view missed the keyboard's
    /// notices, it would count the keyboard as down and fold the bar at once.
    @Test("The bar folds at the did-show of a keyboard kept up for another view's field")
    func barFoldsWhenTheKeyboardStaysUpForAnotherView() async throws {
        let restore = try VoiceOverTree.turnOn()
        defer { restore() }
        let shown = BarShown()
        let (host, window) = try await present(shown)
        defer { window.isHidden = true }
        // The keyboard goes down at the end, for the views of the app the tests run in
        defer { post(UIResponder.keyboardDidHideNotification, in: window) }
        let whileShown = try await walk(host.view) { done(in: $0) == 1 }
        #expect(done(in: whileShown) == 1, "While shown, VoiceOver reaches one Done button: \(whileShown)")
        post(UIResponder.keyboardWillShowNotification, in: window)
        post(UIResponder.keyboardDidShowNotification, in: window)

        post(UIResponder.keyboardWillShowNotification, in: window)
        shown.value = false
        let moving = try await watch(host.view) { done(in: $0) == 1 }
        #expect(done(in: moving) == 1, "Until the keyboard's did-show, the bar stays: \(moving)")

        let folded: ([String]) -> Bool = { done(in: $0) == 0 && $0.contains(ViewWithTheBar.text) }
        let afterDidShow = try await walk(host.view, doing: {
            post(UIResponder.keyboardDidShowNotification, in: window)
        }, until: folded)
        #expect(done(in: afterDidShow) == 0, "With the keyboard up and still, the bar folds: \(afterDidShow)")
        #expect(afterDidShow.contains(ViewWithTheBar.text), "Folded, the tree is still there: \(afterDidShow)")
    }

    /// The view is told when the bar has folded, so that VoiceOver's focus moves to the field Done closed only once
    /// the keyboard is down (#479). Told while the keyboard still went down, VoiceOver would be sent to a screen
    /// that still moves.
    @Test("The view is told the bar folded once the keyboard is down, not while it goes down")
    func foldedIsToldOnceTheKeyboardIsDown() async throws {
        let shown = BarShown()
        let (host, window) = try await present(shown)
        defer { window.isHidden = true }
        post(UIResponder.keyboardWillShowNotification, in: window)

        shown.value = false
        post(UIResponder.keyboardWillHideNotification, in: window)
        let goingDown = try await folds(of: host, staying: 0)
        #expect(goingDown == 0, "While the keyboard goes down, the bar has not folded, so the view is told nothing")

        post(UIResponder.keyboardDidHideNotification, in: window)
        let down = try await folds(of: host, reaching: 1)
        #expect(down == 1, "Once the keyboard is down, the view is told the bar folded, once")
    }

    /// With a hardware keyboard nothing goes down, so the bar folds as soon as it is not shown, and the view is told
    /// at once (#479).
    @Test("With no on-screen keyboard, the view is told the bar folded as soon as it is not shown")
    func foldedIsToldAtOnceWithNoKeyboard() async throws {
        let shown = BarShown()
        let (host, window) = try await present(shown)
        defer { window.isHidden = true }

        shown.value = false
        let told = try await folds(of: host, reaching: 1)

        #expect(told == 1, "With no keyboard to wait for, the view is told the bar folded, once")
    }

    // MARK: Showing the view

    /// Shows the view with the bar in a window of its own, and waits until the view hears notices; the caller hides the
    /// window when done. SwiftUI starts a view's `onReceive` listeners and runs its `onChange(initial:)` in an update
    /// after the one that first draws it: a keyboard notice posted before then reaches no one, and the tests then read
    /// a bar that missed it. The test's own notice is heard from the same update as the keyboard's.
    private func present(_ shown: BarShown) async throws -> (UIHostingController<ViewWithTheBar>, UIWindow) {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let heard = Heard()
        let host = UIHostingController(rootView: ViewWithTheBar(shown: shown, heard: heard, folds: Folds()))
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.makeKeyAndVisible()
        for _ in 0..<200 {
            NotificationCenter.default.post(name: ViewWithTheBar.ping, object: nil)
            if heard.value { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        if !heard.value { window.isHidden = true }
        try #require(heard.value, "Within five seconds, the view hears notices")
        return (host, window)
    }

    /// Posts one of the keyboard's notices as UIKit sends them, for a keyboard below the window: no safe area changes,
    /// and with no time to animate.
    private func post(_ name: Notification.Name, in window: UIWindow) {
        let below = CGRect(x: 0, y: window.bounds.maxY, width: window.bounds.width, height: 300)
        NotificationCenter.default.post(name: name, object: nil, userInfo: [
            UIResponder.keyboardFrameBeginUserInfoKey: NSValue(cgRect: below),
            UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: below),
            UIResponder.keyboardAnimationDurationUserInfoKey: 0.0,
            UIResponder.keyboardAnimationCurveUserInfoKey: UIView.AnimationCurve.easeInOut.rawValue,
            UIResponder.keyboardIsLocalUserInfoKey: true,
        ])
    }

    /// Waits until the view has been told the bar folded `count` times, for five seconds at most: SwiftUI runs the
    /// view's `onChange` in a later pass of the main run loop. Gives back how many times it was told.
    private func folds(of host: UIHostingController<ViewWithTheBar>, reaching count: Int) async throws -> Int {
        for _ in 0..<200 {
            if host.rootView.folds.count >= count { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        return host.rootView.folds.count
    }

    /// Watches for one second that the view is told of no fold beyond `count`. Gives back how many times it was told.
    private func folds(of host: UIHostingController<ViewWithTheBar>, staying count: Int) async throws -> Int {
        for _ in 0..<40 {
            guard host.rootView.folds.count == count else { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        return host.rootView.folds.count
    }

    // MARK: Reading the tree

    /// Walks the tree until `holds` is true of it, for five seconds at most: SwiftUI builds and changes the tree over
    /// the next passes of the main run loop. Gives back the last walk.
    private func walk(_ view: UIView, until holds: ([String]) -> Bool) async throws -> [String] {
        try await walk(view, doing: {}, until: holds)
    }

    /// Walks the tree as `walk(_:until:)` does, doing `step` before each new walk.
    private func walk(
        _ view: UIView, doing step: () -> Void, until holds: ([String]) -> Bool
    ) async throws -> [String] {
        var names = VoiceOverTree.names(under: view)
        for _ in 0..<200 {
            if holds(names) { break }
            step()
            try await Task.sleep(for: .milliseconds(25))
            names = VoiceOverTree.names(under: view)
        }
        return names
    }

    /// Walks the tree for one second, as long as `holds` stays true of it: gives back the first walk where it is no
    /// longer true, or the last one.
    private func watch(_ view: UIView, while holds: ([String]) -> Bool) async throws -> [String] {
        try await watch(view, doing: {}, while: holds)
    }

    /// Watches the tree as `watch(_:while:)` does, doing `step` before each new walk.
    private func watch(
        _ view: UIView, doing step: () -> Void, while holds: ([String]) -> Bool
    ) async throws -> [String] {
        var names = VoiceOverTree.names(under: view)
        for _ in 0..<40 {
            guard holds(names) else { break }
            step()
            try await Task.sleep(for: .milliseconds(25))
            names = VoiceOverTree.names(under: view)
        }
        return names
    }

    /// How many Done buttons VoiceOver reaches, by their words.
    private func done(in names: [String]) -> Int {
        let words = String(localized: title)
        return names.filter { $0 == words }.count
    }
}
#endif
