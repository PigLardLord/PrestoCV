import SwiftUI

/// A symbol in white on a small square of colour with round corners, such as the one at the head of a notice card: its
/// colour says at a glance what kind of thing stands beside it, and the words beside it say the same. VoiceOver skips
/// it, so the view that shows it gives VoiceOver the words its colour stands for when no word on screen says them
/// (`InlineNotice`). It grows with the text up to the largest of the usual text sizes, where the symbol of a button
/// stops too (`OverlayIconButton`).
struct SymbolTile: View {
    private let symbol: Symbol
    private let colour: TileColour
    private let size: TileSize

    init(_ symbol: Symbol, colour: TileColour, size: TileSize) {
        self.symbol = symbol
        self.colour = colour
        self.size = size
    }

    var body: some View {
        // The limit is set outside the face, so that the side it scales and the symbol stop at the same size
        TileFace(symbol: symbol, colour: colour, size: size)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityHidden(true)
    }
}

/// The colour under the symbol of a tile: a colour role on which the white symbol reaches 3:1, in every appearance
/// (`docs/design/contrast-pairs.json`). A case lands with its first user. The colours of a row tell its rows apart, as
/// the tiles of the system's Settings do, so they are named for their hue; the tiles of a notice are named for what
/// they say.
enum TileColour: CaseIterable {
    /// Something went wrong
    case problem
    /// It works, and a part is missing
    case warning
    /// The app's own accent: the fill of a filled control, which has the accent's hue
    case accent
    /// A deep azure, deeper than the system's, on which the white symbol reads
    case azure
    /// The orange of the warning tile
    case orange
    /// A mid grey, for a way that brings nothing of its own
    case grey
    /// A deep blue violet, such as the summary's in the editor
    case iris
    /// A deep violet, such as the skills' in the editor
    case violet
    /// A deep green, such as the languages' in the editor
    case green
    /// A deep mint, such as the certifications' in the editor
    case mint
    /// A deep pink, such as the interests' in the editor
    case pink
    /// A deep cyan, such as the profiles' in the editor
    case cyan
    /// Near black, such as the source code's in the settings
    case ink
    /// A dark amber, such as the large tip's
    case amber

    /// The colour itself, for the pieces of the folder that draw in the colour of a tile, such as the covers of the
    /// welcome
    var fill: Color {
        switch self {
        case .problem: Color.problemTile
        case .warning: Color.warningTile
        case .accent: Color.filledControl
        case .azure: Color.azureTile
        case .orange: Color.warningTile
        case .grey: Color.greyTile
        case .iris: Color.irisTile
        case .violet: Color.violetTile
        case .green: Color.greenTile
        case .mint: Color.mintTile
        case .pink: Color.pinkTile
        case .cyan: Color.cyanTile
        case .ink: Color.inkTile
        case .amber: Color.amberTile
        }
    }
}

/// How large a tile is at the default text size. A case lands with its first user.
enum TileSize: CaseIterable {
    /// At the head of a notice card, level with the first line of its words
    case notice
    /// At the head of a row, such as a way to start a CV
    case row
    /// At the head of the one row that leads the others, such as the coach's among the ways to start
    case prominent
    /// In front of the title of a section, such as a section of the editor: smaller, with a smaller symbol
    case header
    /// At the head of a page, over its title, such as the heart of the tip page
    case opening

    fileprivate var side: CGFloat {
        switch self {
        case .notice: TileSide.notice
        case .row: TileSide.row
        case .prominent: TileSide.prominent
        case .header: TileSide.header
        case .opening: TileSide.opening
        }
    }

    fileprivate var corner: CGFloat {
        switch self {
        case .notice, .row, .header: CornerRadius.tile
        case .prominent: CornerRadius.prominentTile
        case .opening: CornerRadius.openingTile
        }
    }
}

/// The square and its symbol, which scale with the text in the size the tile allows.
private struct TileFace: View {
    let symbol: Symbol
    let colour: TileColour
    let size: TileSize
    @ScaledMetric private var side: CGFloat

    init(symbol: Symbol, colour: TileColour, size: TileSize) {
        self.symbol = symbol
        self.colour = colour
        self.size = size
        switch size {
        case .notice, .row, .prominent, .header:
            _side = ScaledMetric(wrappedValue: size.side, relativeTo: .headline)
        // It grows with the largest title, as its symbol does: with the headline it would take the whole page
        case .opening:
            _side = ScaledMetric(wrappedValue: size.side, relativeTo: .largeTitle)
        }
    }

    var body: some View {
        mark
            .foregroundStyle(Color.tileSymbol)
            .frame(width: side, height: side)
            .background(colour.fill, in: .rect(cornerRadius: size.corner, style: .continuous))
    }

    @ViewBuilder
    private var mark: some View {
        switch size {
        case .notice, .row: Image(symbol: symbol).font(.lead)
        case .prominent: Image(symbol: symbol).font(.sectionTitle)
        // A header's tile is smaller, and so is its symbol
        case .header: Image(symbol: symbol).font(.groupLabel)
        case .opening: Glyph(symbol, size: .openingTile)
        }
    }
}
