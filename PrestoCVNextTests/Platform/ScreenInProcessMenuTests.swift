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

    /// How a fade shows on what holds the button.
    enum Fade: CaseIterable {
        case seeThrough, moved, blurred

        @MainActor
        func put(on holder: UIView) {
            switch self {
            case .seeThrough: holder.alpha = 0.9
            case .moved: holder.layer.transform = CATransform3DMakeScale(0.9, 0.9, 1)
            case .blurred: holder.layer.filters = ["blur"]
            }
        }

        @MainActor
        static func end(on holder: UIView) {
            holder.alpha = 1
            holder.layer.transform = CATransform3DIdentity
            holder.layer.filters = nil
        }
    }

    @Test("The menu stays closed while its button fades in, and opens when it has", arguments: Fade.allCases)
    func waitsForTheFade(fade: Fade) async throws {
        let choices = Choices()
        try await ScreenInProcess.show(BarWithAMenu(choices: choices)) { screen in
            try await screen.wait(for: "More")
            let button = try #require(screen.element("More").flatMap(screen.menuControl(of:)))
            let holder = try #require(button.superview)
            fade.put(on: holder)

            let choosing = Task { try await screen.choose("Rename", in: "More") }
            try await screen.stays("Nothing is chosen during the fade") { choices.made.isEmpty }
            Fade.end(on: holder)
            try await choosing.value
            #expect(choices.made == ["Rename"])
        }
    }
}
#endif
