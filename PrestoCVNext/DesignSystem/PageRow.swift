import SwiftUI

/// The line of a form that opens a page of its own: a title, under it a line, a level on the right (under the texts at the
/// accessibility sizes), and a chevron. A tap opens the page.
///
/// The texts are the person's own, so they read as text and not as a button: the row sits in a button of a form, where a
/// hierarchical style (`.secondary`, `.tertiary`) takes the tint, so every text of the row names its colour (#622).
struct PageRow: View {
    let title: String
    let line: String?
    let level: Text?
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    /// The share of the secondary grey that the arrow keeps, which makes it as light as the system's tertiary label.
    private static let arrowOpacity = 0.5

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.small) {
                let layout = textSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.small))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.small))
                layout {
                    texts
                    if let level {
                        level.foregroundStyle(Color.secondary)
                    }
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.secondary.opacity(Self.arrowOpacity))
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: TapTarget.minimumHeight, alignment: .leading)
            .contentShape(Rectangle())
        }
    }

    private var texts: some View {
        VStack(alignment: .leading) {
            Text(verbatim: title)
                .foregroundStyle(Color.primary)
            if let line {
                Text(verbatim: line)
                    .font(.subheadline)
                    .foregroundStyle(Color.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
