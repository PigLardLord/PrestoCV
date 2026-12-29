import SwiftUI

/// A sentence that stands in a row of its own where a control would be, such as "The record is empty." on the support
/// page: as tall as the row it stands for, so that the form keeps its rhythm.
struct RowText: View {
    private let words: LocalizedStringResource
    @Environment(\.wordsLanguage) private var language

    init(_ words: LocalizedStringResource) {
        self.words = words
    }

    var body: some View {
        Text(words, spokenIn: language)
            .frame(minHeight: TapTarget.minimumHeight)
    }
}
