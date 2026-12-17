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
#endif
