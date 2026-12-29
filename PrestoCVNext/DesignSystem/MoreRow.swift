import SwiftUI

/// The last row of a list that shows a few of its rows first: it shows the others (#720). Its words say how many, and
/// an arrow down stands at the far side. The whole row takes the tap.
struct MoreRow: View {
    private let words: LocalizedStringResource
    private let action: () -> Void

    init(_ words: LocalizedStringResource, action: @escaping () -> Void) {
        self.words = words
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.small) {
                WholeWordsText(words)
                    .foregroundStyle(Color.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(symbol: .showsMore)
                    .font(.noteStrong)
                    .foregroundStyle(Color.secondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: TapTarget.minimumHeight)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
