import SwiftUI
import Testing
@testable import PrestoCV

/// A design's name stays whole in its card (#644): the card's least width is what the longest names, "Professionale"
/// and "Professionnel", need. The cards stand in a row that scrolls sideways (#699), so no count of cards must fit a
/// line.
@Suite("LookTile: each design's name fits the card's least width on one line")
@MainActor
struct LookTileTests {
    nonisolated private static let languages = ["de", "en", "es", "es-ES", "fr", "it", "pt", "pt-PT"]
    nonisolated private static let designs = ["design.compact", "design.minimal", "design.modern", "design.professional"]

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
