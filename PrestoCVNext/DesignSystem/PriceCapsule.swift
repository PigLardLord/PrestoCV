import SwiftUI

/// The price at the end of a row that buys, in the deep accent on a grey capsule. It is no button of its own: the row
/// around it takes the tap.
struct PriceCapsule: View {
    private let price: String

    init(_ price: String) {
        self.price = price
    }

    var body: some View {
        Text(verbatim: price)
            .figure()
            .font(.groupLabel)
            .foregroundStyle(.borderedLabel)
            .padding(.horizontal, Spacing.medium)
            .frame(minHeight: PriceCapsuleSize.minimumHeight)
            .background(.fill.tertiary, in: .capsule)
    }
}

/// The label of a row that buys: a symbol tile, what is bought, and its price, or a spinner while the purchase runs. It
/// goes inside an `ActionRow`.
struct PricedWords: View {
    private let words: LocalizedStringResource
    private let symbol: Symbol
    private let colour: TileColour
    private let price: String
    private let isBuying: Bool

    init(_ words: LocalizedStringResource, symbol: Symbol, colour: TileColour, price: String, isBuying: Bool) {
        self.words = words
        self.symbol = symbol
        self.colour = colour
        self.price = price
        self.isBuying = isBuying
    }

    var body: some View {
        NameAndValue {
            TiledWords(words, symbol: symbol, colour: colour)
        } value: {
            if isBuying {
                ProgressView()
                    .frame(minHeight: PriceCapsuleSize.minimumHeight)
            } else {
                PriceCapsule(price)
            }
        }
    }
}
