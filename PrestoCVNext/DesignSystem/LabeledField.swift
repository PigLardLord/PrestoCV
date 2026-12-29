import SwiftUI

/// A field for a line of text under its label, with the note about its text under it when there is one. The label stays
/// in sight while the person types, and VoiceOver reads it as the field's name. The field shows no placeholder, since the
/// label says what goes in it, and it is at least as tall as the smallest tap target: a tap anywhere on it, its label and
/// its note included, puts the cursor in it. Its accessibility identifier, set on it, reaches the text field: the label
/// and the note are hidden from VoiceOver.
///
/// At the accessibility text sizes the line wraps onto more lines, so that the whole text can be read without editing it.
/// The wrapped field grows with its text and never scrolls it, so a drag that starts on it scrolls the form: on iOS 27
/// its frame comes out a fraction of a point shorter than its text, and its text view took the drag instead (see
/// `wrappedTextNeverScrolls(_:)`).
/// The text keeps no line break of its own: a wrapping field takes the return key as one, and the binding decides what
/// the field keeps of it, as `FieldEntry` does in the editor.
///
/// VoiceOver reads the note with the field, each time the field gets the focus, as custom content of high importance: a
/// hint would say it too, but a person can turn hints off, and the note is what they need to correct the text.
///
/// Its row-value form (`init(rowValue:prompt:text:focus:as:)`) is a short value at the trailing side of a row whose
/// name says what it is, such as the year of a date (#698): no label above it, though VoiceOver still reads the label as
/// the field's name; the text in grey, the person's own word, at the trailing edge; as wide as its text or its prompt,
/// at least a tap target wide and tall, and a tap on it puts the cursor in it. It keeps to one line at every text size.
///
/// Its boxed form (`init(boxed:text:focus:as:beside:)`) is a field inside a row that says something else, such as the
/// value a phrase waits for (#720): the text stands in a grey box, which shows where to write, under the label. The
/// label takes the whole width; what `beside` gives, such as the button that takes the value, stands beside the box,
/// and under it at the accessibility text sizes. An identifier goes on that button itself, not on this form.
///
/// The keyboard, the corrections and what the return key does come from the modifiers around it.
struct LabeledField<Focus: Hashable, Beside: View>: View {
    private let label: LocalizedStringResource
    @Binding private var text: String
    private let focus: FieldFocus<Focus>
    private let name: Focus
    private let note: LocalizedStringResource?
    private let refreshed: Int
    /// The words shown in grey while the field is empty, in the row-value form; nil in the form with a label above.
    private var prompt: LocalizedStringResource?
    /// Whether the text stands in a grey box, inside a row that says something else.
    private let isBoxed: Bool
    /// What stands beside the box; nothing in the other forms.
    private let beside: Beside
    /// The way to the field's text input, for a tap on the field beside its text (see
    /// `focusingOnTap(_:as:reaching:)`).
    @State private var textInput = TextInputReach()
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// - Parameters:
    ///   - focus: The focuses of the form: the keyboard's holds `name` while the person types in this field, and
    ///     VoiceOver's is moved to it by its name.
    ///   - note: What the person should know about the text in the field, such as that it cannot be read; nil when the
    ///     field shows no note.
    ///   - refreshed: A new value makes the text field anew, so that it shows `text`: the binding's setter may refuse a
    ///     change, such as the line break of the return key, and a text field keeps what was typed until it is made anew.
    init(
        _ label: LocalizedStringResource, text: Binding<String>, focus: FieldFocus<Focus>, as name: Focus,
        note: LocalizedStringResource? = nil, refreshed: Int = 0
    ) where Beside == EmptyView {
        self.label = label
        _text = text
        self.focus = focus
        self.name = name
        self.note = note
        self.refreshed = refreshed
        isBoxed = false
        beside = EmptyView()
    }

    /// The row-value form: a short value at the trailing side of a row whose name says what it is.
    /// - Parameters:
    ///   - label: What VoiceOver reads as the field's name, such as "Start year"; it is not on screen.
    ///   - prompt: What the empty field shows, in grey, such as "Year".
    init(
        rowValue label: LocalizedStringResource, prompt: LocalizedStringResource, text: Binding<String>,
        focus: FieldFocus<Focus>, as name: Focus
    ) where Beside == EmptyView {
        self.label = label
        _text = text
        self.focus = focus
        self.name = name
        note = nil
        refreshed = 0
        self.prompt = prompt
        isBoxed = false
        beside = EmptyView()
    }

