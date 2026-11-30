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

/// A view with the Done bar put above the keyboard, and a text beside it that VoiceOver always reaches.
private struct ViewWithTheBar: View {
    static let text = "The view under the bar"
    let shown: BarShown

    var body: some View {
        Text(verbatim: Self.text)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .aboveTheKeyboard(shown: shown.value) {
                KeyboardDoneBar("import.done") {}
            }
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

@Suite("aboveTheKeyboard: VoiceOver reaches the Done button only while the bar is shown")
@MainActor
struct AboveTheKeyboardTests {
    private let title: LocalizedStringResource = "import.done"

    /// Once the keyboard is down, the bar stays in the view, folded away: VoiceOver must not stop on a button that no
    /// tap reaches. UI tests cannot check it: XCUITest lists the folded button all the same.
    @Test("Shown, folded, shown again: VoiceOver finds the Done button, then not, then again")
    func voiceOverReachesDoneOnlyWhileShown() async throws {
        let restore = try VoiceOverTree.turnOn()
        defer { restore() }
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let shown = BarShown()
        let host = UIHostingController(rootView: ViewWithTheBar(shown: shown))
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.makeKeyAndVisible()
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

    // MARK: Reading the tree

    /// Walks the tree until `holds` is true of it, for five seconds at most: SwiftUI builds and changes the tree over
    /// the next passes of the main run loop. Gives back the last walk.
    private func walk(_ view: UIView, until holds: ([String]) -> Bool) async throws -> [String] {
        var names = VoiceOverTree.names(under: view)
        for _ in 0..<200 {
            if holds(names) { break }
            try await Task.sleep(for: .milliseconds(25))
            names = VoiceOverTree.names(under: view)
        }
        return names
    }

    /// Walks the tree for one second, as long as `holds` stays true of it: gives back the first walk where it is no
    /// longer true, or the last one.
    private func watch(_ view: UIView, while holds: ([String]) -> Bool) async throws -> [String] {
        var names = VoiceOverTree.names(under: view)
        for _ in 0..<40 {
            guard holds(names) else { break }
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
