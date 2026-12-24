import PrestoCVPresentation
import SwiftUI

/// How the list shows a CV (#694): the arrangement of the view model decides which.
enum CVRowForm {
    /// A row with a small page
    case row
    /// The card of the CV saved last, with its page and the buttons Export PDF and Duplicate
    case card
    /// The one CV of the list, its page large, with the buttons Edit and Export PDF
    case onlyCV
}

extension CVRow {
    /// The page of the CV as the folder draws it, in the colours of its palette; nil while its look is not known.
    var pageLook: PageLook? {
        guard let look else { return nil }
        let palette = PagePalette(ink: Self.components(look.primary), page: Self.components(look.background))
        return PageLook(sketch: look.sketch.pageSketch, palette: palette)
    }

    private static func components(_ rgb: LookChoice.RGB) -> (red: Double, green: Double, blue: Double) {
        (rgb.red, rgb.green, rgb.blue)
    }
}

extension CVPageSketch {
    /// The sketch of the folder for the view model's sketch of a design.
    var pageSketch: PageSketch {
        switch self {
        case .professional: .professional
        case .modern: .modern
        case .minimal: .minimal
        case .compact: .compact
        case .plain: .plain
        }
    }
}
