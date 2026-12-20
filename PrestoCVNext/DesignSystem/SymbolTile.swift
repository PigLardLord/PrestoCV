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
/// (`docs/design/contrast-pairs.json`). A case lands with its first user.
enum TileColour: CaseIterable {
    /// Something went wrong
    case problem
    /// It works, and a part is missing
    case warning

    fileprivate var fill: Color {
        switch self {
        case .problem: Color.problemTile
        case .warning: Color.warningTile
        }
    }
}

/// How large a tile is at the default text size. A case lands with its first user.
enum TileSize: CaseIterable {
    /// At the head of a notice card, level with the first line of its words
    case notice

    fileprivate var side: CGFloat {
        switch self {
        case .notice: TileSide.notice
        }
    }

    fileprivate var corner: CGFloat {
        switch self {
        case .notice: CornerRadius.tile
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
        _side = ScaledMetric(wrappedValue: size.side, relativeTo: .headline)
    }

    var body: some View {
        Image(symbol: symbol)
            .font(.lead)
            .foregroundStyle(Color.tileSymbol)
            .frame(width: side, height: side)
            .background(colour.fill, in: .rect(cornerRadius: size.corner, style: .continuous))
    }
}
