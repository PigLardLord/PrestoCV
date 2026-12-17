#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

/// What the rows of the editor (`EntryRow` draws them with `PageRow`) show in each appearance, drawn in a window of the
/// test's own, so that dark mode is drawn whatever the simulator's setting is (#622). A row that opens a page reads as text: no pixel of it is the accent.
@MainActor
@Suite("PageRowColour")
struct PageRowColourTests {
    @Test(
        "A row's title, line, level and arrow carry no colour in either appearance",
        arguments: [UIUserInterfaceStyle.light, .dark]
    )
    func rowReadsAsText(style: UIUserInterfaceStyle) throws {
        let row = PageRow(
            title: "Site foreman · Maasbouw",
            line: "2019 – 2023 · Rotterdam",
            level: Text(verbatim: "Native"),
            action: {}
        )
        let pixels = try Pixels(of: Form { row }, in: style)

        #expect(
            pixels.mostColourful.chroma < 0.12,
            "A row of the editor shows a colour in \(style.name): \(pixels.mostColourful.hex), as a button does."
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
