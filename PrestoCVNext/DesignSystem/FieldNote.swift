import SwiftUI

/// A note under a field about the text in it, such as text that cannot be read as an e-mail address: a warning symbol
/// and what to do. It is for the eye only: the field carries its words for VoiceOver (`LabeledField`), so that they are
/// read with the field and not a second time.
///
/// The note takes the height its lines need, whatever the row around it: in a form row that also holds a field of
/// several lines (a job's description), the form gave the note the height of one line and cut the rest.
struct FieldNote: View {
    private let words: LocalizedStringResource

    init(_ words: LocalizedStringResource) {
        self.words = words
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(.statusProblem)
            WholeWordsText(words)
                .foregroundStyle(.secondary)
        }
        .font(.note)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityHidden(true)
    }
}
