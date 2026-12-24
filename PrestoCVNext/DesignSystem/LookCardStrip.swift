import SwiftUI

/// The look cards of one part of the look (#699), in a row that scrolls sideways, so that it holds as many designs,
/// colours or fonts as the app offers. The row opens on its chosen card, scrolled the least that brings it in sight, so a
/// choice past the screen's edge (a choice from an earlier version stands last) shows its ring without a swipe, and
/// scrolls again when that card changes or moves to another `place`, as a kept design does when designs join before it
/// (#566); each card carries its `id`, which the caller gives as `chosen`. At the accessibility text sizes, where each card is a row,
/// the cards stand one under the other and the page scrolls them.
struct LookCardStrip<Chosen: Hashable, Content: View>: View {
    @Environment(\.dynamicTypeSize) private var textSize
    private let chosen: Chosen?
    private let place: Int?
    private let content: Content

    init(chosen: Chosen?, place: Int?, @ViewBuilder content: () -> Content) {
        self.chosen = chosen
        self.place = place
        self.content = content()
    }

    var body: some View {
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.small) {
                content
            }
        } else {
            ScrollViewReader { row in
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: Spacing.small) {
                        content
                    }
                }
                .scrollIndicators(.hidden)
                .onAppear { bringChosenInSight(row) }
                .onChange(of: Opening(chosen: chosen, place: place)) { bringChosenInSight(row) }
            }
        }
    }

    /// The chosen card and its place: the row scrolls again when either changes.
    private struct Opening: Equatable {
        let chosen: Chosen?
        let place: Int?
    }

    /// Scrolls the row the least that shows the chosen card whole; a card already in sight stays where it is.
    private func bringChosenInSight(_ row: ScrollViewProxy) {
        guard let chosen else { return }
        row.scrollTo(chosen)
    }
}
