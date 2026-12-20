import SwiftUI

/// The look cards of one part of the look (#699), in a row that scrolls sideways, so that it holds as many designs,
/// colours or fonts as the app offers. At the accessibility text sizes, where each card is a row, the cards stand one
/// under the other and the page scrolls them.
struct LookCardStrip<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var textSize
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.small) {
                content
            }
        } else {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: Spacing.small) {
                    content
                }
            }
            .scrollIndicators(.hidden)
        }
    }
}
