import SwiftUI

/// A value to check, as a row that leads to its field: the mark of something to check, where the value stands, the
/// person's own text, why to check it, and the chevron of a row that goes on (#700). A tap anywhere on it acts.
///
/// The row is an `ActionRow`, so its texts name their colours: a hierarchical style would take the tint. VoiceOver
/// reads it as one button, the place first; the mark says nothing, since the reason does. The hint and the identifier
/// stay with the caller.
struct ReviewRow: View {
    private let place: LocalizedStringResource
    private let value: String
    private let reason: LocalizedStringResource
    private let action: () -> Void

    init(
        _ place: LocalizedStringResource, value: String, reason: LocalizedStringResource, action: @escaping () -> Void
    ) {
        self.place = place
        self.value = value
        self.reason = reason
        self.action = action
    }

    var body: some View {
        ActionRow(action: action) {
            HStack(spacing: Spacing.medium) {
                Image(symbol: .toCheck)
                    .font(.bodyText)
                    .foregroundStyle(Color.statusCaution)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.tight) {
                    WholeWordsText(place)
                        .font(.noteStrong)
                        .foregroundStyle(Color.secondary)
                    WholeWordsText(verbatim: value)
                        .font(.lead)
                        .foregroundStyle(Color.primary)
                    WholeWordsText(reason)
                        .font(.note)
                        .foregroundStyle(Color.secondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(symbol: .opensPage)
                    .font(.noteStrong)
                    .foregroundStyle(Color.secondary)
                    .accessibilityHidden(true)
            }
        }
    }
}
