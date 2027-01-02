#if os(iOS)
import SwiftUI
import Testing
import UIKit

/// A bar that has just come back fades its buttons in, each in a holder that goes when the fade ends. A menu opened by
/// a test in that moment ended the process: the holder went while UIKit was animating to it (#1066).
@MainActor
@Suite("A test chooses in a menu once the menu's button is drawn at rest", .keyboardToItself)
struct ScreenInProcessMenuTests {
    @MainActor
    private final class Choices {
        var made: [String] = []
    }

    private struct BarWithAMenu: View {
        let choices: Choices

        var body: some View {
            NavigationStack {
                Text(verbatim: "Page").toolbar {
                    Menu {
                        Button { choices.made.append("Rename") } label: { Text(verbatim: "Rename") }
                    } label: {
                        Text(verbatim: "More")
                    }
                }
            }
        }
    }

    /// How a fade shows on what holds the button. The last one is run by Core Animation, as on iOS 26: the holder was
    /// drawn invisible, it is already set opaque, and only what is on the screen is not.
    enum Fade: CaseIterable {
        case seeThrough, scaled, blurred, animated

        @MainActor
        func put(on holder: UIView) throws {
            switch self {
            case .seeThrough: holder.alpha = 0.9
            case .scaled: holder.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
            case .blurred: holder.layer.filters = [try Self.blur(radius: 1)]
            case .animated:
                holder.alpha = 0
                CATransaction.flush()
                UIView.animate(withDuration: 1000) { holder.alpha = 1 }
            }
        }

        /// The end of a fade as iOS 26 leaves it: the blur stays, with no radius.
        @MainActor
        static func end(on holder: UIView) throws {
            holder.alpha = 1
            holder.transform = .identity
            holder.layer.filters = [try blur(radius: 0)]
            holder.layer.removeAllAnimations()
        }

        /// The blur the system's bars use, which UIKit does not offer by a type of its own.
        private static func blur(radius: Double) throws -> NSObject {
            let filters = try #require(NSClassFromString("CAFilter") as? NSObject.Type)
            let made = filters.perform(NSSelectorFromString("filterWithName:"), with: "gaussianBlur")
            let blur = try #require(made?.takeUnretainedValue() as? NSObject)
            blur.setValue("gaussianBlur", forKey: "name")
            blur.setValue(radius, forKey: "inputRadius")
            return blur
        }
    }

    @Test("The menu stays closed while its button fades in, and opens when it has", arguments: Fade.allCases)
    func waitsForTheFade(fade: Fade) async throws {
        let choices = Choices()
        try await ScreenInProcess.show(BarWithAMenu(choices: choices)) { screen in
            try await screen.wait(for: "More")
            let button = try #require(screen.element("More").flatMap(screen.menuControl(of:)))
            let holder = try #require(button.superview)
            try fade.put(on: holder)

            let choosing = Task { try await screen.choose("Rename", in: "More") }
            try await screen.stays("Nothing is chosen during the fade") { choices.made.isEmpty }
            try Fade.end(on: holder)
            try await choosing.value
            #expect(choices.made == ["Rename"])
        }
    }
}
#endif
