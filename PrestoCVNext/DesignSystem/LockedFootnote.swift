import SwiftUI

/// A note in small print under a list, with a lock in front, for what stays private, such as "No account. Your CVs stay
/// on this iPhone." The caller gives the words. VoiceOver reads the words alone: the lock says nothing they do not.
struct LockedFootnote: View {
    private let words: LocalizedStringResource

    init(_ words: LocalizedStringResource) {
        self.words = words
    }

    var body: some View {
        Label {
            Text(words)
        } icon: {
            Image(symbol: .lock)
                .accessibilityHidden(true)
        }
        .footerTextStyle()
    }
}
