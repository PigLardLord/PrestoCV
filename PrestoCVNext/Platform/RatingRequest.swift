import PrestoCVPresentation
import StoreKit
import SwiftUI

extension View {
    /// Asks for a rating with the system's own window each time `rating` says so (#842). The system decides whether the
    /// window shows.
    func asksForARating(_ rating: RatingViewModel) -> some View {
        modifier(RatingRequest(rating: rating))
    }
}

private struct RatingRequest: ViewModifier {
    let rating: RatingViewModel
    @Environment(\.requestReview) private var requestReview

    func body(content: Content) -> some View {
        content.onChange(of: rating.asks) {
            if rating.takeAsk() { requestReview() }
        }
    }
}
