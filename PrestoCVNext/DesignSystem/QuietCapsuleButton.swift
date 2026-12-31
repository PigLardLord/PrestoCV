import SwiftUI

/// A quiet button of the approved designs: a symbol and words on a grey capsule, as wide as its column, such as "Export
/// PDF" on the card of the latest CV (#694). It takes its own tap, so that in a row of a list it never selects the row.
/// It is at least a tap target tall, it grows with the text, and VoiceOver reads the label the caller gives, which names
/// what the button acts on ("Export PDF, Backend"); Voice Control takes the words on screen too.
///
/// The words are always read whole (#984). The symbol says nothing that they do not: it goes at the accessibility text
/// sizes, and at a regular size where the longest word has no room beside it, as "exportieren" on a narrow iPhone. A
/// word with no room even so is made smaller, down to the size the system starts from.
struct QuietCapsuleButton: View {
    private let title: LocalizedStringResource
    private let symbol: Symbol
    private let label: LocalizedStringResource
    private let action: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    init(_ title: LocalizedStringResource, symbol: Symbol, label: LocalizedStringResource, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            ViewThatFits(in: .horizontal) {
                if !textSize.isAccessibilitySize {
                    // Not a `Label`: in a row of a list it takes the list's style, which breaks the words
                    HStack(spacing: Spacing.small) {
                        Image(symbol: symbol)
                        TextWithRoomForItsWords(title)
                            .multilineTextAlignment(.center)
                    }
                }
                WholeWordsText(title, downTo: .large)
                    .multilineTextAlignment(.center)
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
