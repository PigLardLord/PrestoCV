import SwiftUI

/// A row that acts when the person taps it: it copies, shares, clears, buys, or opens a sheet. The row owns what makes
/// it easy to tap: it takes the width it is given with its label at the leading edge, it is at least as tall as a tap
/// target, and a tap anywhere on it counts. The caller gives the words, or the words with the symbol of a role, and
/// the action. A row that removes takes the system's destructive role. The hint, the identifier and what the action
/// presents stay with the caller.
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

    /// A row whose label changes with a state: the caller writes each state as words or as words with a symbol.
    init(action: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        role = nil
        self.action = action
        self.label = label()
    }

    var body: some View {
        Button(role: role, action: action) {
            label
                .frame(maxWidth: .infinity, minHeight: TapTarget.minimumHeight, alignment: .leading)
                .contentShape(Rectangle())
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
