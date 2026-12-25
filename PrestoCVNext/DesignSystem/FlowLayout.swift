import SwiftUI

/// Pieces side by side, as many on a line as the width holds, then on the next line, each line at the leading edge,
/// such as the chips of the skills (#697). A piece wider than the line takes the line's width, so that its words are
/// cut rather than the line overflowing. At the accessibility text sizes each piece stands on a line of its own, where
/// two would barely fit. The pieces of a line keep the small gap between them; the lines stand edge to edge,
/// since a chip's tap target already leaves room above and under its capsule. In a language read from the right, the
/// lines start at the right.
struct FlowLayout<Content: View>: View {
    private let content: Content
    @Environment(\.dynamicTypeSize) private var textSize

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        FlowArrangement(onePerLine: textSize.isAccessibilitySize) {
            content
        }
    }
}

/// The layout of `FlowLayout`: it measures each piece at the width it is offered and places it where `FlowLines`
/// says.
private struct FlowArrangement: Layout {
    let onePerLine: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        return FlowLines.placed(sizes(of: subviews, width: width), width: width, onePerLine: onePerLine).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = sizes(of: subviews, width: bounds.width)
        let placed = FlowLines.placed(sizes, width: bounds.width, onePerLine: onePerLine)
        for (subview, frame) in zip(subviews, placed.frames) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), anchor: .topLeading,
                proposal: ProposedViewSize(frame.size))
        }
    }

    private func sizes(of subviews: Subviews, width: CGFloat) -> [CGSize] {
        subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
    }
}

/// Where each piece of a flow stands, from the sizes of the pieces and the width of the lines: the arithmetic of
/// `FlowLayout`, apart from the views, so that a test reads it.
enum FlowLines {
    /// The frame of each piece, in the order of `sizes`, and the size of the whole. A piece goes on the line when its
    /// width and the gap before it still fit, else on a new line under the tallest piece of the line before; with
    /// `onePerLine`, every piece starts a line. No piece is wider than `width`.
    static func placed(_ sizes: [CGSize], width: CGFloat, onePerLine: Bool) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0
        var widest: CGFloat = 0
        for size in sizes {
            let pieceWidth = min(size.width, width)
            if !frames.isEmpty, onePerLine || x + Spacing.small + pieceWidth > width {
                y += lineHeight
                x = 0
                lineHeight = 0
            } else if !frames.isEmpty {
                x += Spacing.small
            }
            frames.append(CGRect(x: x, y: y, width: pieceWidth, height: size.height))
            x += pieceWidth
            lineHeight = max(lineHeight, size.height)
            widest = max(widest, x)
        }
        return (frames, CGSize(width: widest, height: y + lineHeight))
    }
}
