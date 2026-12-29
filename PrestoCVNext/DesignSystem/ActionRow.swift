import SwiftUI

/// A row that acts when the person taps it: it copies, shares, clears, buys, or opens a sheet. The row owns what makes
/// it easy to tap: it takes the width it is given with its label at the leading edge, it is at least as tall as a tap
/// target, and a tap anywhere on it counts. The caller gives the words, or the words with the symbol of a role, and
/// the action. A row that removes takes the system's destructive role. The hint, the identifier and what the action
/// presents stay with the caller.
///
/// Its form with a sign (`init(_:sign:action:)`) is a row of a form or a list as wide as its words, with a sign in
/// front (`RowSign`), such as the row that adds an entry in the editor (#696) and the row that removes one (#698), which
/// takes the destructive role and stands in the middle of the row. It sets no height of its own: the system's row gives
/// it its height, at least a tap target, and takes the tap anywhere on the row, where the frame of the other forms
/// would make the row 22 points taller.
///
/// A label written by the caller is words, words with a symbol, or one view of this folder: the label family of
/// `LookValuesTests` reads it as it reads the label of a `Button`.
///
/// Not to be taken for `RowAction` of `PrestoCVPresentation`, which is one action of a row of the CV list (rename,
/// duplicate, delete) and no view.
struct ActionRow<Label: View>: View {
    private let role: ButtonRole?
    private let action: () -> Void
    private let label: Label
    /// The form with a sign: the system's row gives it its height and its tap area.
    private var isInASystemRow = false
    @Environment(\.isEnabled) private var isEnabled

    /// A row whose label changes with a state: the caller writes each state as words or as words with a symbol.
    init(action: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        role = nil
        self.action = action
        self.label = label()
    }

    var body: some View {
        Button(role: role, action: action) {
            if isInASystemRow {
                words
            } else {
                words
                    .frame(maxWidth: .infinity, minHeight: TapTarget.minimumHeight, alignment: .leading)
                    .contentShape(Rectangle())
            }
        }
    }

    /// The label, in the red that reads on a row when the row removes: the system's red does not (#730). A row that is
    /// off keeps the system's grey, and a row without the role keeps its own colours.
    @ViewBuilder
    private var words: some View {
        if role == .destructive && isEnabled {
            label.foregroundStyle(Color.borderedRemovalLabel)
        } else {
            label
        }
    }
}

extension ActionRow where Label == Text {
    /// A row whose label is its words alone.
    init(_ words: LocalizedStringKey, action: @escaping () -> Void) {
        role = nil
        self.action = action
        label = Text(words)
    }

    /// The same, with a role of the system, such as the one that removes.
    init(_ words: LocalizedStringKey, role: ButtonRole, action: @escaping () -> Void) {
        self.role = role
        self.action = action
        label = Text(words)
    }
}

extension ActionRow where Label == SwiftUI.Label<Text, Image> {
    /// A row whose label is its words with the symbol of a role in front.
    init(_ words: LocalizedStringKey, symbol: Symbol, action: @escaping () -> Void) {
        role = nil
        self.action = action
        label = SwiftUI.Label(words, symbol: symbol)
    }
}

extension ActionRow where Label == TiledWords {
    /// A row of a form or a list with a coloured symbol tile in front of its words, such as the one that chooses a PDF.
    /// The system's row gives it its height and takes the tap anywhere on the row.
    init(inFormRow words: LocalizedStringKey, symbol: Symbol, colour: TileColour, action: @escaping () -> Void) {
        role = nil
        self.action = action
        label = TiledWords(words, symbol: symbol, colour: colour)
        isInASystemRow = true
    }
}

extension ActionRow where Label == SignedWords {
    /// A row of a form or a list as wide as its words, with a sign in front, such as the row that adds an entry or the
    /// one that removes it. The sign gives the role. The system's row gives it its height and takes the tap anywhere on
    /// the row.
    init(_ words: LocalizedStringResource, sign: RowSign, action: @escaping () -> Void) {
        role = sign.role
        self.action = action
        label = SignedWords(words: words, sign: sign)
        isInASystemRow = true
    }
}
