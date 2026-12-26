import SwiftUI

/// The ways to import a file that stand as rows under the box for the text, and the look of each: its symbol and the
/// colour of its tile. The PDF has the colour of the import among the ways to start a CV, and the scan is the same row
/// as there. LinkedIn's archive has a colour that neither of the two uses.
enum ImportWay: CaseIterable {
    case pdf
    case scan
    case linkedInArchive

    var symbol: Symbol {
        switch self {
        case .pdf: Symbol.file
        case .scan: Symbol.scan
        case .linkedInArchive: Symbol.archive
        }
    }

    var tile: TileColour {
        switch self {
        case .pdf: TileColour.accent
        case .scan: TileColour.azure
        case .linkedInArchive: TileColour.violet
        }
    }
}
