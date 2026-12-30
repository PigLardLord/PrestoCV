import SwiftUI

/// The field that searches a list, over it (#718): a magnifier, one line of text on a grey capsule, and an X that
/// empties it while it holds something. It is at least a tap target tall, a tap anywhere beside its text puts the
/// cursor in it, and the X is a full tap target that leaves the cursor where it is.
///
/// The prompt is also the field's name for VoiceOver, which reads it in full where the largest text cuts it. At the
/// accessibility text sizes the magnifier goes, so that the text has its room. The keyboard comes from the modifiers
/// around the pill.
struct SearchPill<Focus: Hashable>: View {
    private let prompt: LocalizedStringResource
    @Binding private var text: String
    private let clear: LocalizedStringResource
    private let actionIdentifier: String
    private let focus: FieldFocus<Focus>
    private let name: Focus
    @State private var textInput = TextInputReach()
    @Environment(\.wordsLanguage) private var language
    @Environment(\.dynamicTypeSize) private var textSize

    /// - Parameters:
    ///   - prompt: What the field searches, in grey while it is empty; VoiceOver reads it as the field's name.
    ///   - clear: What VoiceOver reads of the X.
    ///   - actionIdentifier: The identifier of the X.
    init(
        _ prompt: LocalizedStringResource, text: Binding<String>, clear: LocalizedStringResource,
        actionIdentifier: String, focus: FieldFocus<Focus>, as name: Focus
    ) {
        self.prompt = prompt
        _text = text
        self.clear = clear
        self.actionIdentifier = actionIdentifier
        self.focus = focus
        self.name = name
    }

    var body: some View {
        HStack(spacing: Spacing.small) {
            if !textSize.isAccessibilitySize {
                Image(symbol: .search)
                    .foregroundStyle(Color.secondary)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
            TextField(text: $text, prompt: Text(prompt, spokenIn: language)) { Text(prompt, spokenIn: language) }
                .labelsHidden()
                .textFieldStyle(.plain)
                .accessibilityLabel(Text(prompt, spokenIn: language))
                .focused(focus.keyboard, equals: name)
                .accessibilityFocused(focus.voiceOver, equals: name)
            if !text.isEmpty {
                clearButton
            }
        }
        .font(.bodyText)
        .padding(.leading, Spacing.medium)
        .padding(.trailing, text.isEmpty ? Spacing.medium : 0)
        .frame(minHeight: TapTarget.minimumHeight)
        .focusingOnTap(focus.keyboard, as: name, reaching: textInput)
        .background(.fill.tertiary, in: .capsule)
    }

    private var clearButton: some View {
        Button {
            text = ""
        } label: {
            Image(symbol: .clearSearch)
                .foregroundStyle(Color.secondary)
                .frame(width: TapTarget.minimumHeight, height: TapTarget.minimumHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(clear, spokenIn: language))
        .accessibilityIdentifier(actionIdentifier)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityShowsLargeContentViewer()
    }
}
