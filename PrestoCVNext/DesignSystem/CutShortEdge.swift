import SwiftUI

extension View {
    /// The lower edge of a scroll view that is given less height than its content needs and stands above a grouped
    /// form, such as the notices of the editor at the largest text sizes (#919). While there is more below, the lower
    /// end fades into the form's ground, so that a text cut between two lines does not read as complete; the fade goes
    /// as the content reaches its end. A separator line closes the block, so that what the form scrolls up to it does
    /// not read as part of it. Content that fits shows neither.
    func cutShortEdge() -> some View {
        modifier(CutShortEdge())
    }
}

private struct CutShortEdge: ViewModifier {
    /// About a line of text at the largest sizes, so that the last line that shows is the one that fades
    private static let tallestFade: CGFloat = 56
    /// The part of a short block that may fade, so that one on a phone on its side still shows its words
    private static let largestShare: CGFloat = 1.0 / 3

    /// The height the block has on the screen. Not taken from the scroll geometry: under a bar the scroll view reaches
    /// behind it, and its container's height with it
    @State private var room: CGFloat = 0
    @State private var reach = Reach()

    /// How tall the content is, and how far it was scrolled: 0 at rest.
    private struct Reach: Equatable {
        var contentHeight: CGFloat = 0
        var scrolled: CGFloat = 0
    }

    /// How a block whose content does not fit is drawn at its lower edge.
    private struct Cut {
        let fadeHeight: CGFloat
        /// From 0 to 1: full until the end is as near as the fade is tall, then fainter with the scroll, and gone at
        /// the end, where the last button shows whole
        let strength: Double

        /// Nil when the content is less than a point taller than its room, as heights are rounded to pixels.
        init?(_ reach: Reach, in room: CGFloat) {
            let hidden = reach.contentHeight - room
            guard room > 0, hidden >= 1 else { return nil }
            fadeHeight = min(CutShortEdge.tallestFade, room * CutShortEdge.largestShare)
            strength = min(max((hidden - reach.scrolled) / fadeHeight, 0), 1)
        }
    }

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Reach.self) { geometry in
                Reach(contentHeight: geometry.contentSize.height,
                      scrolled: geometry.contentOffset.y + geometry.contentInsets.top)
            } action: { reach = $1 }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0 }
            .overlay(alignment: .bottom) {
                if let cut = Cut(reach, in: room) { edge(of: cut) }
            }
    }

    private func edge(of cut: Cut) -> some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [Color.groupedBackground.opacity(0), Color.groupedBackground],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: cut.fadeHeight)
            .opacity(cut.strength)
            Divider()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
