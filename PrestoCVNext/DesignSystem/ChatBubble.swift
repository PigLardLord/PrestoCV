import SwiftUI

/// One message of a chat (#719): the app's question at the leading side, on the ground of a card, or what the person
/// answered at the trailing side, on the wash of the accent. The corner by the speaker is tighter than the others. A
/// question the person passed over says so at the trailing side too, in grey and with no ground, so that a run of them
/// stays quieter than the answers. A bubble is as wide as its words up to a comfortable line, and as wide as its column
/// at the accessibility text sizes, where no word breaks inside.
///
/// What the person answered or passed over is a button, at least a tap target each way, that opens the question again;
/// its hint says so to VoiceOver.
struct ChatBubble: View {
    private let words: Words
    private let change: Change?
    @Environment(\.dynamicTypeSize) private var textSize

    private enum Words {
        case question(LocalizedStringResource)
        case answer(String)
        case skipped(LocalizedStringResource)
    }

    /// What a tap does, and how VoiceOver says it.
    private struct Change {
        let hint: LocalizedStringResource
        let perform: () -> Void
    }

    /// What the app asks.
    init(question: LocalizedStringResource) {
        words = .question(question)
        change = nil
    }

    /// What the person answered, shown as it is and never looked up.
    init(answer: String, hint: LocalizedStringResource, change: @escaping () -> Void) {
        words = .answer(answer)
        self.change = Change(hint: hint, perform: change)
    }

    /// That the person passed the question over.
    init(skipped: LocalizedStringResource, hint: LocalizedStringResource, change: @escaping () -> Void) {
        words = .skipped(skipped)
        self.change = Change(hint: hint, perform: change)
    }

    var body: some View {
        message
            .frame(maxWidth: textSize.isAccessibilitySize ? .infinity : ChatBubbleSize.widest, alignment: side)
            .frame(maxWidth: .infinity, alignment: side)
    }

    @ViewBuilder
    private var message: some View {
        if let change {
            Button(action: change.perform) {
                bubble
                    .frame(
                        minWidth: TapTarget.minimumHeight, minHeight: TapTarget.minimumHeight, alignment: .trailing)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text(change.hint))
        } else {
            bubble
        }
    }

    private var bubble: some View {
        text
            .font(.bodyText)
            .foregroundStyle(isSkipped ? Color.chipLevelInk : Color.primary)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, ChatBubbleSize.inset)
            .padding(.vertical, Spacing.small)
            .background(ground, in: shape)
    }

    @ViewBuilder
    private var text: some View {
        switch words {
        case .question(let question): WholeWordsText(question)
        case .answer(let answer): WholeWordsText(verbatim: answer)
        case .skipped(let skipped): WholeWordsText(skipped)
        }
    }

    private var isQuestion: Bool {
        if case .question = words { true } else { false }
    }

    private var isSkipped: Bool {
        if case .skipped = words { true } else { false }
    }

    private var side: Alignment { isQuestion ? .leading : .trailing }

    private var ground: Color {
        switch words {
        case .question: Color.cardGround
        case .answer: Color.accentWash
        case .skipped: Color.clear
        }
    }

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: CornerRadius.bubble,
            bottomLeadingRadius: isQuestion ? CornerRadius.bubbleTail : CornerRadius.bubble,
            bottomTrailingRadius: isQuestion ? CornerRadius.bubble : CornerRadius.bubbleTail,
            topTrailingRadius: CornerRadius.bubble)
    }
}

#if DEBUG
#Preview {
    VStack {
        ChatBubble(question: "coach.question.years")
        ChatBubble(answer: "12", hint: "coach.change.hint") {}
        ChatBubble(skipped: "coach.skipped", hint: "coach.change.hint") {}
    }
    .padding()
}
#endif
