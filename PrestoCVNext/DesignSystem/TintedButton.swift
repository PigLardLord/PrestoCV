import SwiftUI

/// A button of a few words in the tint, with no ground, at the far side of what it acts on inside a card, such as Edit
/// beside a correction, or Undo beside a decision (#993). A symbol before the words goes at the accessibility text
/// sizes, where the words need the line. It is at least a tap target tall and takes its own tap in a row of a list.
/// VoiceOver reads the action's label, which names what it acts on; Voice Control takes the words too.
struct TintedButton: View {
    private let action: NoticeAction
    private let symbol: Symbol?
    @Environment(\.dynamicTypeSize) private var textSize

    init(_ action: NoticeAction, symbol: Symbol? = nil) {
        self.action = action
        self.symbol = symbol
    }

    var body: some View {
        let button = Button(action: action.perform) {
            HStack(spacing: Spacing.tight) {
                if let symbol, !textSize.isAccessibilitySize {
                    Image(symbol: symbol)
                        .accessibilityHidden(true)
                }
                WholeWordsText(action.title)
            }
            .font(.groupLabel)
            .frame(minHeight: TapTarget.minimumHeight)
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(action.label ?? action.title))
        .accessibilityInputLabels(action.inputLabels.map { Text($0) })
        if let identifier = action.identifier {
            button.accessibilityIdentifier(identifier)
        } else {
            button
        }
    }
}
