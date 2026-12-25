import SwiftUI

/// A row that leaves the app: its words in the primary colour and an arrow, where a row that stays in the app has a
/// chevron. The whole row takes the tap.
struct LinkRow: View {
    private let words: LinkWords
    private let hint: LocalizedStringKey
    private let destination: URL

    init(_ title: LocalizedStringKey, hint: LocalizedStringKey, destination: URL) {
        words = .plain(title)
        self.hint = hint
        self.destination = destination
    }

    /// The row with a coloured symbol tile in front of its words, such as the privacy policy in the settings
    init(
        _ title: LocalizedStringKey, symbol: Symbol, colour: TileColour, hint: LocalizedStringKey, destination: URL
    ) {
        words = .tiled(title, symbol, colour)
        self.hint = hint
        self.destination = destination
    }

    var body: some View {
        Link(destination: destination) {
            HStack(spacing: Spacing.small) {
                switch words {
                case .plain(let title): Text(title).foregroundStyle(.primary)
                case .tiled(let title, let symbol, let colour): TiledWords(title, symbol: symbol, colour: colour)
                }
                Spacer(minLength: Spacing.small)
                Image(symbol: .opensOutside)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: TapTarget.minimumHeight)
            .contentShape(Rectangle())
        }
        .accessibilityHint(Text(hint))
    }
}

/// The words of a `LinkRow`: alone, or with a symbol tile in front.
private enum LinkWords {
    case plain(LocalizedStringKey)
    case tiled(LocalizedStringKey, Symbol, TileColour)
}
