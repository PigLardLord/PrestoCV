import SwiftUI

/// A field of several lines under its label, as `LabeledField` is for a line of text. Its return key starts a new line,
/// and it is a few lines tall before the person writes, taller at a larger text size.
struct ParagraphField<Focus: Hashable>: View {
    private let label: LocalizedStringResource
    @Binding private var text: String
    private let focus: FieldFocus<Focus>
    private let name: Focus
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
            TextEditor(text: $text)
                .frame(minHeight: minimumHeight)
                .focused(focus.keyboard, equals: name)
                .accessibilityLabel(Text(label))
                .accessibilityFocused(focus.voiceOver, equals: name)
        }
        .focusingOnTap(focus.keyboard, as: name)
    }
}
