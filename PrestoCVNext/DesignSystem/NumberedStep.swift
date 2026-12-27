import SwiftUI

/// One step of a guide whose steps are done in order, such as those that download an archive (#749): its number, a
/// quiet mark in a column of its own, and its words beside it. At the accessibility text sizes the number stands over
/// the words, which keep the whole width. VoiceOver reads the step as one text, its number first. The caller gives the
/// number, the words, which leave the number out, and the identifier.
struct NumberedStep: View {
    private let number: Int
    private let words: LocalizedStringResource

    init(_ number: Int, _ words: LocalizedStringResource) {
        self.number = number
        self.words = words
    }

    var body: some View {
        SideBySide(.numberAndWords) {
            Text(number, format: .number)
                .figure()
                .font(.lead)
                .foregroundStyle(Color.secondary)
            Text(words)
        }
        .accessibilityRepresentation { Text("step.numbered \(number) \(Text(words))") }
    }
}
