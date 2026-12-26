import SwiftUI
import Testing
@testable import PrestoCV

/// The look of the rows that import a file (#749): each way has its own symbol and its own tile, and the scan has those
/// of the scan among the ways to start a CV.
@Suite("ImportWay")
struct ImportWayTests {
    @Test("Each way to import a file has its symbol and the colour of its tile", arguments: [
        (ImportWay.pdf, Symbol.file, TileColour.accent),
        (ImportWay.scan, Symbol.scan, TileColour.azure),
        (ImportWay.linkedInArchive, Symbol.archive, TileColour.violet),
    ])
    func look(of way: ImportWay, symbol: Symbol, tile: TileColour) {
        #expect(way.symbol == symbol)
        #expect(way.tile == tile)
    }

    @Test("No two ways to import a file look the same")
    func looksDiffer() {
        #expect(Set(ImportWay.allCases.map(\.symbol)).count == ImportWay.allCases.count)
        #expect(Set(ImportWay.allCases.map(\.tile)).count == ImportWay.allCases.count)
    }
}
