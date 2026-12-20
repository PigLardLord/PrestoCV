import SwiftUI

/// One way to start among others, as a row: a tile with the symbol of the way, its title over a line that says what it
/// does, and the chevron of a row that goes on. A tap anywhere on it chooses the way. The caller gives the words, the
/// symbol role, the colour of the tile and the action; the hint and the identifier stay with the caller.
///
/// The row is an `ActionRow`, so it is at least a tap target tall and takes the width of its column. Its texts read as
/// text, never in the tint, and VoiceOver reads the row as one button, title first. The tile keeps its symbol at every
/// text size and stops growing at the largest of the regular sizes (`SymbolTile`).
struct ChoiceRow: View {
    private let title: LocalizedStringKey
    private let detail: LocalizedStringKey
    private let symbol: Symbol
    private let colour: TileColour
    private let action: () -> Void

    /// The share of the secondary grey that the chevron keeps, which makes it as light as the system's tertiary label.
    private static let chevronOpacity = 0.5

    init(
        _ title: LocalizedStringKey, detail: LocalizedStringKey, symbol: Symbol, colour: TileColour,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.detail = detail
        self.symbol = symbol
        self.colour = colour
        self.action = action
    }

    var body: some View {
        ActionRow(action: action) {
            HStack(spacing: Spacing.medium) {
                SymbolTile(symbol, colour: colour, size: .row)
                VStack(alignment: .leading, spacing: Spacing.tight) {
                    Text(title)
                        .foregroundStyle(Color.primary)
                    Text(detail)
                        .font(.detail)
                        .foregroundStyle(Color.secondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(symbol: .opensPage)
                    .font(.noteStrong)
                    .foregroundStyle(Color.secondary.opacity(Self.chevronOpacity))
                    .accessibilityHidden(true)
            }
            .padding(.vertical, Spacing.small)
        }
    }
}
