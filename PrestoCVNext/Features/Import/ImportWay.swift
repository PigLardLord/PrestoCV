import SwiftUI

/// The ways to import a file that stand as rows under the box for the text, and the look of each: its symbol and the
/// colour of its tile. The PDF has the colour of the import among the ways to start a CV, and LinkedIn's archive
/// has a colour of its own.
enum ImportWay: CaseIterable {
    case pdf
    case linkedInArchive

    var symbol: Symbol {
        switch self {
        case .pdf: Symbol.file
        case .linkedInArchive: Symbol.archive
        }
    }

    var tile: TileColour {
        switch self {
        case .pdf: TileColour.accent
        case .linkedInArchive: TileColour.violet
        }
    }
}
