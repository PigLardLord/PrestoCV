import SwiftUI
import Testing
@testable import PrestoCV

/// A large symbol (`Glyph`) draws at the default text size exactly as the symbol sized by hand that it replaced, and
/// grows with the text, as the title under it does.
@Suite("Glyph: the size of a large symbol, and how it grows with the text")
@MainActor
struct GlyphTests {
    /// Each size of `Glyph.Size`, the symbol it is measured with, and the points of the token that sized the symbol by
    /// hand before
    private static let sizes: [(size: Glyph.Size, symbol: Symbol, points: CGFloat)] = [
        (size: .state, symbol: .preview, points: IconSize.state),
        (size: .openingTile, symbol: .tips, points: IconSize.openingTile),
    ]

    #if os(iOS)
    /// The height the view takes in a column as wide as an iPhone's, at the text size given, as its parent sees it.
    private func height(of view: AnyView, at size: DynamicTypeSize) throws -> CGFloat {
        let renderer = ImageRenderer(content: view.dynamicTypeSize(size))
        renderer.proposedSize = ProposedViewSize(width: 360, height: nil)
        var laidOut: CGSize?
        renderer.render { size, _ in laidOut = size }
        return try #require(laidOut, "The renderer laid the symbol out").height
    }

    @Test("At the default text size a glyph is as tall as the symbol sized by hand with its token")
    func sizeAtTheDefault() throws {
        for glyph in Self.sizes {
            let byHand = Image(symbol: glyph.symbol).font(.system(size: glyph.points))
            let drawn = try height(of: AnyView(Glyph(glyph.symbol, size: glyph.size)), at: .large)
            let expected = try height(of: AnyView(byHand), at: .large)

            #expect(
                drawn == expected,
                "A glyph of size `\(glyph.size)` is `\(drawn)` points tall at `large`; expected `\(expected)`."
            )
        }
    }

    @Test("At the largest text size a glyph is taller than at the default")
    func growsWithTheText() throws {
        for glyph in Self.sizes {
            let normal = try height(of: AnyView(Glyph(glyph.symbol, size: glyph.size)), at: .large)
            let largest = try height(of: AnyView(Glyph(glyph.symbol, size: glyph.size)), at: .accessibility5)
            let message = "A glyph of size `\(glyph.size)` is `\(largest)` points tall at `accessibility5`; "
                + "expected more than `\(normal)`."

            #expect(largest > normal, Comment(rawValue: message))
        }
    }
    #endif

    @Test("The test measures every size of Glyph.Size")
    func measuresEverySize() {
        let measured = Set(Self.sizes.map { $0.size })

        #expect(
            measured.count == Glyph.Size.allCases.count && Self.sizes.count == measured.count,
            "The test measures `\(measured.count)` sizes; Glyph.Size has `\(Glyph.Size.allCases.count)`."
        )
    }
}
