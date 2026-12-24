#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

/// What a row of a list shows in each appearance, drawn in a window of the test's own as `PageRowColourTests` draws a
/// row of the editor, in a list of the sidebar style as the CV list is (#694). The title, the line of detail and the
/// note read as text: no pixel of them is the accent, and they stand out from the ground.
@MainActor
@Suite("ListRowColour")
struct ListRowColourTests {
    @Test(
        "A row's title, detail and note carry no colour in either appearance",
        arguments: [UIUserInterfaceStyle.light, .dark]
    )
    func rowReadsAsText(style: UIUserInterfaceStyle) throws {
        let list = List {
            ListRow("Site foreman · Maasbouw", detail: "2019 – 2023 · Rotterdam", note: "list.delete.message",
                    status: nil)
        }
        .listStyle(.sidebar)
        let pixels = try Pixels(of: list, in: style)

        #expect(
            pixels.mostColourful.chroma < 0.12,
            "A row of a list shows a colour in \(style.name): \(pixels.mostColourful.hex), as a button does."
        )
        #expect(
            pixels.brightest - pixels.darkest > 0.5,
            "The row's text stands out from its background in \(style.name)."
        )
        if style == .dark {
            #expect(pixels.background < 0.3, "The window was drawn dark; its background is \(pixels.background).")
        }
    }
}
#endif
