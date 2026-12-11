import SwiftUI

/// A button that is a symbol alone, laid over content, such as the one in the corner of the PDF's pages. Its symbol
/// stays small on a round backing, and its tap target is a full tap target on each side. A symbol alone says nothing
/// to VoiceOver, so the caller gives the words it reads, as a key of the catalogue: the button builds the text.
///
/// The symbol is small on purpose, so it stops growing at the largest of the usual text sizes; at the accessibility
/// sizes a long press shows it large. This is the one place that holds that limit. The identifier stays with the
/// caller.
struct OverlayIconButton: View {
    private let symbol: Symbol
    private let label: LocalizedStringKey
    private let action: () -> Void

    init(_ symbol: Symbol, label: LocalizedStringKey, action: @escaping () -> Void) {
        self.symbol = symbol
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(symbol: symbol)
                .font(.noteStrong)
                .frame(width: OverlayButton.diameter, height: OverlayButton.diameter)
                .background(.regularMaterial, in: Circle())
                .frame(width: TapTarget.minimumHeight, height: TapTarget.minimumHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityShowsLargeContentViewer()
    }
}
