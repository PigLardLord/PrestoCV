import SwiftUI

/// The sign in front of the words of a row as wide as its words (`ActionRow(_:sign:action:)`): its symbol and the
/// colour of the symbol. The words stay in the text colour, so the sign says what the row does and the words say it
/// again.
enum RowSign: Hashable, Sendable {
    /// The row adds an entry to a section: a plus in a green circle
    case add

    fileprivate var symbol: Symbol {
        switch self {
        case .add: .addEntry
        }
    }

    fileprivate var colour: Color {
        switch self {
        case .add: Color.addMark
        }
    }
}

/// The label of a row with a sign: the sign in its colour, then the words in the text colour. A screen does not write
/// it; `ActionRow(_:sign:action:)` makes it.
struct SignedWords: View {
    let words: LocalizedStringResource
    let sign: RowSign

    var body: some View {
        Label {
            Text(words)
                .foregroundStyle(Color.primary)
        } icon: {
            Image(symbol: sign.symbol)
                .foregroundStyle(sign.colour)
        }
    }
}
