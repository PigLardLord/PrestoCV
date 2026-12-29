import SwiftUI

/// A row the person ticks to take a thing and taps again to give it back, such as a phrase for the CV (#720): its mark
/// (`StateMark`), level with the first line, then the words. The whole row takes the tap. At the accessibility text
/// sizes the mark stands over the words. The caller gives VoiceOver the words of the mark, as the row's value.
struct StateMarkRow<Words: View>: View {
    private let mark: StateMark
    private let action: () -> Void
    private let words: Words

    init(_ mark: StateMark, action: @escaping () -> Void, @ViewBuilder words: () -> Words) {
        self.mark = mark
        self.action = action
        self.words = words()
    }

    var body: some View {
        Button(action: action) {
            SideBySide(.markAndWords) {
                StateMarkImage(mark)
                words
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: TapTarget.minimumHeight)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
