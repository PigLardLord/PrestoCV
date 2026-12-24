import SwiftUI

/// A button of words with a chevron after them, in the tint and as wide as its words, that opens a page of the app from
/// beside what the page is about, such as See all beside the title of the designs (#699). It is at least a tap target
/// tall and wide, and the whole of it takes the tap. VoiceOver reads the name of the page it opens, which the caller
/// gives with the words; Voice Control takes either. The words, the page's name and the identifier stay with the caller.
struct PageLinkButton: View {
    private let words: LocalizedStringKey
    private let page: LocalizedStringKey
    private let action: () -> Void

    init(_ words: LocalizedStringKey, page: LocalizedStringKey, action: @escaping () -> Void) {
        self.words = words
        self.page = page
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.tight) {
                Text(words)
                Image(symbol: .opensPage)
                    .font(.noteStrong)
                    .accessibilityHidden(true)
            }
            .font(.detail)
            .frame(minWidth: TapTarget.minimumHeight, minHeight: TapTarget.minimumHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(page))
        .accessibilityInputLabels([Text(words), Text(page)])
    }
}
