import SwiftUI

// The type roles. A screen names a role and never a text style, a weight or a design: the type family of
// `LookValuesTests` refuses them outside this file. Every role is built on a system text style, so it follows the
// person's text size. A role lands here with its first user, and leaves with its last one.

extension Font {
    /// The title of a screen that has no title in its bar, such as an empty state
    static var screenTitle: Font { .title2.bold() }
    /// The heading of a part of a long page
    static var sectionTitle: Font { .title3.bold() }
    /// The first line of a block: the name on a notice, the title over a detail line
    static var lead: Font { .headline }
    /// Running text that a screen sets by name, such as the person's own value in a row of the import review. Text with
    /// no font modifier does not read this role: it takes the system's default.
    static var bodyText: Font { .body }
    /// The line under a title: a detail, the second line of a row, the label over a field
    static var detail: Font { .subheadline }
    /// The label of a group of choices
    static var groupLabel: Font { .subheadline.weight(.semibold) }
    /// Small print: a footer, a note under a field, the last line of a row
    static var note: Font { .footnote }
    /// Small print that must stand out: a small label over a value, a small symbol
    static var noteStrong: Font { .footnote.weight(.semibold) }
    /// The mark in front of something the person can take, such as a phrase for the CV
    static var rowMark: Font { .title3 }
    /// Text a person may read out or copy letter by letter: an error code, a file for support
    static var code: Font { .footnote.monospaced() }
    /// The title of a bar that shows a line under it, such as the open CV's name over its save status
    static var barTitle: Font { .subheadline.weight(.semibold) }
    /// The line under the title of a bar, such as the save status under the open CV's name
    static var barStatus: Font { .caption }
}

extension Text {
    /// A number whose digits must not shift as it changes or lines up with others, such as a price. It keeps the font
    /// of its place.
    func figure() -> Text {
        monospacedDigit()
    }

    /// A text with some words changed for the person to see, such as a correction of theirs (#993): bold and
    /// underlined, so that the ground under them is never the only sign. It keeps the font of its place.
    init(_ text: String, changed: [Range<String.Index>]) {
        var words = AttributedString(text)
        for range in changed {
            guard let place = Range(range, in: words) else { continue }
            words[place].inlinePresentationIntent = .stronglyEmphasized
            words[place].underlineStyle = .single
            words[place].backgroundColor = Color.accentWash
        }
        self.init(words)
    }

    /// The word on the bar above the keyboard that puts the keyboard away. It keeps the font of its place.
    func barAction() -> Text {
        fontWeight(.semibold)
    }
}
