import SwiftUI

/// One way to start among others, as a row: a tile with the symbol of the way, its title over a line that says what it
/// does, and the chevron of a row that goes on. A tap anywhere on it chooses the way. The caller gives the words, the
/// symbol role, the colour of the tile and the action; the hint and the identifier stay with the caller.
///
/// The row is an `ActionRow`, so it is at least a tap target tall and takes the width of its column. Its texts read as
/// text, never in the tint, and VoiceOver reads the row as one button, title first. The tile keeps its symbol at every
/// text size and stops growing at the largest of the regular sizes (`SymbolTile`).
///
/// Its words never break inside, and at the accessibility text sizes they take the whole width under the tile. The title
/// is strong with the tile of a row that leads the others, such as the coach's (#718).
struct ChoiceRow: View {
    private let title: LocalizedStringResource
    private let detail: LocalizedStringResource
    private let symbol: Symbol
    private let colour: TileColour
    private let size: TileSize
    private let action: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    /// The share of the secondary grey that the chevron keeps, which makes it as light as the system's tertiary label.
    private static let chevronOpacity = 0.5

    init(
        _ title: LocalizedStringResource, detail: LocalizedStringResource, symbol: Symbol, colour: TileColour,
        size: TileSize = .row, action: @escaping () -> Void
    ) {
        self.title = title
        self.detail = detail
        self.symbol = symbol
        self.colour = colour
        self.size = size
        self.action = action
    }

    var body: some View {
        ActionRow(action: action) {
            face
                .padding(.vertical, Spacing.small)
        }
    }

    @ViewBuilder
    private var face: some View {
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.small) {
                SymbolTile(symbol, colour: colour, size: size)
                texts
            }
        } else {
            HStack(spacing: Spacing.medium) {
                SymbolTile(symbol, colour: colour, size: size)
                texts
                Image(symbol: .opensPage)
                    .font(.noteStrong)
                    .foregroundStyle(Color.secondary.opacity(Self.chevronOpacity))
                    .accessibilityHidden(true)
            }
        }
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: Spacing.tight) {
            WholeWordsText(title)
                .font(size == .prominent ? .lead : .bodyText)
                .foregroundStyle(Color.primary)
            WholeWordsText(detail)
                .font(.detail)
                .foregroundStyle(Color.secondary)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
