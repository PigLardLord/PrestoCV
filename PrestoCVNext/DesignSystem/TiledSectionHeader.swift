import SwiftUI

/// The header of a section of a form with a tile (#696): a small tile with the section's symbol on its colour, the title
/// in the heading type, and at the far side the number of the section's entries, when the caller gives one. The tile
/// says at a glance which section this is, as the tiles of the system's Settings do; the title says it in words.
///
/// VoiceOver reads it as one heading: the title, then the count in the words the caller gives ("5 entries"), never
/// the bare number. At the accessibility text sizes the tile and the count stand above the title, so that it takes the
/// whole width and breaks only between words (`WholeWordsText`); the tile stops growing at the largest of the regular
/// sizes (`SymbolTile`). The caller gives the words, the symbol role, the colour of the tile and the count, or in its
/// place how many of the entries are taken, in short words ("1 of 6", #720).
struct TiledSectionHeader: View {
    private let title: LocalizedStringResource
    private let symbol: Symbol
    private let colour: TileColour
    /// What stands at the far side, and what VoiceOver reads for it
    private let count: (shown: Text, words: LocalizedStringResource)?
    @Environment(\.dynamicTypeSize) private var textSize

    init(
        _ title: LocalizedStringResource, symbol: Symbol, colour: TileColour,
        count: (number: Int, words: LocalizedStringResource)?
    ) {
        self.title = title
        self.symbol = symbol
        self.colour = colour
        self.count = count.map { (Text($0.number, format: .number), $0.words) }
    }

    /// The header of a section whose entries the person takes: `taken` is short, such as "1 of 6", and `spoken` is what
    /// VoiceOver reads for it.
    init(
        _ title: LocalizedStringResource, symbol: Symbol, colour: TileColour, taken: LocalizedStringResource,
        spoken: LocalizedStringResource
    ) {
        self.title = title
        self.symbol = symbol
        self.colour = colour
        count = (Text(taken), spoken)
    }

    var body: some View {
        content
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(count.map { Text($0.words) } ?? Text(verbatim: ""))
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var content: some View {
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.tight) {
                HStack(spacing: Spacing.small) {
                    tile
                    Spacer()
                    figure
                }
                WholeWordsText(title)
                    .font(.sectionTitle)
                    .foregroundStyle(Color.primary)
                    .multilineTextAlignment(.leading)
            }
        } else {
            HStack(spacing: Spacing.small) {
                tile
                Text(title)
                    .font(.sectionTitle)
                    .foregroundStyle(Color.primary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                figure
            }
        }
    }

    private var tile: some View {
        SymbolTile(symbol, colour: colour, size: .header)
    }

    @ViewBuilder
    private var figure: some View {
        if let count {
            count.shown
                .figure()
                .font(.detail)
                .foregroundStyle(Color.secondary)
        }
    }
}
