import SwiftUI

/// A row that leaves the app: its words in the primary colour and an arrow, where a row that stays in the app has a
/// chevron. The whole row takes the tap.
struct LinkRow: View {
    private let title: LocalizedStringKey
    private let hint: LocalizedStringKey
    private let destination: URL

    init(_ title: LocalizedStringKey, hint: LocalizedStringKey, destination: URL) {
        self.title = title
        self.hint = hint
        self.destination = destination
    }

    var body: some View {
        Link(destination: destination) {
            HStack(spacing: Spacing.small) {
                Text(title)
                    .foregroundStyle(.primary)
                Spacer(minLength: Spacing.small)
                Image(symbol: .opensOutside)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: TapTarget.minimumHeight)
            .contentShape(Rectangle())
        }
        .accessibilityHint(Text(hint))
    }
}
