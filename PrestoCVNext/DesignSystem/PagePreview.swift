import SwiftUI

/// The preview of a PDF (#699): its first page, small, in the shape of A4, as a page that lies on the screen. A tap on it
/// opens the whole PDF; the page itself takes no touch, so a drag on it moves the screen, never the PDF's pages. While a
/// change makes the PDF again, the page it replaces stays dimmed under a spinner, and it neither opens nor has its
/// corner button; the dim comes and goes with `Motion.quick`, at once when the person asked for less motion.
///
/// VoiceOver skips the page: the words around it say what the person needs. The corner button (`OverlayIconButton`) is
/// the way VoiceOver opens the PDF, where its text is read; it shows once the caller says the page is laid out, so that
/// it never names a PDF the page does not show yet. The caller gives the page, the words of the corner button and its
/// identifier.
struct PagePreview<Page: View>: View {
    private let isReplaced: Bool
    private let showsOpen: Bool
    private let openWords: LocalizedStringKey
    private let actionIdentifier: String
    private let open: () -> Void
    private let page: Page

    init(
        isReplaced: Bool, showsOpen: Bool, openWords: LocalizedStringKey, actionIdentifier: String,
        open: @escaping () -> Void, @ViewBuilder page: () -> Page
    ) {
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
            .containerRelativeFrame(.vertical) { height, _ in height * PreviewHeight.share }
    }
}
