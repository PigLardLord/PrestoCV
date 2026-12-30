import SwiftUI

/// What the person answered to a question, and the small button that asks it again (#720): the answer over its
/// question, and under them a warning on what the answer leaves to check. A card of answers has one row for each. At
/// the accessibility text sizes the button goes under the words. VoiceOver reads the words, then the button, which says
/// its question too: a card of several answers has the same button in each row.
struct AnswerRow: View {
    private let answer: LocalizedStringResource
    private let question: LocalizedStringResource
    private let warning: LocalizedStringResource?
    private let action: NoticeAction

    init(
        _ answer: LocalizedStringResource, question: LocalizedStringResource, warning: LocalizedStringResource? = nil,
        action: NoticeAction
    ) {
        self.answer = answer
        self.question = question
        self.warning = warning
        self.action = action
    }

    var body: some View {
        SideBySide(.rowParts) {
            VStack(alignment: .leading, spacing: Spacing.tight) {
                WholeWordsText(answer)
                    .font(.lead)
                WholeWordsText(question)
                    .font(.detail)
                    .foregroundStyle(Color.secondary)
                if let warning {
                    FieldNote(warning)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            // The note is for the eye alone: its words are read after the question
            .accessibilityValue(warning.map { Text($0) } ?? Text(verbatim: ""))
            button
        }
    }

    @ViewBuilder
    private var button: some View {
        let base = MiniButton(action.title, emphasis: action.emphasis, action: action.perform)
            .accessibilityLabel(
                Text(verbatim: [action.label ?? action.title, question].map { String(localized: $0) }
                    .joined(separator: ", ")))
            .accessibilityInputLabels(action.inputLabels.map { Text($0) })
        if let identifier = action.identifier {
            base.accessibilityIdentifier(identifier)
        } else {
            base
        }
    }
}
