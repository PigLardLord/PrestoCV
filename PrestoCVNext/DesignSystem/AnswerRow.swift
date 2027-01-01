import SwiftUI

/// What the person answered to a question, and the small button that asks it again (#720): the answer over its
/// question, and under them the warnings on what the answer leaves to check. A card of answers has one row for each. At
/// the accessibility text sizes the button goes under the words. VoiceOver reads the words, then the button, which says
/// its question too: a card of several answers has the same button in each row.
struct AnswerRow: View {
    private let answer: LocalizedStringResource
    private let question: LocalizedStringResource
    private let warnings: [LocalizedStringResource]
    private let action: NoticeAction

    init(
        _ answer: LocalizedStringResource, question: LocalizedStringResource, warnings: [LocalizedStringResource] = [],
        action: NoticeAction
    ) {
        self.answer = answer
        self.question = question
        self.warnings = warnings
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
                ForEach(Array(warnings.enumerated()), id: \.offset) { _, warning in
                    FieldNote(warning)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            // The notes are for the eye alone: their words are read after the question, one after the other
            .accessibilityValue(Text(verbatim: warnings.map { String(localized: $0) }.joined(separator: " ")))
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
