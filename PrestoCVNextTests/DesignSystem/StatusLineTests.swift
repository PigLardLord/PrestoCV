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

    /// Where a status line stands: in the CV list, which is the sidebar of a split view, or on a page, as the lines
    /// of the export do.
    enum Place: CaseIterable, CustomStringConvertible {
        case sidebarList
        case page

        var description: String { self == .sidebarList ? "a sidebar list" : "a page" }
    }

    /// The words are the grey the CV list drew, wherever the line stands. A list of the sidebar style draws the title
    /// of a label in the colour of the text unless the title carries its own style, and a grey set on the label from
    /// outside moves the title's own grey by a shade there; on a page neither happens. The line's words draw as
    /// much ink as the same words in grey, as the CV list wrote them before the status line, beside the line's own
    /// mark in the same place: each count takes away the ink of the place and the mark, drawn with the words hidden.
    /// Words in the colour of the text draw about twice the ink, words one grey fainter half or less, and the shade a
    /// grey set outside gives 10 to 25 per cent less or more. (The darkest pixel cannot tell: on a page it is the
    /// mark's.)
    @Test(
        "A status line draws its words grey, in the CV list as on a page, as the CV list drew them",
        arguments: [UIUserInterfaceStyle.light, .dark], Place.allCases
    )
    func wordsStayGrey(style: UIUserInterfaceStyle, place: Place) throws {
        let line = try Pixels(of: placed(StatusLine("list.row.incomplete", tone: .done), in: place), in: style)
        let grey = try Pixels(of: placed(greyWords, in: place), in: style)
        let mark = try Pixels(of: placed(markAlone, in: place), in: style)
        let words = (line: line.ink - mark.ink, grey: grey.ink - mark.ink)
        let message = "In \(place) in \(style.name) a status line's words draw \(words.line) of ink, grey words "
            + "\(words.grey)."

        #expect(abs(words.line / words.grey - 1) < 0.05, Comment(rawValue: message))
    }

    /// The words of a status line in grey and small print, after its mark of tone `done`.
    private var greyWords: some View {
        Label {
            WholeWordsText("list.row.incomplete")
                .foregroundStyle(.secondary)
        } icon: {
            Image(symbol: Tone.done.symbol)
                .foregroundStyle(Tone.done.mark)
        }
        .font(.note)
    }

    /// The mark of tone `done` alone, where the words would be drawn.
    private var markAlone: some View {
        Label {
            WholeWordsText("list.row.incomplete")
                .hidden()
        } icon: {
            Image(symbol: Tone.done.symbol)
                .foregroundStyle(Tone.done.mark)
        }
        .font(.note)
    }

    /// The view where a status line stands: alone in a list of the sidebar style, or on a page that scrolls.
    @ViewBuilder
    private func placed(_ view: some View, in place: Place) -> some View {
        switch place {
        case .sidebarList:
            List { view }.listStyle(.sidebar)
        case .page:
            ScrollView { view }
        }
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
