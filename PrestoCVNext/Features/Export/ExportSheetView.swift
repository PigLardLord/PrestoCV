import PrestoCVPresentation
import SwiftUI

/// The export of the open CV (#699): the first page of its PDF as the person will send it, how many pages it has, its
/// look under it with the way to change it, the language of its headings with the way to change it, where the export
/// stands, a share that went through, and what the CV lacks; one large button at the bottom sends or saves the PDF.
/// While a choice makes the PDF again, the page it replaces stays dimmed. A tap on the page, or its corner button once it
/// is laid out, shows the PDF on the whole screen; the button at the bottom opens the system's share sheet with it. It
/// renders the sheet's model and forwards Close, the share, the look and the language chosen, "Try again" and the taps;
/// the export, the share, the designs and keeping the choices in the CV are the model's (R5).
struct ExportSheetView: View {
    let sheet: ExportSheetViewModel
    /// Closes the sheet, which stops an export that runs.
    let close: () -> Void
    /// The export whose pages the preview has laid out, nil before the first; the preview opens each PDF a moment after
    /// it is given, and PDFKit draws the pages a moment after it lays them out (`PDFPages`).
    @State private var pagesLaidOut: ExportID?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Spacing.medium) {
                    preview
                    PageCountLine(pages: sheet.document?.pages)
                    LookPicker(sheet: sheet)
                    HeadingsLanguageLine(sheet: sheet)
                    ExportStatusView(status: sheet.status) { sheet.retryDesigns() }
                    ShareOutcomeLine(outcome: sheet.shareOutcome)
                    ShareFailedLine(failure: sheet.shareFailure)
                    MissingFieldsView(missing: sheet.missing)
                }
                .screenColumn(.content)
                .announce(sheet.statusToAnnounce) { $0.words }
                .announce(sheet.shareOutcome) { $0.words }
                .announce(sheet.shareFailure) { $0.words }
                .announce(sheet.remadeToAnnounce) { $0.words }
                .announce(sheet.waitToAnnounce) { $0.words }
                .announce(sheet.designsToAnnounce) { $0.words }
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Color.groupedBackground)
            .safeAreaInset(edge: .bottom) {
                shareButton
            }
            .navigationTitle("export.sheet.title")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    closeButton
                }
            }
        }
        // The designs that pass their check while the sheet is open join its look (#566); VoiceOver hears once that
        // designs joined, and once that the check ended
        .task { await sheet.watchDesigns() }
        .fullScreenPresentation(item: fullPDF) { full in
            FullPDFView(full: full, done: { sheet.closeFullPDF() })
        }
        .presentationSizing(.page)
    }

    /// Close, which reads Done once a share of the PDF went through: the person has what they came for.
    private var closeButton: some View {
        Button(action: close) {
            if sheet.closesAsDone {
                Label("export.done", symbol: .confirm)
            } else {
                Label("export.close", symbol: .close)
            }
        }
        .accessibilityIdentifier("export.close")
    }

    /// The button at the bottom opens the system's share sheet with the PDF, to send or save it. It waits for the PDF,
    /// and says so while the export runs; without a PDF, it points to the lines under the page, which say why. It stays
    /// under the scroll, so the last lines scroll above it.
    private var shareButton: some View {
        BottomButton("export.share", symbol: .share) {
            sheet.share()
        }
        .disabled(sheet.shareAvailability != .ready)
        .accessibilityValue(shareValue)
        .accessibilityIdentifier("export.share")
        .sharePresentation(sheet.openShare)
    }

    /// What VoiceOver reads after Share's name: that the export runs, or that there is no PDF and why is said below.
    private var shareValue: Text {
        switch sheet.shareAvailability {
        case .preparing: Text("export.loading")
        case .unavailable: Text("export.share.unavailable")
        case .ready: Text(verbatim: "")
        }
    }

    /// The PDF on the whole screen; a swipe that closes it tells the model.
    private var fullPDF: Binding<FullPDF?> {
        Binding(get: { sheet.fullPDF }, set: { full in if full == nil { sheet.closeFullPDF() } })
    }

    /// The PDF's first page, or an empty page while there is none. VoiceOver skips both: the page count and the status
    /// say what the person needs, and the PDF's text is the CV they wrote. The corner button is the way VoiceOver reaches
    /// the PDF on the whole screen, where its text is read; it shows once the pages it opens are laid out, so that it
    /// never says the page count of a PDF the preview does not show yet. A PDF that a running export replaces stays
    /// dimmed under a spinner, and neither opens nor has the corner button: it is not the PDF of the look on screen.
    @ViewBuilder
    private var preview: some View {
        if let document = sheet.preview.shownPDF, let id = sheet.preview.shownID {
            let pages = document.pages
            PagePreview(
                isReplaced: sheet.preview.isReplaced, showsOpen: pagesLaidOut == id,
                openWords: "export.preview.open \(pages)", actionIdentifier: "export.preview.open",
                open: { sheet.showFullPDF() }
            ) {
                PDFPages(pdf: document.pdf, id: id, isForTheEyeOnly: true, shown: { pagesLaidOut = $0 })
            }
        } else {
            RoundedRectangle(cornerRadius: CornerRadius.page)
                .fill(.background.secondary)
                .overlay {
                    Glyph(.preview, size: .state)
                        .foregroundStyle(.tertiary)
                }
                .aspectRatio(PageShape.a4, contentMode: .fit)
                .containerRelativeFrame(.vertical) { height, _ in height * PreviewHeight.share }
                .accessibilityHidden(true)
        }
    }
}
