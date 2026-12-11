#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

/// A status line keeps its mark and its words in each appearance, drawn in a window of the test's own as
/// `PageRowColourTests` draws a row: the mark of a problem is in colour, the mark of a piece of work that went
/// through is grey, and the words are drawn: a line with more words draws more than one of the same tone with fewer.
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
        try expectTheWords(of: .problem, in: style)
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
        try expectTheWords(of: .done, in: style)
    }

    /// The words are drawn: a status line with more words (`export.share.failed`) draws more pixels than one of the
    /// same tone with fewer (`export.done`). A line that drew its mark alone would draw as much with either.
    private func expectTheWords(of tone: Tone, in style: UIUserInterfaceStyle) throws {
        let fewer = try Pixels(of: StatusLine("export.done", tone: tone), in: style)
        let more = try Pixels(of: StatusLine("export.share.failed", tone: tone), in: style)
        let message = "A status line of tone `\(tone)` with more words draws `\(more.drawn)` pixels in "
            + "`\(style.name)`, one with fewer `\(fewer.drawn)`: the words are not drawn."

        #expect(more.drawn > fewer.drawn, Comment(rawValue: message))
    }
}
#endif
