import SwiftUI

/// A line about a whole chat, such as what becomes of the answers (#719), in grey. It stands in the bar where the person
/// writes; at the accessibility text sizes, where it would take the room of the question, it scrolls with the messages
/// instead. The screen puts one in each place, and only the one that fits the text size shows.
struct ChatFootnote: View {
    /// Where one of the two stands.
    enum Place {
        case bar
        case messages
    }

    private let words: LocalizedStringResource
    private let place: Place
    @Environment(\.dynamicTypeSize) private var textSize

    init(_ words: LocalizedStringResource, in place: Place) {
        self.words = words
        self.place = place
    }

    var body: some View {
        if textSize.isAccessibilitySize == (place == .messages) {
            WholeWordsText(words)
                .footerTextStyle()
        }
    }
}
