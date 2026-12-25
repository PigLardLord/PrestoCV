import SwiftUI

/// The words of a row after a coloured symbol tile, such as "Privacy policy" in the settings. At the accessibility text
/// sizes the tile stands over the words, which keep the whole width. The tile says nothing to VoiceOver. The words name
/// their colour: in a link or a button of a form a hierarchical style would take the tint (#622).
struct TiledWords: View {
    private let words: Text
    private let symbol: Symbol
    private let colour: TileColour

    init(_ words: LocalizedStringKey, symbol: Symbol, colour: TileColour) {
        self.words = Text(words)
        self.symbol = symbol
        self.colour = colour
    }

    init(_ words: LocalizedStringResource, symbol: Symbol, colour: TileColour) {
        self.words = Text(words)
        self.symbol = symbol
        self.colour = colour
    }

    var body: some View {
        SideBySide(.tileAndWords) {
            SymbolTile(symbol, colour: colour, size: .row)
            words
                .foregroundStyle(Color.primary)
                .multilineTextAlignment(.leading)
        }
    }
}