    /// The boxed form: a field under its label inside a row that says something else, with `beside` next to its box.
    init(
        boxed label: LocalizedStringResource, text: Binding<String>, focus: FieldFocus<Focus>, as name: Focus,
        @ViewBuilder beside: () -> Beside
    ) {
        self.label = label
        _text = text
        self.focus = focus
        self.name = name
        note = nil
        refreshed = 0
        isBoxed = true
        self.beside = beside()
    }

    var body: some View {
        if let prompt {
            rowValue(prompt: prompt)
        } else {
            labeled
        }
    }

    private func rowValue(prompt: LocalizedStringResource) -> some View {
        TextField(text: $text, prompt: Text(prompt)) { Text(label) }
            .labelsHidden()
            .accessibilityLabel(Text(label))
            .multilineTextAlignment(.trailing)
            .foregroundStyle(Color.secondary)
            .fixedSize(horizontal: true, vertical: false)
            .frame(minWidth: TapTarget.minimumHeight, minHeight: TapTarget.minimumHeight, alignment: .trailing)
            .focused(focus.keyboard, equals: name)
            .accessibilityFocused(focus.voiceOver, equals: name)
            .focusingOnTap(focus.keyboard, as: name, reaching: textInput)
    }

    private var labeled: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            FieldLabel(label)
            if isBoxed {
                SideBySide(.fieldAndButton) {
                    field
                        .padding(.horizontal, FieldBox.inset)
                        .background(Color.chipFill, in: .rect(cornerRadius: CornerRadius.control))
                    beside
                }
            } else {
                field
            }
            if let note {
                FieldNote(note)
            }
        }
        .focusingOnTap(focus.keyboard, as: name, reaching: textInput)
    }

    private var field: some View {
        TextField(
            text: $text, prompt: Text(verbatim: ""), axis: dynamicTypeSize.isAccessibilitySize ? .vertical : .horizontal
        ) { Text(label) }
            .labelsHidden()
            // An empty prompt leaves the field with no name of its own
            .accessibilityLabel(Text(label))
            .accessibilityCustomContent(
                AccessibilityCustomContentKey("field.note", id: "field.note"), note.map { Text($0) }, importance: .high
            )
            .wrappedTextNeverScrolls(dynamicTypeSize.isAccessibilitySize)
            .frame(minHeight: TapTarget.minimumHeight)
            .focused(focus.keyboard, equals: name)
            .accessibilityFocused(focus.voiceOver, equals: name)
            .id(refreshed)
    }
}

/// The label above a field: for the eye only, since the field carries it for VoiceOver. A tap on it goes through to the
/// field's own tap area behind it.
///
/// The label takes the height its lines need, as `FieldNote` does: in a form row with a field of several lines, which
/// is what the field is at the accessibility text sizes, the form cut the last line of a long question.
struct FieldLabel: View {
    private let label: LocalizedStringResource

    init(_ label: LocalizedStringResource) {
        self.label = label
    }

    var body: some View {
        WholeWordsText(label)
            .font(.detail)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

extension View {
    /// Moves the keyboard to this labeled field on a tap anywhere in it that its text input does not take itself: the
    /// label, and the room around a line of text that makes the field tall enough to tap. The tap area sits behind the
    /// field, so a tap on the text still places the cursor where it lands.
    ///
    /// The tap puts the cursor in the field's text input itself, through `textInput`, as a touch of the text does, and
    /// the form's focus follows. It goes neither through a focus of the field's own nor through the form's focus by the
    /// field's name (see `TextInputReach`); the name is what is left where the reach finds no text input, as on a Mac.
    func focusingOnTap<Focus: Hashable>(
        _ focus: FocusState<Focus?>.Binding, as name: Focus, reaching textInput: TextInputReach
    ) -> some View {
        background {
            Color.clear
                .contentShape(.rect)
                .onTapGesture { textInput.startTyping(orMove: focus, to: name) }
                .accessibilityHidden(true)
        }
        .textInput(reachedBy: textInput)
    }
}
