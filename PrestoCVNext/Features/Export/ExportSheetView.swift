import PrestoCVPresentation
import SwiftUI

/// The export of the open CV (#699): the first page of its PDF as the person will send it, how many pages it has, its
/// look with the way to change it, the language of its headings with the way to change it, where the export stands, a
/// share that went through, and what the CV lacks; one large button at the bottom sends or saves the PDF. On a narrow
/// screen everything stands in one column under the page; on a wide one the page stands in a column of its own that does
/// not scroll, and the rest scrolls beside it. While a choice makes the PDF again, the page it replaces stays dimmed. A
/// tap on the page, or its corner button once it is laid out, shows the PDF on the whole screen; the button at the
/// bottom opens the system's share sheet with it, and a save that goes through plays the success haptic. See all opens
/// the page of all the designs in the sheet's own stack. It renders the sheet's model and forwards Close, the share, the
/// look and the language chosen, "Try again" and the taps; the export, the share, the designs and keeping the choices
/// in the CV are the model's (R5).
struct ExportSheetView: View {
    let sheet: ExportSheetViewModel
    /// Closes the sheet, which stops an export that runs.
    let close: () -> Void
    /// The export whose pages the preview has laid out, nil before the first; the preview opens each PDF a moment after
    /// it is given, and PDFKit draws the pages a moment after it lays them out (`PDFPages`).
    @State private var pagesLaidOut: ExportID?

    var body: some View {
        NavigationStack {
            layout
                .announce(sheet.statusToAnnounce) { $0.words }
                .announce(sheet.shareOutcome) { $0.words }
                .announce(sheet.shareFailure) { $0.words }
                .announce(sheet.remadeToAnnounce) { $0.words }
                .announce(sheet.waitToAnnounce) { $0.words }
                .announce(sheet.designsToAnnounce) { $0.words }
                .background(Color.groupedBackground)
                .safeAreaInset(edge: .bottom) {
                    shareButton
                }
                // Close is an X until a share of the PDF went through; then the person has what they came for, and it
                // is Done
                .sheetTitleBar(
                    Text("export.sheet.title"), button: sheet.closesAsDone ? .done : .closeMark,
                    words: sheet.closesAsDone ? "export.done" : "export.close", actionIdentifier: "export.close",
                    action: close
                )
                .navigationDestination(isPresented: allDesigns) {
                    AllDesignsView(sheet: sheet)
                }
        }
        // The designs that pass their check while the sheet is open join its look (#566); VoiceOver hears once that
        // designs joined, and once that the check ended
        .task { await sheet.watchDesigns() }
        .fullScreenPresentation(item: fullPDF) { full in
            FullPDFView(full: full, done: { sheet.closeFullPDF() })
        }
        .haptic(.success, trigger: sheet.savesWentThrough)
        .presentationSizing(.page)
    }

    /// One column under the page on a narrow screen (a compact width: an iPhone, an iPad in a narrow split); on a wide
    /// one the page and its count in a column that does not scroll, and the rest in a column that does. The width is
    /// read as the sheet is laid out, so its first frame already has the layout of its screen.
    private var layout: some View {
        NarrowScreenLayout { isNarrow in
            layout(isNarrow: isNarrow)
        }
    }

    @ViewBuilder
    private func layout(isNarrow: Bool) -> some View {
        if isNarrow {
            ScrollView {
                VStack(spacing: Spacing.medium) {
                    preview(.aboveTheRest)
                    PageCountLine(pages: sheet.document?.pages)
                    lines
                }
                .screenColumn(.content)
            }
            .scrollBounceBehavior(.basedOnSize)
        } else {
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: Spacing.medium) {
                    preview(.column)
                    PageCountLine(pages: sheet.document?.pages)
                }
                .screenColumn(.content)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                ScrollView {
                    VStack(spacing: Spacing.medium) {
                        lines
                    }
                    .screenColumn(.content)
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxWidth: .infinity)
            }
        }
    }

    /// What stands under the page, or beside it: the look, the headings, where the export stands and what the CV lacks.
    @ViewBuilder
    private var lines: some View {
        LookPicker(sheet: sheet)
        HeadingsLanguageLine(sheet: sheet)
        ExportStatusView(status: sheet.status) { sheet.retryDesigns() }
        ShareOutcomeLine(outcome: sheet.shareOutcome)
        ShareFailedLine(failure: sheet.shareFailure)
        MissingFieldsView(missing: sheet.missing)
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

    /// The page of all the designs; going back from it tells the model.
    private var allDesigns: Binding<Bool> {
        Binding(get: { sheet.showsAllDesigns }, set: { shown in if !shown { sheet.closeAllDesigns() } })
    }

    /// The PDF's first page, or an empty page while there is none. VoiceOver skips both: the page count and the status
    /// say what the person needs, and the PDF's text is the CV they wrote. The corner button is the way VoiceOver reaches
    /// the PDF on the whole screen, where its text is read; it shows once the pages it opens are laid out, so that it
    /// never says the page count of a PDF the preview does not show yet. A PDF that a running export replaces stays
    /// dimmed under a spinner, and neither opens nor has the corner button: it is not the PDF of the look on screen.
    @ViewBuilder
    private func preview(_ place: PagePreviewPlace) -> some View {
        if let document = sheet.preview.shownPDF, let id = sheet.preview.shownID {
            let pages = document.pages
            PagePreview(
                place, isReplaced: sheet.preview.isReplaced, showsOpen: pagesLaidOut == id,
                openWords: "export.preview.open \(pages)", actionIdentifier: "export.preview.open",
                open: { sheet.showFullPDF() }
            ) {
                PDFPages(pdf: document.pdf, id: id, isForTheEyeOnly: true, shown: { pagesLaidOut = $0 })
            }
        } else {
            PagePlaceholder(place)
        }
    }
}
