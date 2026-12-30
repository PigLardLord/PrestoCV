import SwiftUI

/// The title of a section of a list, such as "Other CVs": in the lead's type, in the secondary colour, so that it reads
/// before the rows and after the screen's title. VoiceOver announces it as a heading. The caller gives the words.
struct SectionHeader: View {
    private let title: LocalizedStringResource
    @Environment(\.wordsLanguage) private var language

    init(_ title: LocalizedStringResource) {
        self.title = title
    }

    var body: some View {
        Text(title, spokenIn: language)
            .font(.lead)
            .foregroundStyle(Color.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}
