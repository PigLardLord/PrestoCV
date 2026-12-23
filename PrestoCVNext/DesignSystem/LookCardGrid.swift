import SwiftUI

/// All the look cards of one part of the look (#699), in a grid that fills the width of its column row after row, such
/// as the page of all the designs, which holds more than a row shows. At the accessibility text sizes, where each card
/// is a row, the cards stand one under the other and the page scrolls them.
struct LookCardGrid<Content: View>: View {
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
            let column = GridItem(
                .adaptive(minimum: LookTile.minimumWidth(at: textSize)), spacing: Spacing.small, alignment: .top)
            LazyVGrid(columns: [column], alignment: .leading, spacing: Spacing.medium) {
                content
            }
        }
    }
}
