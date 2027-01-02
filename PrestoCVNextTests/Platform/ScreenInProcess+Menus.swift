#if os(iOS)
import Testing
import UIKit

/// Choosing in a menu of a screen shown in process.
extension ScreenInProcess {
    /// Opens the menu whose name starts with `start`, and chooses `option` in it. A menu that opens takes the keyboard
    /// away, as a sheet does, so the test has the trait `.keyboardToItself`. The system draws the open menu where
    /// VoiceOver's tree of this window does not reach: its items are asked of the menu itself.
    func choose(
        _ option: String, in start: String, sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        var found: UIControl?
        try await wait("\(start) is a menu drawn at rest", sourceLocation: sourceLocation) {
            found = element(start).flatMap(menuControl(of:))
            return found.map(Self.isDrawnAtRest) ?? false
        }
        let button = try #require(found, sourceLocation: sourceLocation)
        let menu = try #require(
            button.contextMenuInteraction, "\(start) opens a menu", sourceLocation: sourceLocation)
        button.performPrimaryAction()
        var offered: [UIAction] = []
        try await wait(
            "\(start) offers \(option) among \(offered.map(\.title))", sourceLocation: sourceLocation
        ) {
            menu.updateVisibleMenu { visible in
                offered = Self.actions(of: visible)
                return visible
            }
            return offered.contains { $0.title == option }
        }
        let action = try #require(offered.first { $0.title == option }, sourceLocation: sourceLocation)
        menu.dismissMenu()
        try await wait("The menu closes", sourceLocation: sourceLocation) {
            self.window.rootViewController?.presentedViewController == nil
        }
        action.performWithSender(button, target: nil)
    }

    /// The control that opens the menu of `element`: the element itself or what holds it. The element of a menu with a
    /// label of the app names neither, so it is the control with a menu drawn where the element is.
    func menuControl(of element: NSObject) -> UIControl? {
        if let control = enclosingControl(of: element) { return control }
        let place = element.accessibilityFrame
        return Self.controls(under: front).first { control in
            control.contextMenuInteraction != nil
                && UIAccessibility.convertToScreenCoordinates(control.bounds, in: control)
                    .contains(CGPoint(x: place.midX, y: place.midY))
        }
    }

    /// Whether `control` has finished fading in: drawn at its own size, with everything that holds it opaque and sharp.
    /// A bar that has just come back draws its buttons in holders it then takes away, and UIKit ends the process when
    /// one goes while the menu opens (#1066).
    ///
    /// The whole way up to the window counts, not one holder alone: at rest a bar can keep two scales that undo each
    /// other, and a blur of radius zero. What is on the screen counts as well as what is set: a fade that Core
    /// Animation runs sets its last values as it starts.
    private static func isDrawnAtRest(_ control: UIControl) -> Bool {
        let drawn = control.convert(control.bounds, to: nil).size
        let own = control.bounds.size
        return abs(drawn.width - own.width) < 0.0001 && abs(drawn.height - own.height) < 0.0001
            && sequence(first: control.layer, next: \.superlayer).allSatisfy { layer in
                isOpaqueAndSharp(layer) && layer.presentation().map(isOpaqueAndSharp) ?? true
            }
    }

    private static func isOpaqueAndSharp(_ layer: CALayer) -> Bool {
        let blur = layer.value(forKeyPath: "filters.gaussianBlur.inputRadius") as? Double
        return layer.opacity == 1 && blur ?? 0 == 0
    }

    private static func controls(under view: UIView) -> [UIControl] {
        (view as? UIControl).map { [$0] } ?? view.subviews.flatMap(controls(under:))
    }

    /// The actions of `menu`, those of its sections and submenus too.
    static func actions(of menu: UIMenu) -> [UIAction] {
        menu.children.flatMap { child in
            (child as? UIAction).map { [$0] } ?? (child as? UIMenu).map(actions(of:)) ?? []
        }
    }
}
#endif
