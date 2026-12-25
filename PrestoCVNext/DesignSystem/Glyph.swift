import SwiftUI

/// A large symbol that opens a screen or stands where content will be. It grows with the person's text size, as the
/// title under it does, and VoiceOver skips it: the words beside it say what it shows. The caller sets its colour.
struct Glyph: View {
    /// How large the symbol is at the default text size
    enum Size: CaseIterable {
        /// A state screen: empty, failed, not ready yet
        case state
        /// The large tile that opens a page
        case openingTile

        fileprivate var points: CGFloat {
            switch self {
            case .state: IconSize.state
            case .openingTile: IconSize.openingTile
            }
        }
    }

    private let symbol: Symbol
    @ScaledMetric private var points: CGFloat

    init(_ symbol: Symbol, size: Size) {
        self.symbol = symbol
        _points = ScaledMetric(wrappedValue: size.points, relativeTo: .largeTitle)
    }

    var body: some View {
        Image(symbol: symbol)
            .font(.system(size: points))
            .accessibilityHidden(true)
    }
}
