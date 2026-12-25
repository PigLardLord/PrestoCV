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
