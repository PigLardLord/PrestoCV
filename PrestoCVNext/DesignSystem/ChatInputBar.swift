import SwiftUI

/// The bar under a chat where the person writes an answer (#719): a field on glass, and a round button that sends what
/// it holds. The field grows with its text up to a few lines, then scrolls it. It is at least as tall as a tap target,
/// and a tap anywhere beside its text puts the cursor in it. VoiceOver reads the question as the field's name, and with
/// it the note about an answer that was not taken, which the screen shows above the bar (`FieldNote`).
///
/// The return key comes to the binding as a line break, since the field wraps, and the binding decides what the field
/// keeps of it. The keyboard comes from the modifiers around the bar.
struct ChatInputBar<Focus: Hashable>: View {
    private let question: LocalizedStringResource
    private let prompt: LocalizedStringResource
    @Binding private var text: String
    private let focus: FieldFocus<Focus>
    private let name: Focus
    private let note: LocalizedStringResource?
    private let sending: ChatSending
    @State private var textInput = TextInputReach()
    @Environment(\.wordsLanguage) private var language

    /// - Parameters:
    ///   - question: What the field answers, which VoiceOver reads as its name.
    ///   - prompt: The words of the empty field, in grey.
    ///   - note: Why the last answer was not taken, nil when it was.
    init(
        _ question: LocalizedStringResource, prompt: LocalizedStringResource, text: Binding<String>,
        focus: FieldFocus<Focus>, as name: Focus, note: LocalizedStringResource?, sending: ChatSending
    ) {
        self.question = question
        self.prompt = prompt
        _text = text
        self.focus = focus
        self.name = name
        self.note = note
        self.sending = sending
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: Spacing.small) {
            TextField(text: $text, prompt: Text(prompt, spokenIn: language), axis: .vertical) {
                Text(question, spokenIn: language)
            }
                .labelsHidden()
                .textFieldStyle(.plain)
                .font(.bodyText)
                .lineLimit(ChatInputBarSize.lines)
                .accessibilityLabel(Text(question, spokenIn: language))
                .accessibilityCustomContent(
                    AccessibilityCustomContentKey("field.note", id: "field.note"),
                    note.map { Text($0, spokenIn: language) },
                    importance: .high
                )
                .frame(minHeight: TapTarget.minimumHeight)
                .focused(focus.keyboard, equals: name)
                .accessibilityFocused(focus.voiceOver, equals: name)
                .focusingOnTap(focus.keyboard, as: name, reaching: textInput)
            ChatSendButton(sending)
        }
        .padding(.leading, Spacing.medium)
        .padding(.trailing, Spacing.tight)
        .padding(.vertical, Spacing.tight)
        .glassEffect(.regular, in: .rect(cornerRadius: CornerRadius.card))
    }
}
