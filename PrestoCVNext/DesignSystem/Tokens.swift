import SwiftUI

// The measures every screen and component takes its sizes from. A screen writes no number of its own: it names a
// token of this file. The other kinds of look value have their own file in this folder: the type roles
// (`Typography.swift`), the symbols (`Symbols.swift`), the colour roles (`Colours.swift`, `FilledControl.swift`),
// motion (`Motion.swift`) and surfaces (`Surfaces.swift`). A colour is a role or a SwiftUI style (`.tint`,
// `.secondary`, `.background`), never a UIKit or AppKit colour, so that this folder builds for both platforms. A
// token lands here with its first user, and leaves with its last one.

/// The gaps between elements
enum Spacing {
    /// Two lines that read as one block, such as a title and the line under it
    static let tight: CGFloat = 4
    static let small: CGFloat = 8
    static let medium: CGFloat = 16
    static let large: CGFloat = 24
}

/// A message of a chat and the quick answers under it (#719): the widest a message grows at the regular text sizes, and
/// the room at each side of the words.
enum ChatBubbleSize {
    static let widest: CGFloat = 272
    static let inset: CGFloat = 14
}

/// The height of a quick answer's capsule at the default text size, which grows with the text, and the room above and
/// under it. Together they are the `TapTarget.minimumHeight` of its tap target.
enum QuickPickSize {
    static let height: CGFloat = 38
    static let margin: CGFloat = 3
}

/// The bar where the person writes in a chat: the round button that sends, inside a full tap target, and the lines the
/// field grows to before it scrolls.
enum ChatInputBarSize {
    static let send: CGFloat = 36
    static let lines: ClosedRange<Int> = 1...5
}

/// A chip of the approved designs, such as a skill in the editor (#697): the height of its capsule at the default text
/// size, which grows with the text, and the room at each side of its words. Its tap target stays
/// `TapTarget.minimumHeight` tall.
enum ChipSize {
    static let height: CGFloat = 32
    static let inset: CGFloat = 12
}

/// The rounding of controls
enum CornerRadius {
    static let control: CGFloat = 12
    /// A box that holds content and is not a control, such as the preview of the PDF
    static let box: CGFloat = 12
    /// A card, such as a notice: the corner of the system's grouped sections, so that a card reads as one of them
    static let card: CGFloat = 26
    /// A symbol tile at the head of a notice card
    static let tile: CGFloat = 8
    /// The larger tile at the head of the one row that leads the others
    static let prominentTile: CGFloat = 11
    /// The large tile that opens a page, such as the heart of the tip page
    static let openingTile: CGFloat = 18
    /// The corner of a small page, such as a design's sample in the look picker
    static let page: CGFloat = 4
    /// A message of a chat
    static let bubble: CGFloat = 20
    /// The corner of a message by the one who speaks
    static let bubbleTail: CGFloat = 6
}

extension ButtonBorderShape {
    /// The shape of a large button of the app and of the system's paste button beside it
    static let action = ButtonBorderShape.roundedRectangle(radius: CornerRadius.control)
}

/// How much of a view shows when it is not at full strength
enum Opacity {
    /// Content that is being made again, under the sign that it is
    static let replaced: Double = 0.4
    /// The wash behind a field that flashes: its text stays easy to read
    static let flash: Double = 0.2
}

/// The size of the symbol that opens a screen
enum IconSize {
    /// A state screen: empty, failed
    static let state: CGFloat = 48
    /// The symbol in the large tile that opens a page
    static let openingTile: CGFloat = 38
}

/// The smallest height a control may have and still be easy to tap; a control that is a symbol alone takes it as its
/// width too
enum TapTarget {
    static let minimumHeight: CGFloat = 44
}

/// The side of a symbol tile at the default text size; the tile grows with the text
enum TileSide {
    /// A tile at the head of a notice card, and the round backing of the card's dismiss button, which stands level with it
    static let notice: CGFloat = 30
    /// A tile at the head of a row, such as a way to start a CV
    static let row: CGFloat = 32
    /// A tile at the head of the one row that leads the others, such as the coach's among the ways to start
    static let prominent: CGFloat = 40
    /// A tile in front of the title of a section, such as a section of the editor
    static let header: CGFloat = 26
    /// The tile that opens a page, over its title
    static let opening: CGFloat = 72
}

