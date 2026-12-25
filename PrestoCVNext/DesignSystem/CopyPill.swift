import SwiftUI

/// The small button beside a text the person may take whole: a symbol and a word on a grey capsule, which says so once
/// the text is copied, and copies again (#700). It takes its own tap, so that in a row of a list it never selects the
/// row, and its tap area is a full tap target tall. The copy itself, what VoiceOver says of it and the identifier stay
/// with the caller.
struct CopyPill: View {
    private let title: LocalizedStringKey
    private let copied: LocalizedStringKey
    private let isCopied: Bool
    private let action: () -> Void

    init(_ title: LocalizedStringKey, copied: LocalizedStringKey, isCopied: Bool, action: @escaping () -> Void) {
        self.title = title
        self.copied = copied
        self.isCopied = isCopied
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            // Not a `Label`: a list gives its symbol a column of its own and left the word no width (#700)
            HStack(spacing: Spacing.small) {
                Image(symbol: isCopied ? .copied : .copy)
                    .accessibilityHidden(true)
                Text(isCopied ? copied : title)
            }
                .font(.groupLabel)
                .foregroundStyle(Color.primary)
                .padding(.horizontal, Spacing.medium)
                .padding(.vertical, Spacing.small)
                .background(.fill.tertiary, in: .capsule)
                .frame(minHeight: TapTarget.minimumHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .fixedSize(horizontal: true, vertical: false)
    }
}
