#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

/// What the rows of the examples sheet show in each appearance, drawn in a window of the test's own, so that dark mode
/// is drawn whatever the simulator's setting is (#633). An example's title and summary are the example's own text: no
/// pixel of them is the accent.
@MainActor
@Suite("ExamplesRowColour")
struct ExamplesRowColourTests {
    @Test(
        "An example's title and summary carry no colour in either appearance",
        arguments: [UIUserInterfaceStyle.light, .dark]
    )
    func rowReadsAsText(style: UIUserInterfaceStyle) throws {
        let list = List {
            Section {
                ExampleButton(title: "Site foreman", summary: "Ten years running building sites in the Netherlands.") {}
                ExampleButton(title: "Nurse", summary: "Night shifts on a surgical ward, three years.") {}
            }
        }
        let pixels = try Pixels(of: list, in: style)

        #expect(
            pixels.mostColourful.chroma < 0.12,
            "An example shows a colour in \(style.name): \(pixels.mostColourful.hex), as a button does."
        )
        #expect(
            pixels.brightest - pixels.darkest > 0.5,
            "The example's text stands out from its background in \(style.name)."
        )
        if style == .dark {
            #expect(pixels.background < 0.3, "The window was drawn dark; its background is \(pixels.background).")
        }
    }
}
#endif
