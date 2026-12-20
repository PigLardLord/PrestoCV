import SwiftUI

// A card: content on a ground of its own, with round corners, that stands out from what it lies on. A screen names
// `card()` and never builds the ground, the corner or the inset of one: the surface family of `LookValuesTests`
// refuses them outside the folder.

extension View {
    /// A card: the content inset by `Spacing.medium`, as wide as its column, on a ground of its own with the corner of
    /// the system's grouped sections. On the grey of a grouped list or form the ground is the rows' own (`cardGround`),
    /// so that a card in a section of its own reads as that section; on the plain ground of a screen that stands alone
    /// it is a light grey (`plainCardGround`, set by `screenColumn(_:)`). In a list the card fills its row, edge to edge.
    func card() -> some View {
        modifier(Card())
    }
}

/// The look of `card()`, which reads the ground the card stands on.
private struct Card: ViewModifier {
    @Environment(\.cardStandsOnPlainGround) private var onPlainGround

    func body(content: Content) -> some View {
        content
            .padding(Spacing.medium)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                onPlainGround ? Color.plainCardGround : Color.cardGround,
                in: .rect(cornerRadius: CornerRadius.card, style: .continuous)
            )
            .listRowInsets(EdgeInsets())
    }
}

extension EnvironmentValues {
    /// Whether a card stands on the plain ground of a screen that stands alone, rather than on the grey of a grouped
    /// list or form (`screenColumn(_:)` sets it).
    @Entry var cardStandsOnPlainGround = false
}
