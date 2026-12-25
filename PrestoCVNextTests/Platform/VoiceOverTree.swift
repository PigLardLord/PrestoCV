#if os(iOS)
import Testing
import UIKit

/// The tree SwiftUI builds for VoiceOver, read in the app the tests run in.
@MainActor
enum VoiceOverTree {
    /// How many tests hold the tree on, and how the setting was before the first of them turned it on. Suites run at
    /// the same time: a test that put the setting back while another one still walked would leave that one no tree.
    private static var holders = 0
    private static var wasOn = false

    /// Turns the tree on and gives back how to let it go: once the last test that holds it lets it go, the setting is
    /// put back as it was. With no assistive technology on, SwiftUI builds no tree, and a walk finds no element. The
    /// switch is the one VoiceOver turns on, in the simulator's accessibility library; it is for tests only.
    ///
    /// Comes back once UIKit's own part of the tree is loaded, a fifth of a second after the first switch of a process.
    /// A bar button made before that keeps the name of its symbol, "selected" for a tick, in place of its words: a
    /// person who has VoiceOver on when the app starts never meets it.
    static func turnOn() async throws -> () -> Void {
        let root = ProcessInfo.processInfo.environment["IPHONE_SIMULATOR_ROOT"] ?? ""
        let library = try #require(dlopen(root + "/usr/lib/libAccessibility.dylib", RTLD_NOW), "The library opens")
        let turn = try #require(dlsym(library, "_AXSApplicationAccessibilitySetEnabled"), "The library turns it on")
        // Without knowing how it was, the setting could not be put back: the test stops before changing it
        let isOn = try #require(dlsym(library, "_AXSApplicationAccessibilityEnabled"), "The library tells if it is on")
        typealias IsOn = @convention(c) () -> Bool
        typealias Turn = @convention(c) (Bool) -> Void
        let wasOnNow = unsafeBitCast(isOn, to: IsOn.self)()
        let setOn = unsafeBitCast(turn, to: Turn.self)
        if holders == 0 {
            wasOn = wasOnNow
            setOn(true)
        }
        holders += 1
        let letGo: () -> Void = {
            VoiceOverTree.holders -= 1
            if VoiceOverTree.holders == 0 { setOn(VoiceOverTree.wasOn) }
        }
        do {
            try await waitForUIKitsPart(under: root)
        } catch {
            letGo()
            throw error
        }
        return letGo
    }

    /// Waits until the process has loaded what gives UIKit's controls their names, ten seconds at most.
    private static func waitForUIKitsPart(under root: String) async throws {
        let part = root + "/System/Library/AccessibilityBundles/UIKit.axbundle/UIKit"
        // Asks whether it is loaded, and never loads it
        func isLoaded() -> Bool { dlopen(part, RTLD_NOW | RTLD_NOLOAD) != nil }
        for _ in 0..<1000 {
            if isLoaded() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(isLoaded(), "UIKit's part of the tree loads")
    }

    /// The names of the elements VoiceOver reaches under `view`: a node hidden with its children is skipped, and an
    /// element is read as one stop, without going into it. Only the names: SwiftUI's elements give no identifier to
    /// this walk.
    static func names(under view: UIView) -> [String] {
        elements(under: view).map { $0.accessibilityLabel ?? "" }
    }

    /// The first element VoiceOver reaches under `view` with `name`, which a test activates as VoiceOver's double tap
    /// does (`accessibilityActivate()`); nil when VoiceOver reaches none.
    static func element(named name: String, under view: UIView) -> NSObject? {
        elements(under: view).first { $0.accessibilityLabel == name }
    }

    /// The first element VoiceOver reaches under `view` whose name starts with `start`, as a row that reads its name
    /// and then its value; nil when VoiceOver reaches none.
    static func element(startingWith start: String, under view: UIView) -> NSObject? {
        elements(under: view).first { ($0.accessibilityLabel ?? "").hasPrefix(start) }
    }

    /// The elements VoiceOver reaches under `view`, in the order it reads them.
    static func elements(under view: UIView) -> [NSObject] {
        var found: [NSObject] = []
        visit(view, into: &found)
        return found
    }

    private static func visit(_ node: NSObject, into found: inout [NSObject]) {
        guard !node.accessibilityElementsHidden else { return }
        if node.isAccessibilityElement {
            found.append(node)
            return
        }
        for child in children(of: node) {
            visit(child, into: &found)
        }
    }

    /// The children VoiceOver reads of a node: the elements it lists, else those it counts, else a view's subviews.
    /// A navigation bar is read through its subviews: in a sheet its list can hold the title alone, while its button
    /// is on the screen.
    static func children(of node: NSObject) -> [NSObject] {
        if let bar = node as? UINavigationBar { return bar.subviews }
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
#endif
