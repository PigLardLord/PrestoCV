import SwiftUI
import Testing
@testable import PrestoCV

/// The buttons with a bezel in the content (#643, HIG: Buttons, Layout): a way that drops what the person made takes the
/// destructive role, which the system draws red; and each is Apple's large button, about 50 points tall at the default
/// text size, never under the smallest tap target, growing with the text.
@Suite("Action buttons: the role of each emphasis, and Apple's large size at every text size")
@MainActor
struct ActionButtonTests {

    @Test("Only a way that drops what the person made takes the destructive role", arguments: [
        (ButtonEmphasis.destructive, ButtonRole?.some(.destructive)),
        (.preferred, nil),
        (.standard, nil),
    ])
    func role(_ emphasis: ButtonEmphasis, _ expected: ButtonRole?) {
        #expect(emphasis.role == expected)
    }

    #if os(iOS)
    /// The height of Apple's large button at the default text size, about 50 points.
    private static let large: ClosedRange<CGFloat> = 44...56
    private static let emphases: [ButtonEmphasis] = [.preferred, .standard, .destructive]

    /// The large buttons of the design system, each with a title the app shows on one line: one of each emphasis, and
    /// the main action of a screen, as wide as its column.
    private func buttons() -> [(name: String, view: AnyView)] {
        Self.emphases.map { emphasis -> (name: String, view: AnyView) in
            (name: "\(emphasis)", view: AnyView(ActionButton("editor.action.saveAsCopy", emphasis: emphasis) {}))
        } + [(name: "primary", view: AnyView(PrimaryButton("start.import") {}))]
    }

    /// The height the view takes in a column as wide as an iPhone's, at the text size given, as its parent sees it.
    private func height(of view: AnyView, at size: DynamicTypeSize) throws -> CGFloat {
        let renderer = ImageRenderer(content: view.dynamicTypeSize(size))
        renderer.proposedSize = ProposedViewSize(width: 360, height: nil)
        var laidOut: CGSize?
        renderer.render { size, _ in laidOut = size }
        return try #require(laidOut, "The renderer laid the button out").height
    }

    @Test("A large button is never under the smallest tap target, at any text size", arguments: DynamicTypeSize.allCases)
    func neverUnderTheTapTarget(_ size: DynamicTypeSize) throws {
        for button in buttons() {
            let height = try height(of: button.view, at: size)
            #expect(height >= TapTarget.minimumHeight, "\(button.name) at \(size): \(height) points")
        }
    }

    @Test("At the default text size a large button is Apple's large button, about 50 points tall")
    func appleLargeAtTheDefaultSize() throws {
        for button in buttons() {
            let height = try height(of: button.view, at: .large)
            #expect(Self.large.contains(height), "\(button.name): \(height) points")
        }
    }

    @Test("A large button grows with the text: taller at the largest size than at the default")
    func growsWithTheText() throws {
        for button in buttons() {
            let normal = try height(of: button.view, at: .large)
            let largest = try height(of: button.view, at: .accessibility5)
            #expect(largest > normal, "\(button.name): \(normal) points, then \(largest)")
        }
    }
    #endif
}
