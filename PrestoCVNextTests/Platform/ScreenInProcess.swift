#if os(iOS)
@testable import PrestoCV
import PrestoCVComposition
import PrestoCVPresentation
import SwiftUI
import Testing
import UIKit

/// A screen of the app, made by the app's own composition and shown in a window of the process the tests run in: read
/// by the names VoiceOver reaches, and tapped by them, with no second process to launch and to ask. A sheet or an alert
/// over the screen is what is read and tapped while it shows. It shows neither gestures, nor the keyboard, nor a system
/// sheet: those stay with the UI tests.
@MainActor
final class ScreenInProcess {
    let window: UIWindow
    private let letTheTreeGo: () -> Void
    private var toldOfTheKeyboard = false

    /// Shows `screen` in a window taller than a device, so that a form lays out all its rows with no scrolling.
    private init<Screen: View>(_ screen: Screen, in shape: ScreenShape) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        letTheTreeGo = try await VoiceOverTree.turnOn()
        window = UIWindow(windowScene: scene)
        shape.fit(window)
        window.rootViewController = UIHostingController(rootView: screen)
        // A sheet takes half a second to come and to go: ten times as fast, in this window only
        window.layer.speed = 10
        window.showForTheTest()
    }

    /// Shows `screen` while `body` runs, and closes its window when it ends, also by an error.
    static func show<Screen: View>(
        _ screen: Screen, in shape: ScreenShape = .phone, _ body: (ScreenInProcess) async throws -> Void
    ) async throws {
        let shown = try await ScreenInProcess(screen, in: shape)
        defer { shown.close() }
        try await body(shown)
    }

    /// The composition the app launches with on an empty store of its own, the store's tips answering as `tips` says.
    static func composition(tips: String) async throws -> Composition {
        try await composition(["-PrestoCVNextEmptyStorage", "-PrestoCVNextTips", tips])
    }

    /// The composition the app launches with under the launch arguments of `fixtures`, which name the store it opens.
    static func composition(
        _ fixtures: [String], mail: any MailAvailability = SystemMailAvailability()
    ) async throws -> Composition {
        let state = await Composition.launch(
            arguments: ["PrestoCV", "-PrestoCVNextReadyDesigns"] + fixtures, settlement: TraceSettlement(),
            backgroundTime: SystemBackgroundTime(), mail: mail, scanning: SystemDocumentScanning())
        guard case .ready(let composition) = state else {
            throw LaunchFailed(state: "\(state)")
        }
        return composition
    }

    struct LaunchFailed: Error {
        let state: String
    }

    /// The names VoiceOver reaches now, from the top of the screen, or of the sheet or alert over it.
    var names: [String] {
        VoiceOverTree.names(under: front)
    }

    /// What the person can reach: the sheet or the alert that came last, else the screen.
    var front: UIView {
        frontController?.view ?? window
    }

    var frontController: UIViewController? {
        var top = window.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        if top !== window.rootViewController { expectTheKeyboard() }
        return top
    }

    /// Fails a test that shows a sheet or an alert without the keyboard to itself: as it closes, UIKit would put the
    /// cursor back in a field that a test beside it has left (`keyboardToItself`). Told once for each screen.
    private func expectTheKeyboard() {
        guard !UIWindow.testHasTheKeyboard, !toldOfTheKeyboard else { return }
        toldOfTheKeyboard = true
        Issue.record("A test that opens a sheet or an alert has the trait .keyboardToItself")
    }

    /// Waits until VoiceOver reaches a name that starts with `start`: a row reads its name first, then its value.
    func wait(for start: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try await wait("\(start) shows", sourceLocation: sourceLocation) { self.shows(start) }
    }

    /// Waits until `condition` holds, `seconds` at most; a wait that ends without it tells what the screen reads.
    func wait(
        _ what: @autoclosure () -> String, seconds: Int = 5, sourceLocation: SourceLocation = #_sourceLocation,
        until condition: () -> Bool
    ) async throws {
        for _ in 0..<(seconds * 40) {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(25))
        }
        try #require(condition(), "\(what()); the screen reads \(names)", sourceLocation: sourceLocation)
    }

    /// Checks that `condition` holds for half a second on end: what must not come could still be on its way.
    func stays(
        _ what: String, sourceLocation: SourceLocation = #_sourceLocation, while condition: () -> Bool
    ) async throws {
        for _ in 0..<20 {
            try #require(condition(), "\(what); the screen reads \(names)", sourceLocation: sourceLocation)
            try await Task.sleep(for: .milliseconds(25))
        }
    }

    func shows(_ start: String) -> Bool {
        element(start) != nil
    }

    /// Whether the row whose name starts with `start` can be chosen; false when there is none.
    func isEnabled(_ start: String) -> Bool {
        guard let element = element(start) else { return false }
        return !element.accessibilityTraits.contains(.notEnabled)
    }

    /// Chooses the row whose name starts with `start`, as VoiceOver's double tap does.
    func tap(_ start: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        if let alert = frontController as? UIAlertController {
            return try answer(alert, with: start, sourceLocation: sourceLocation)
        }
        let element = try #require(
            element(start), "\(start) is there to tap; the screen reads \(names)", sourceLocation: sourceLocation)
        try tap(element, called: start, sourceLocation: sourceLocation)
    }

    /// Waits for the element with this whole name to take a tap, and taps it: "Export" also starts "Export PDF", and
    /// "Import" starts the title "Import a CV".
    func tap(exactly name: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try await wait("\(name) takes a tap", sourceLocation: sourceLocation) {
            guard let element = VoiceOverTree.element(named: name, under: front) else { return false }
            return !element.accessibilityTraits.contains(.notEnabled)
        }
        let element = try #require(
            VoiceOverTree.element(named: name, under: front), sourceLocation: sourceLocation)
        try tap(element, called: name, sourceLocation: sourceLocation)
    }

    private func tap(_ element: NSObject, called start: String, sourceLocation: SourceLocation) throws {
        if element.accessibilityActivate() { return }
        // A bar button with a symbol refuses VoiceOver's tap in this window, so its control gets the finger's
        let control = try #require(
            enclosingControl(of: element), "\(start) takes the tap", sourceLocation: sourceLocation)
        control.sendActions(for: .primaryActionTriggered)
    }

    /// The control that holds an element, or is it; nil when none does.
    func enclosingControl(of element: NSObject) -> UIControl? {
        var node: NSObject? = element
        while let current = node {
            if let control = current as? UIControl { return control }
            let container = (current as? UIAccessibilityElement)?.accessibilityContainer as? NSObject
            node = (current as? UIView)?.superview ?? container
        }
        return nil
    }

    /// Chooses a button of an alert. Its buttons answer only a finger, so this calls what the finger's lift calls: the
    /// alert closes, then runs the button's action. The method is UIKit's own, not a public one; it is for tests only.
    /// Only for a test that has the keyboard to itself: UIKit can move the cursor as an alert comes and goes,
    /// and must not do so while another test types.
    func answer(_ alert: UIAlertController, with title: String, sourceLocation: SourceLocation) throws {
        try #require(
            UIWindow.testHasTheKeyboard, "A test that answers an alert has the trait .keyboardToItself",
            sourceLocation: sourceLocation)
        let action = try #require(
            alert.actions.first { $0.title == title }, "The alert offers \(title); it reads \(names)",
            sourceLocation: sourceLocation)
        let choose = NSSelectorFromString("_dismissWithAction:")
        try #require(alert.responds(to: choose), "An alert takes an answer", sourceLocation: sourceLocation)
        alert.perform(choose, with: action)
    }

    func element(_ start: String) -> NSObject? {
        // The whole name first: "Remove the old copies" also starts the question it asks
        VoiceOverTree.element(named: start, under: front) ?? VoiceOverTree.element(startingWith: start, under: front)
    }

    /// The language VoiceOver reads the element called `name` in, from its start or from the last `part` of it; nil for
    /// that of the device.
    func voice(of name: String, at part: String? = nil) -> String? {
        guard let label = element(name)?.accessibilityAttributedLabel else { return nil }
        let place = part.map { (label.string as NSString).range(of: $0, options: .backwards).location } ?? 0
        guard place < label.length else { return nil }
        let tag = label.attribute(.accessibilitySpeechLanguage, at: place, effectiveRange: nil) as? String
        return tag.map { String($0.prefix { $0 != "-" }) }
    }

    private func close() {
        window.isHidden = true
        window.rootViewController = nil
        letTheTreeGo()
    }
}
#endif
