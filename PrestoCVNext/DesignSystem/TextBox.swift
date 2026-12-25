import SwiftUI

/// A box for a long text, such as a CV to import, with words in it while it is empty (#700). The box keeps its height,
/// which grows with the text size up to a share of the screen, and a long text scrolls inside it, so that what stands
/// under it stays one swipe away. The page tells the box the screen's height with `textBoxRoom()`.
///
/// VoiceOver reads the label as the field's name; the words in the empty box are for the eye only.
struct TextBox: View {
    private let label: LocalizedStringKey
    private let hint: LocalizedStringKey
    private let placeholder: LocalizedStringKey
    @Binding private var text: String
    private let focus: FocusState<Bool>.Binding
    @Environment(\.textBoxRoom) private var room
    @Environment(\.isCompactHeight) private var isCompactHeight
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    /// How much the box grows with the text size
    @ScaledMetric(relativeTo: .body) private var growth: CGFloat = 1

    init(
        _ label: LocalizedStringKey, hint: LocalizedStringKey, placeholder: LocalizedStringKey, text: Binding<String>,
        focus: FocusState<Bool>.Binding
    ) {
        self.label = label
        self.hint = hint
        self.placeholder = placeholder
        _text = text
        self.focus = focus
    }

    var body: some View {
        TextEditor(text: $text)
            .focused(focus)
            .scrollContentBackground(.hidden)
            .overlay(alignment: .topLeading) { emptyWords }
            .frame(height: height)
            .accessibilityLabel(Text(label))
            .accessibilityHint(Text(hint))
    }

    @ViewBuilder
    private var emptyWords: some View {
        if text.isEmpty {
            Text(placeholder)
                .foregroundStyle(.tertiary)
                .padding(TextEditorInsets.firstLetter)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }

    /// The base for the screen, grown with the text size, and at most a share of the room
    private var height: CGFloat {
        let base = isCompactHeight ? ImportBoxHeight.compactHeight
            : horizontalSizeClass == .regular ? ImportBoxHeight.regular : ImportBoxHeight.compact
        let grown = base * growth
        return room > 0 ? min(grown, room * ImportBoxHeight.maximumShare) : grown
    }
}

extension View {
    /// Tells the text boxes of a page the height of its screen without the keyboard: a box that shrank with the
    /// keyboard would move the text the person is typing.
    func textBoxRoom() -> some View {
        modifier(TextBoxRoom())
    }
}

private struct TextBoxRoom: ViewModifier {
    @State private var room: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .environment(\.textBoxRoom, room)
            .background {
                Color.clear
                    .ignoresSafeArea(.keyboard)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0 }
            }
    }
}

extension EnvironmentValues {
    /// The height of the screen a text box stands on, without the keyboard; 0 while it is not known.
    @Entry fileprivate var textBoxRoom: CGFloat = 0
}
