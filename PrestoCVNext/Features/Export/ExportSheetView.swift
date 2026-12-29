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
    /// Closes the sheet and opens the page of the phrases at the first that waits for a value (#720).
    let review: () -> Void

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
        .fullPDF(of: sheet)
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
                    ExportedPage(sheet: sheet, place: PagePreviewPlace.aboveTheRest, dimsReplaced: true)
                    PageCountLine(pages: sheet.document?.pages)
                    lines
                }
                .screenColumn(.content)
            }
            .scrollBounceBehavior(.basedOnSize)
        } else {
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: Spacing.medium) {
                    ExportedPage(sheet: sheet, place: PagePreviewPlace.column, dimsReplaced: true)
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

    /// What stands under the page, or beside it: the phrases that wait for a value, the look, the headings, where the
    /// export stands and what the CV lacks. The phrases are first, so that they are seen before the PDF is sent.
    @ViewBuilder
    private var lines: some View {
        ReadyLinesExportNotice(waiting: sheet.linesWaiting, review: review)
        ExportChoices(sheet: sheet)
        ExportLines(sheet: sheet, saysItRuns: true)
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

    /// The page of all the designs; going back from it tells the model.
    private var allDesigns: Binding<Bool> {
        Binding(get: { sheet.showsAllDesigns }, set: { shown in if !shown { sheet.closeAllDesigns() } })
    }
}
