import SwiftUI

/// A field of several lines under its label, as `LabeledField` is for a line of text. Its return key starts a new line,
/// and it is a few lines tall before the person writes, taller at a larger text size. It shows its whole text and never
/// scrolls it: the form around it scrolls.
struct ParagraphField<Focus: Hashable>: View {
    private let label: LocalizedStringResource
    @Binding private var text: String
    private let focus: FieldFocus<Focus>
    private let name: Focus
    /// Whether the person types in this field: the focus a tap on the field sets (see `focusingOnTap(_:)`).
    @FocusState private var isTyping: Bool
    @ScaledMetric(relativeTo: .body) private var minimumHeight = ParagraphHeight.minimum

    /// - Parameter focus: The focuses of the form: the keyboard's holds `name` while the person types in this field,
    ///   and VoiceOver's is moved to it by its name.
    init(_ label: LocalizedStringResource, text: Binding<String>, focus: FieldFocus<Focus>, as name: Focus) {
        self.label = label
        _text = text
        self.focus = focus
        self.name = name
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            FieldLabel(label)
            textForHeight
                .frame(minHeight: minimumHeight, alignment: .topLeading)
                .overlay {
                    TextEditor(text: $text)
                        .scrollDisabled(true)
                        .focused($isTyping)
                        .focused(focus.keyboard, equals: name)
                        .accessibilityLabel(Text(label))
                        .accessibilityFocused(focus.voiceOver, equals: name)
                }
        }
        .focusingOnTap($isTyping)
    }

    /// The field's text laid out as the editor lays it out, unseen: the editor takes its height. An editor left to
    /// size itself in a form sometimes opens at its smallest height on iPad at the largest text size, with the rest of
    /// a long text cut off inside it.
    private var textForHeight: some View {
        // A text view keeps a line for the caret in an empty text and after a last line break; `Text` does not
        Text(verbatim: text.isEmpty || text.hasSuffix("\n") ? text + " " : text)
            .padding(.vertical, EditorInset.vertical)
            .padding(.horizontal, EditorInset.horizontal)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .hidden()
            .accessibilityHidden(true)
    }
}
