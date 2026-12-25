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

    private func list(isSelected: Bool) -> some View {
        List(selection: .constant(isSelected ? 1 : nil)) {
            ListRow("Site foreman", detail: "2019 – 2023 · Rotterdam", note: "list.delete.message", status: nil)
                .tag(1)
                .selectionWash(isSelected)
        }
        .listStyle(.sidebar)
    }
}
#endif
