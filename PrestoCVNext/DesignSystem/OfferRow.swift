import SwiftUI

/// A row in a section of its own that offers the person something to take or leave, such as the phrases for their trade
/// in the editor (#720): a symbol tile, a title over a line, and an arrow, as the row opens a page; at the far side the
/// X that puts the offer away. The two take their own taps. At the accessibility text sizes the tile stands over the
/// words.
struct OfferRow: View {
    private let title: LocalizedStringResource
    private let line: LocalizedStringResource?
    private let symbol: Symbol
    private let colour: TileColour
    private let opening: NoticeAction
    private let dismissal: NoticeAction

    /// `line` is nil when the title says it all. `opening` is what a tap on the row does, and `dismissal` what the X
    /// does, whose title VoiceOver reads.
    init(
        _ title: LocalizedStringResource, line: LocalizedStringResource?, symbol: Symbol, colour: TileColour,
        opening: NoticeAction, dismissal: NoticeAction
    ) {
        self.title = title
        self.line = line
        self.symbol = symbol
        self.colour = colour
        self.opening = opening
        self.dismissal = dismissal
    }

    var body: some View {
        HStack(spacing: Spacing.small) {
            row
            NoticeDismissButton(dismissal)
        }
    }

    @ViewBuilder
    private var row: some View {
        let button = Button(action: opening.perform) {
            HStack(spacing: Spacing.small) {
                SideBySide(.tileAndWords) {
                    SymbolTile(symbol, colour: colour, size: .row)
                    texts
                }
                Image(symbol: .opensPage)
                    .font(.noteStrong)
                    .foregroundStyle(Color.secondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: TapTarget.minimumHeight)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        if let identifier = opening.identifier {
            button.accessibilityIdentifier(identifier)
        } else {
            button
        }
    }

    private var texts: some View {
        VStack(alignment: .leading) {
            WholeWordsText(title)
                .font(.lead)
                .foregroundStyle(Color.primary)
            if let line {
                WholeWordsText(line)
                    .font(.detail)
                    .foregroundStyle(Color.secondary)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
