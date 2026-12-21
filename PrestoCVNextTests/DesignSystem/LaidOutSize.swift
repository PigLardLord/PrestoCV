#if os(iOS)
import SwiftUI
import Testing

/// The size a view takes in a column `width` points wide (by default as wide as an iPhone's), at the text size given,
/// as its parent sees it: an `ImageRenderer` proposes the width and no height. The suites of the design system measure
/// their pieces with it (`TappableRowTests`, `SideBySideTests`).
@MainActor
func laidOutSize(of view: some View, at textSize: DynamicTypeSize, width: CGFloat = 360) throws -> CGSize {
    let renderer = ImageRenderer(content: view.dynamicTypeSize(textSize))
    renderer.proposedSize = ProposedViewSize(width: width, height: nil)
    var laidOut: CGSize?
    renderer.render { size, _ in laidOut = size }
    return try #require(laidOut, "The renderer laid the view out")
}

/// The first and the last column of points where a view draws, laid out as `laidOutSize(of:at:width:)` lays it out and
/// drawn by Core Graphics into a context of the test's own, at one pixel a point: where its words and its symbols stand
/// in the column.
@MainActor
func drawnColumns(of view: some View, at textSize: DynamicTypeSize, width: CGFloat = 360) throws -> ClosedRange<Int> {
    let renderer = ImageRenderer(content: view.dynamicTypeSize(textSize))
    renderer.proposedSize = ProposedViewSize(width: width, height: nil)
    var drawn: [Int] = []
    var drewIntoContext = false
    renderer.render(rasterizationScale: 1) { size, render in
        let columns = Int(size.width.rounded(.up))
        let rows = Int(size.height.rounded(.up))
        guard columns > 0, rows > 0, let context = CGContext(
            data: nil, width: columns, height: rows, bitsPerComponent: 8, bytesPerRow: columns * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let data = context.data else { return }
        render(context)
        drewIntoContext = true
        let bytes = data.bindMemory(to: UInt8.self, capacity: columns * rows * 4)
        // A pixel draws when it covers at least a quarter of its point
        for index in stride(from: 3, to: columns * rows * 4, by: 4) where bytes[index] > 64 {
            drawn.append((index / 4) % columns)
        }
    }
    try #require(drewIntoContext, "The renderer drew the view into a context of the test's own")
    let first = try #require(drawn.min(), "The view draws something")
    let last = try #require(drawn.max(), "The view draws something")
    return first...last
}
#endif
