import SwiftUI

extension View {
    /// A little room above and under a text on several lines, so that its lines do not touch the edges of the capsule
    /// they stand in (#1012); none around a text on one line, and none at the default text size or under it, where two
    /// lines are less tall than a tap target.
    func roomAroundLines() -> some View {
        modifier(RoomAroundLines())
    }
}

extension DynamicTypeSize {
    /// Whether the person chose a text larger than the size the system starts from.
    var isOverTheDefault: Bool { self > .large }
}

private struct RoomAroundLines: ViewModifier {
    @Environment(\.dynamicTypeSize) private var textSize

    func body(content: Content) -> some View {
        LinesWithRoom(room: textSize.isOverTheDefault ? Spacing.small : 0) { content }
    }
}

/// Adds `room` above and under its text where the text takes several lines: its last line then stands on another
/// baseline than its first.
private struct LinesWithRoom: Layout {
    let room: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let text = subviews.first?.dimensions(in: proposal) else { return .zero }
        let margin = self.margin(of: text)
        return CGSize(width: text.width, height: margin + text.height + margin)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: proposal)
    }

    private func margin(of text: ViewDimensions) -> CGFloat {
        text[VerticalAlignment.lastTextBaseline] > text[VerticalAlignment.firstTextBaseline] ? room : 0
    }
}
