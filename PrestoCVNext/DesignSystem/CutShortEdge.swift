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
    private static let fadeHeight: CGFloat = 56

    /// Whether the content is taller than the scroll view: by a point or more, as heights are rounded to pixels
    @State private var isCut = false
    /// How strong the fade is, from 0 to 1: full until the end is as near as the fade is tall, then fainter with the
    /// scroll, and gone at the end, where the last button shows whole
    @State private var strength = 0.0

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentSize.height - geometry.containerSize.height >= 1
            } action: { isCut = $1 }
            .onScrollGeometryChange(for: Double.self) { geometry in
                let restBelow = geometry.contentSize.height - geometry.visibleRect.maxY
                return min(max(restBelow / Self.fadeHeight, 0), 1)
            } action: { strength = $1 }
            .overlay(alignment: .bottom) {
                if isCut { edge }
            }
    }

    private var edge: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [Color.groupedBackground.opacity(0), Color.groupedBackground],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: Self.fadeHeight)
            .opacity(strength)
            Divider()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
