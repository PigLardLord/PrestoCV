#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

/// A status line keeps its mark and its words in each appearance, drawn in a window of the test's own as
/// `PageRowColourTests` draws a row: the mark of a problem is in colour, the mark of a piece of work that went
/// through is grey, and the line is drawn (its brightest and its darkest pixel differ).
@MainActor
@Suite("StatusLine")
struct StatusLineTests {
    @Test(
        "A status line of tone problem shows its mark in colour, and its words",
        arguments: [UIUserInterfaceStyle.light, .dark]
    )
    func problemShowsItsColour(style: UIUserInterfaceStyle) throws {
        let pixels = try Pixels(of: StatusLine("list.row.incomplete", tone: .problem), in: style)

        #expect(
            pixels.mostColourful.chroma > 0.12,
            "A status line of tone `problem` shows `\(pixels.mostColourful.hex)` in `\(style.name)`."
        )
        #expect(pixels.brightest > pixels.darkest, "Nothing of the line is drawn in \(style.name).")
    }

    @Test(
        "A status line of tone done shows no colour, and its words",
        arguments: [UIUserInterfaceStyle.light, .dark]
    )
    func doneShowsNoColour(style: UIUserInterfaceStyle) throws {
        let pixels = try Pixels(of: StatusLine("list.row.incomplete", tone: .done), in: style)

        #expect(
            pixels.mostColourful.chroma < 0.12,
            "A status line of tone `done` shows `\(pixels.mostColourful.hex)` in `\(style.name)`."
        )
        #expect(pixels.brightest > pixels.darkest, "Nothing of the line is drawn in \(style.name).")
    }
}
#endif
