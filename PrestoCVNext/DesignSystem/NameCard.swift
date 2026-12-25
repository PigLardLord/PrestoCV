import SwiftUI

/// The card of a person's CV (#696): a small page of the CV, the person's name large, their job title under it, a line
/// for each way to reach them with its symbol, and the chevron of a card that opens a page. A tap anywhere on it acts,
/// such as opening the page of the personal details.
///
/// The caller gives plain strings: the name, or nil for the placeholder, which shows in grey; the job title, or nil;
/// the lines, each with its symbol role; the look of the page, nil until it is known (the page is then a grey outline,
/// `CVPageThumbnail`); the label VoiceOver reads; and the action. The card takes the width it is given, whatever it is.
///
/// It is an `ActionRow`: at least a tap target tall, and a tap anywhere on it counts. Its texts read as text, never in
/// the tint, and VoiceOver reads it as one button with the caller's label; the hint and the identifier stay with the
/// caller. At the accessibility text sizes the page stands above the words, so that they take the whole width.
struct NameCard: View {
    private let name: String?
    private let placeholder: LocalizedStringResource
    private let detail: String?
    private let lines: [(symbol: Symbol, text: String)]
    private let look: PageLook?
    private let label: String
    private let action: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    /// The share of the secondary grey that the chevron keeps, which makes it as light as the system's tertiary label.
    private static let chevronOpacity = 0.5

    init(
        name: String?, placeholder: LocalizedStringResource, detail: String?, lines: [(symbol: Symbol, text: String)],
        look: PageLook?, label: String, action: @escaping () -> Void
    ) {
        self.name = name
        self.placeholder = placeholder
        self.detail = detail
        self.lines = lines
        self.look = look
        self.label = label
        self.action = action
    }

    var body: some View {
        ActionRow(action: action) {
            content
                .padding(.vertical, Spacing.small)
        }
        .accessibilityLabel(Text(verbatim: label))
    }

    @ViewBuilder
    private var content: some View {
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.small) {
                CVPageThumbnail(look, size: .small)
                HStack(spacing: Spacing.small) {
                    words
                    chevron
                }
            }
        } else {
            HStack(spacing: Spacing.medium) {
                CVPageThumbnail(look, size: .small)
                words
                chevron
            }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: Spacing.tight) {
            nameText
                .font(.screenTitle)
            if let detail {
                Text(verbatim: detail)
                    .font(.detail)
                    .foregroundStyle(Color.secondary)
            }
            ForEach(lines.indices, id: \.self) { index in
                HStack(spacing: Spacing.small) {
                    Image(symbol: lines[index].symbol)
                        .accessibilityHidden(true)
                    Text(verbatim: lines[index].text)
                }
                .font(.note)
                .foregroundStyle(Color.secondary)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var nameText: some View {
        if let name {
            Text(verbatim: name)
                .foregroundStyle(Color.primary)
        } else {
            Text(placeholder)
                .foregroundStyle(Color.secondary)
        }
    }

    private var chevron: some View {
        Image(symbol: .opensPage)
            .font(.noteStrong)
            .foregroundStyle(Color.secondary.opacity(Self.chevronOpacity))
            .accessibilityHidden(true)
    }
}
