#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

/// The selected row of a list of the sidebar style, drawn in a window of the test's own as `ListRowColourTests` draws a
/// row (#694): it stands on a light wash of the accent, never on the system's full fill, and its lines read as text.
@MainActor
@Suite("SelectionWash")
struct SelectionWashTests {
    @Test("The selected row stands on a light wash and its lines read", arguments: [UIUserInterfaceStyle.light, .dark])
    func theSelectedRowIsWashed(style: UIUserInterfaceStyle) throws {
        let washed = try Pixels(of: list(isSelected: true), in: style)
        let plain = try Pixels(of: list(isSelected: false), in: style)

        #expect(washed.mostColourful.chroma > plain.mostColourful.chroma + 0.03, "The selected row shows the accent")
        #expect(washed.mostColourful.chroma < 0.3, "The wash is light: \(washed.mostColourful.hex) in \(style.name)")
        #expect(washed.brightest - washed.darkest > 0.5, "The lines stand out from the wash in \(style.name)")
    }

    /// With no title, whose words are in the colour of text on any row: the grey of the lines under it would not reach
    /// 4.5 to 1 on the wash.
    @Test("The lines under the title are in the colour of text", arguments: [UIUserInterfaceStyle.light, .dark])
    func theLinesUnderTheTitleRead(style: UIUserInterfaceStyle) throws {
        let washed = try Pixels(of: list(isSelected: true, title: ""), in: style)

        if style == .light {
            #expect(washed.darkest < 0.25, "The lines are as dark as text: \(washed.darkest)")
        } else {
            #expect(washed.brightest > 0.75, "The lines are as bright as text: \(washed.brightest)")
        }
    }

    /// A CV opened from the list on an iPad, then the device turns dark, as at sunset: the wash stayed light under the
    /// white words of the row. The row is selected once the list is on screen: selected from the start, it followed the
    /// turn. The test sleeps and does not poll: a form that read the window's pixels while it waited passed on the code
    /// that had the defect.
    @Test("The wash of a row selected on screen turns dark with the device", .keyboardToItself)
    func theWashTurnsDark() async throws {
        let choice = Choice()
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = try Pixels.window(showing: ChoiceList(choice: choice), size: scene.screen.bounds.size, in: .light)
        defer { window.isHidden = true }
        try await Task.sleep(for: .seconds(1))
        choice.selected = 1
        try await Task.sleep(for: .seconds(1))
        #expect(try washed(window, as: .light), "The row takes the light wash")
        #expect(try Pixels(of: window).mostColourful.chroma < 0.3, "Its title is in the colour of text")

        window.overrideUserInterfaceStyle = .dark
        try await Task.sleep(for: .seconds(1.5))
        #expect(try washed(window, as: .dark), "The wash turns dark")
    }

    /// Whether the wash of `style` (`AccentWashFill`) covers a row, and the other one shows nowhere.
    private func washed(_ window: UIWindow, as style: UIUserInterfaceStyle) throws -> Bool {
        let pixels = try Pixels(of: window)
        let light = pixels.count { abs($0 - 0.88) < 0.04 && abs($1 - 0.95) < 0.04 && abs($2 - 0.94) < 0.04 }
        let dark = pixels.count { abs($0 - 0.07) < 0.05 && abs($1 - 0.2) < 0.04 && abs($2 - 0.18) < 0.04 }
        return style == .dark ? dark > 5000 && light < 500 : light > 5000 && dark < 500
    }

    @Observable
    final class Choice {
        var selected: Int?
    }

    private struct ChoiceList: View {
        @Bindable var choice: Choice

        var body: some View {
            List(selection: $choice.selected) {
                ForEach([1, 2], id: \.self) { row in
                    ListRow("Site foreman", detail: "2019 – 2023 · Rotterdam", note: nil, status: nil)
                        .tag(row)
                        .selectionWash(choice.selected == row)
                }
            }
            .listStyle(.sidebar)
        }
    }

    private func list(isSelected: Bool, title: String = "Site foreman") -> some View {
        List(selection: .constant(isSelected ? 1 : nil)) {
            ListRow(title, detail: "2019 – 2023 · Rotterdam", note: "list.delete.message", status: nil)
                .tag(1)
                .selectionWash(isSelected)
        }
        .listStyle(.sidebar)
    }
}
#endif
