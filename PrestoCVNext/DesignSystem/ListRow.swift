import SwiftUI

/// A row of a list whose selection takes the tap: a title over a line of detail, then a note in small print and the
/// line of a status, each when the caller gives one. The row takes the width it is given with its texts at the leading
/// edge, it is at least as tall as a tap target, and VoiceOver reads it as one element, the title first. The caller
/// gives the words; the actions, the menu, the swipes and the accessibility identifier stay with the caller.
///
/// The title and the detail are the person's own text, so they are shown as written; a detail that is empty takes no
/// line. The note is a string resource, which a `Text` looks up in the language the screen shows, the language the
/// screen formats its own words in (`ListRowTests`). The lines under the title are in the hierarchical grey
/// (`.secondary`), as the CV list drew them before this row existed (#694).
///
/// Its form with a leading piece shows a piece in front of the texts, a case of `ListRowLeading`: a small page of a CV
/// beside the texts; a large page above them, centred, as the page of the one CV; the tile of a symbol beside the
/// texts. At the accessibility text sizes every piece stands above the texts, so that the words take the whole width.
/// VoiceOver skips the piece.
struct ListRow: View {
    private let title: String
    private let detail: String
    private let note: LocalizedStringResource?
    private let status: StatusLine?
    private let leading: ListRowLeading?
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.isOnSelectionWash) private var isOnSelectionWash

    init(_ title: String, detail: String, note: LocalizedStringResource?, status: StatusLine?) {
        self.title = title
        self.detail = detail
        self.note = note
        self.status = status
        leading = nil
    }

    init(_ title: String, detail: String, note: LocalizedStringResource?, status: StatusLine?, leading: ListRowLeading) {
        self.title = title
        self.detail = detail
        self.note = note
        self.status = status
        self.leading = leading
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, minHeight: TapTarget.minimumHeight, alignment: .leading)
            .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var content: some View {
        switch leading {
        case nil:
            texts(alignment: .leading)
        case .page(let look, let size) where size == .large:
            VStack(spacing: Spacing.medium) {
                CVPageThumbnail(look, size: size)
                texts(alignment: .center)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        case .page(let look, let size) where textSize.isAccessibilitySize:
            VStack(alignment: .leading, spacing: Spacing.small) {
                CVPageThumbnail(look, size: size)
                texts(alignment: .leading)
            }
        case .page(let look, let size):
            HStack(spacing: Spacing.medium) {
                CVPageThumbnail(look, size: size)
                texts(alignment: .leading)
            }
        case .tile(let symbol, let colour) where textSize.isAccessibilitySize:
            VStack(alignment: .leading, spacing: Spacing.small) {
                SymbolTile(symbol, colour: colour, size: .row)
                texts(alignment: .leading)
            }
        case .tile(let symbol, let colour):
            HStack(spacing: Spacing.medium) {
                SymbolTile(symbol, colour: colour, size: .row)
                texts(alignment: .leading)
            }
        }
    }

    private func texts(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment) {
            Text(verbatim: title)
                .font(.bodyText)
                // The system tints the title of the selected row that holds the focus of a keyboard
                .foregroundStyle(isOnSelectionWash ? AnyShapeStyle(Color.primary) : AnyShapeStyle(.primary))
            if !detail.isEmpty {
                Text(verbatim: detail)
                    .font(.detail)
                    .foregroundStyle(isOnSelectionWash ? AnyShapeStyle(Color.primary) : AnyShapeStyle(.secondary))
            }
            if let note {
                Text(note)
                    .font(.note)
                    .foregroundStyle(isOnSelectionWash ? AnyShapeStyle(Color.primary) : AnyShapeStyle(.secondary))
            }
            if let status {
                status
            }
        }
    }
}

/// The piece in front of the texts of a `ListRow`. A case lands with its first user.
enum ListRowLeading: Equatable {
    /// The page of a CV, drawn at the size the row shows it; the look is nil until it is known
    case page(PageLook?, PageThumbnailSize)
    /// The symbol of what the row stands for, on a tile of a colour that tells the rows of a list apart, as the
    /// tiles of the system's Settings do (#702: a notice among the licences, a run of the diagnostics)
    case tile(Symbol, TileColour)
}
