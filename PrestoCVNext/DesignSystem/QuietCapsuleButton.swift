import SwiftUI

/// A quiet button of the approved designs: a symbol and words on a grey capsule, as wide as its column, such as "Export
/// PDF" on the card of the latest CV (#694). It takes its own tap, so that in a row of a list it never selects the row.
/// It is at least a tap target tall, it grows with the text, and VoiceOver reads the label the caller gives, which names
/// what the button acts on ("Export PDF, Backend"); Voice Control takes the words on screen too.
struct QuietCapsuleButton: View {
    private let title: LocalizedStringResource
    private let symbol: Symbol
    private let label: LocalizedStringResource
    private let action: () -> Void

    init(_ title: LocalizedStringResource, symbol: Symbol, label: LocalizedStringResource, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                Image(symbol: symbol)
            }
            .font(.groupLabel)
            .foregroundStyle(Color.primary)
            .padding(.horizontal, Spacing.medium)
            .frame(maxWidth: .infinity, minHeight: TapTarget.minimumHeight)
            .background(.fill.tertiary, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(label))
        .accessibilityInputLabels([Text(title), Text(label)])
    }
}
