import SwiftUI

/// The opening of a page that asks for something: a mark, a title under it and a line of detail, centred on the page's
/// own ground, such as the heart over the tips. It is a row of the page's list, so it scrolls away with it.
///
/// The caller gives the three pieces, so that their words and identifiers stay with the screen. VoiceOver reads the
/// title as a heading.
struct PageOpening<Mark: View, Title: View, Detail: View>: View {
    @ViewBuilder let mark: Mark
    @ViewBuilder let title: Title
    @ViewBuilder let detail: Detail

    var body: some View {
        VStack(spacing: Spacing.medium) {
            mark
            VStack(spacing: Spacing.small) {
                title
                    .font(.screenTitle)
                    .accessibilityAddTraits(.isHeader)
                detail
                    .font(.detail)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
    }
}
