import SwiftUI

/// Where the preview of a PDF stands, which sets how large its page is.
enum PagePreviewPlace {
    /// Above what goes with it, in the one column of a narrow screen: a small page, a quarter of the height
    case aboveTheRest
    /// In a column of its own beside the rest, on a wide screen: the page as large as the column lets it be
    case column
}

/// The preview of a PDF (#699): its first page, small, in the shape of A4, as a page that lies on the screen. A tap on it
/// opens the whole PDF; the page itself takes no touch, so a drag on it moves the screen, never the PDF's pages. While a
/// change makes the PDF again, the page it replaces stays dimmed under a spinner, and it neither opens nor has its
/// corner button; the dim comes and goes with `Motion.quick`, at once when the person asked for less motion.
///
/// VoiceOver skips the page: the words around it say what the person needs. The corner button (`OverlayIconButton`) is
/// the way VoiceOver opens the PDF, where its text is read; it shows once the caller says the page is laid out, so that
/// it never names a PDF the page does not show yet. The caller gives where the preview stands, the page, the words of
/// the corner button and its identifier.
struct PagePreview<Page: View>: View {
    private let place: PagePreviewPlace
    private let isReplaced: Bool
    private let showsOpen: Bool
    private let openWords: LocalizedStringKey
    private let actionIdentifier: String
    private let open: () -> Void
    private let page: Page

    init(
        _ place: PagePreviewPlace, isReplaced: Bool, showsOpen: Bool, openWords: LocalizedStringKey,
        actionIdentifier: String, open: @escaping () -> Void, @ViewBuilder page: () -> Page
    ) {
        self.place = place
        self.isReplaced = isReplaced
        self.showsOpen = showsOpen
        self.openWords = openWords
        self.actionIdentifier = actionIdentifier
        self.open = open
        self.page = page()
    }

    var body: some View {
        page
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .aspectRatio(PageShape.a4, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: CornerRadius.page))
            .opacity(isReplaced ? Opacity.replaced : 1)
            .overlay {
                if isReplaced {
                    ProgressView()
                        .accessibilityHidden(true)
                }
            }
            .pageShadow()
            .contentShape(Rectangle())
            .onTapGesture {
                if !isReplaced { open() }
            }
            .overlay(alignment: .bottomTrailing) {
                if !isReplaced, showsOpen {
                    OverlayIconButton(.expand, label: openWords, action: open)
                        .accessibilityIdentifier(actionIdentifier)
                        .padding(Spacing.small)
                }
            }
            .motion(.quick, value: isReplaced)
            .modifier(PreviewSize(place: place))
    }
}

/// The page that stands in the place of the preview while there is no PDF: an empty page with the symbol of a preview
/// on it, at the size of the preview. VoiceOver skips it: the lines under it say where the export stands.
struct PagePlaceholder: View {
    private let place: PagePreviewPlace

    init(_ place: PagePreviewPlace) {
        self.place = place
    }

    var body: some View {
        RoundedRectangle(cornerRadius: CornerRadius.page)
            .fill(.background.secondary)
            .overlay {
                Glyph(.preview, size: .state)
                    .foregroundStyle(.tertiary)
            }
            .aspectRatio(PageShape.a4, contentMode: .fit)
            .modifier(PreviewSize(place: place))
            .accessibilityHidden(true)
    }
}

/// The size of the page of a preview: a share of the screen's height above the rest, else the room of its column.
private struct PreviewSize: ViewModifier {
    let place: PagePreviewPlace

    func body(content: Content) -> some View {
        switch place {
        case .aboveTheRest:
            content
                .containerRelativeFrame(.vertical) { height, _ in height * PreviewHeight.share }
        case .column:
            content
        }
    }
}
