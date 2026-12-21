import SwiftUI

/// The sign in front of the words of a row as wide as its words (`ActionRow(_:sign:action:)`): its symbol, the colour of
/// the symbol, the role of the row and where its words stand. The words of the row that adds stay in the text colour,
/// so the sign says what the row does and the words say it again; the row that removes takes the system's destructive
/// role, which draws its words in the destructive red, and its bin takes the same red (`removalMark`).
enum RowSign: Hashable, Sendable {
    /// The row adds an entry to a section: a plus in a green circle, at the leading edge
    case add
    /// The row removes an entry: the bin and the words in the destructive red, in the middle of the row
    case remove

    var symbol: Symbol {
        switch self {
        case .add: .addEntry
        case .remove: .delete
        }
    }

    /// The role of the system the row takes: the row that removes takes the destructive one.
    var role: ButtonRole? {
        switch self {
        case .add: nil
        case .remove: .destructive
        }
    }
}

/// The label of a row with a sign: for the row that adds, the sign in its colour, then the words in the text colour; for
/// the row that removes, the bin and the words in the colour of the role, in the middle of the row. A screen does not
/// write it; `ActionRow(_:sign:action:)` makes it.
struct SignedWords: View {
    let words: LocalizedStringResource
    let sign: RowSign

    var body: some View {
        switch sign {
        case .add:
            Label {
                Text(words)
                    .foregroundStyle(Color.primary)
            } icon: {
                Image(symbol: sign.symbol)
                    .foregroundStyle(Color.addMark)
            }
        case .remove:
            // The role colours the words only: in a row of a form the icon of a label takes the tint (#698), so the bin
            // takes the red of the role that removes itself
            Label {
                Text(words)
            } icon: {
                Image(symbol: sign.symbol)
                    .foregroundStyle(Color.removalMark)
            }
            .frame(maxWidth: .infinity)
        }
    }
}
