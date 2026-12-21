import SwiftUI

/// The large button at the bottom of a sheet (#699), for its one main action, such as sending the PDF: words with a
/// symbol, as wide as the sheet, in the look of the main action of a bar (`prominentBarButton()`), whose white label
/// reads on its fill in every appearance. A screen pins it under its scroll with `safeAreaInset(edge: .bottom)`, so it
/// stays in reach and the last lines scroll above it. It is at least a tap target tall and grows with the text; the
/// caller gives the words as a key, the symbol role, the action and the identifier, and sets what VoiceOver reads of
/// its state.
struct BottomButton: View {
    private let words: LocalizedStringKey
    private let symbol: Symbol
    private let action: () -> Void

    init(_ words: LocalizedStringKey, symbol: Symbol, action: @escaping () -> Void) {
        self.words = words
        self.symbol = symbol
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label(words, symbol: symbol)
                .frame(maxWidth: .infinity, minHeight: TapTarget.minimumHeight)
        }
        .prominentBarButton()
        .padding(.horizontal, Spacing.medium)
        .padding(.bottom, Spacing.small)
    }
}