/// The grey capsule that holds a price at the end of a row; the row around it is the tap target
enum PriceCapsuleSize {
    static let minimumHeight: CGFloat = 34
}

/// The capsule of a small button inside a row or a card; its tap target stays `TapTarget.minimumHeight` tall
enum MiniButtonSize {
    static let height: CGFloat = 34
}

/// The column of the mark in front of something the person can take, at the default text size. It grows with the text.
enum StateMarkSize {
    static let width: CGFloat = 24
}

/// The room inside the box of a field, at each side of its text
enum FieldBox {
    static let inset: CGFloat = 12
}

/// The round backing of a symbol button laid over content, such as the corner button over the PDF's pages; its tap
/// target stays `TapTarget.minimumHeight` on each side
enum OverlayButton {
    static let diameter: CGFloat = 28
}

/// The widest a block of reading text grows on a large screen
enum ReadableWidth {
    static let maximum: CGFloat = 560
}

/// The smallest height of a field of several lines at the default text size, about four lines of body text. It grows
/// with the text size.
enum ParagraphHeight {
    static let minimum: CGFloat = 96
}

/// The room the system's text editor leaves between its edges and its text. It is the system's, not ours to choose: a
/// field of several lines measures its text with it.
enum EditorInset {
    static let vertical: CGFloat = 8
    static let horizontal: CGFloat = 5
}

/// The height of the box that holds the text of a CV to import, at the default text size. It grows with the text size
/// up to a share of the screen's height, and a long CV scrolls inside it, so that the buttons under it stay one swipe
/// away.
enum ImportBoxHeight {
    static let compact: CGFloat = 220
    /// A wide screen, such as an iPad's
    static let regular: CGFloat = 260
    /// A short screen, such as an iPhone on its side
    static let compactHeight: CGFloat = 140
    static let maximumShare: CGFloat = 0.6
}

/// The room the preview of the PDF takes in the export sheet: a small first page, with the look under it
enum PreviewHeight {
    /// The share of the sheet's height
    static let share: CGFloat = 0.25
}

/// The column beside a page on a wide screen, such as the CV's page beside its form
enum InspectorColumn {
    static let width: CGFloat = 366
    /// The least width of the room for the list, the page and the column together: with the list shown, the form keeps
    /// the width of an iPhone's
    static let minimumRoom: CGFloat = 1120

    /// Whether a room of `size` holds the column beside its page: it is wide enough, and wider than tall. An iPad held
    /// upright keeps its page alone, also with the list hidden.
    static func fits(in size: CGSize) -> Bool {
        size.width >= minimumRoom && size.width > size.height
    }
}

/// The shape of a page of the PDF, its width over its height (A4)
enum PageShape {
    static let a4: CGFloat = 210.0 / 297.0
}

/// The narrowest a card of the look picker with a name may be: a design or a font scheme. A design's name must stay
/// whole in its card, and "Professionale" and "Professionnel" are the widest, 82 points at the usual text size and 93 at
/// the next one up (#644). At the usual size or smaller a card is 83 points wide at least, and at the larger sizes 96;
/// the cards stand in a row that scrolls sideways (#699), so a longer name only makes its card wider.
enum LookTile {
    static let minimumWidth: CGFloat = 96
    /// The least width of a design or font card at the usual text size or smaller
    static let usualSizeMinimumWidth: CGFloat = 83
    /// The width of a design's page in its card
    static let pageWidth: CGFloat = 52

    /// The least width of a design or font card at `size`, as wide as the names.
    static func minimumWidth(at size: DynamicTypeSize) -> CGFloat {
        size <= .large ? usualSizeMinimumWidth : minimumWidth
    }
}

/// The round sample of a colour in the look picker, as wide as a tap target
enum Swatch {
    static let diameter: CGFloat = 44
    /// The corner of the ring around a chosen colour, which is round as its sample
    static let ringRadius: CGFloat = diameter / 2 + SelectionRing.outset
}

/// The width of a sample beside its name in a row of the look picker, at the accessibility text sizes
enum LookThumbnail {
    static let width: CGFloat = 84
}

/// The ring around the chosen item of the look picker, and the room between it and the sample
enum SelectionRing {
    static let width: CGFloat = 2
    static let gap: CGFloat = 3
    /// How far the ring's outer edge stands from the sample
    static let outset: CGFloat = gap + width
}
