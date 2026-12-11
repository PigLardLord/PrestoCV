import SwiftUI
import Testing
@testable import PrestoCV

/// A design's name stays whole in its tile, and four designs share one line on an iPhone 390 points wide or more (#644):
/// the tile's least width is the most that lets four fit and what the longest names, "Professionale" and "Professionnel",
/// need.
@Suite("LookTile: each design's name fits the tile's least width on one line")
@MainActor
struct LookTileTests {
    nonisolated private static let languages = ["de", "en", "es", "fr", "it", "pt"]
    nonisolated private static let designs = ["design.compact", "design.minimal", "design.modern", "design.professional"]

    private static let gaps = 3 * Spacing.small
    private static let margins = 2 * Spacing.medium

    @Test("Four tiles of the usual size's least width fit an iPhone 390 points wide, and a point more does not")
    func fourTilesFitTheNarrowestCommonPhone() {
        #expect(4 * LookTile.usualSizeMinimumWidth + Self.gaps + Self.margins <= 390)
        #expect(4 * (LookTile.usualSizeMinimumWidth + 1) + Self.gaps + Self.margins > 390)
    }

    @Test("At the usual text size and the next one up, every name of a design in every language fits the least width",
          arguments: languages)
    func namesFit(language: String) throws {
        for size in [DynamicTypeSize.small, .large, .xLarge] {
            for code in Self.designs {
                var resource = LookName.offered(code)
                resource.locale = Locale(identifier: language)
                let name = String(localized: resource)
                let renderer = ImageRenderer(content: Text(verbatim: name).font(.footnote).dynamicTypeSize(size))
                var width: CGFloat?
                renderer.render { laidOut, _ in width = laidOut.width }
                let measured = try #require(width, "The renderer laid \(name) out")
                #expect(measured <= LookTile.minimumWidth(at: size), "\(language) \(name) at \(size): \(measured) points")
            }
        }
    }
}
