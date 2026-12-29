import SwiftUI

/// What the person decided on a text, in a row (#993): the decision, the place of the text and the text on one line,
/// and at the far side the button that takes the decision back or opens it again. A green tick stands before a decision
/// just made. At the accessibility text sizes the pieces stand one under the other and the text shows whole. VoiceOver
/// reads the words as one element, the text whole, then the button; the screen moves it to the words by their name.
struct DecidedRow<Focus: Hashable>: View {
    private let decision: LocalizedStringResource
    private let place: String
    private let text: String
    private let isNew: Bool
    private let problem: LocalizedStringResource?
    private let action: NoticeAction?
    private let voiceOver: AccessibilityFocusState<Focus?>.Binding
    private let name: Focus
    @Environment(\.dynamicTypeSize) private var textSize

    init(
        _ decision: LocalizedStringResource, place: String, text: String, isNew: Bool,
        problem: LocalizedStringResource?, action: NoticeAction?,
        voiceOver: AccessibilityFocusState<Focus?>.Binding, as name: Focus
    ) {
        self.decision = decision
        self.place = place
        self.text = text
        self.isNew = isNew
        self.problem = problem
        self.action = action
        self.voiceOver = voiceOver
        self.name = name
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            SideBySide(.tileAndWords) {
                if isNew {
                    StateMarkImage(.taken)
                }
                words
                if let action {
                    TintedButton(action)
                }
            }
            if let problem {
                FieldNote(problem)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
    }

    private var words: some View {
        VStack(alignment: .leading) {
            WholeWordsText(decision)
            WholeWordsText(verbatim: place)
                .font(.note)
                .foregroundStyle(Color.secondary)
            Text(verbatim: text)
                .font(.detail)
                .foregroundStyle(Color.secondary)
                .lineLimit(textSize.isAccessibilitySize ? nil : 1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityFocused(voiceOver, equals: name)
    }
}
