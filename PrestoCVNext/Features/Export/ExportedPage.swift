import PrestoCVPresentation
import SwiftUI

/// The PDF's first page, or an empty page while there is none, in the export sheet and beside the editor (#699, #703).
/// VoiceOver skips both: the page count and the status say what the person needs, and the PDF's text is the CV they
/// wrote. The corner button is the way VoiceOver reaches the PDF on the whole screen, where its text is read; it shows
/// once the pages it opens are laid out, so that it never says the page count of a PDF the preview does not show yet. A
/// PDF that a running export replaces neither opens nor has the corner button: it is not the PDF of what is on screen.
struct ExportedPage: View {
    let sheet: ExportSheetViewModel
    let place: PagePreviewPlace
    /// Whether the page a running export replaces dims under a spinner. Beside the editor it does not: it would dim at
    /// each pause of the typing.
    let dimsReplaced: Bool
    /// The export whose pages the preview has laid out, nil before the first; the preview opens each PDF a moment after
    /// it is given, and PDFKit draws the pages a moment after it lays them out (`PDFPages`).
    @State private var pagesLaidOut: ExportID?

    var body: some View {
        if let document = sheet.preview.shownPDF, let id = sheet.preview.shownID {
            let pages = document.pages
            PagePreview(
                place, isReplaced: dimsReplaced && sheet.preview.isReplaced,
                showsOpen: pagesLaidOut == id && !sheet.preview.isReplaced,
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

/// The look of the PDF and the language of its headings, under the page or beside it.
struct ExportChoices: View {
    let sheet: ExportSheetViewModel

    var body: some View {
        LookPicker(sheet: sheet)
        HeadingsLanguageLine(sheet: sheet)
    }
}

/// What the export says, under the page or beside it: where it stands, how a share ended and what the CV lacks.
struct ExportLines: View {
    let sheet: ExportSheetViewModel
    /// Whether the lines say that an export runs. Beside the editor they do not: one runs at each pause of the typing.
    let saysItRuns: Bool

    var body: some View {
        if saysItRuns || sheet.status != .exporting {
            ExportStatusView(status: sheet.status) { sheet.retryDesigns() }
        }
        ShareOutcomeLine(outcome: sheet.shareOutcome)
        ShareFailedLine(failure: sheet.shareFailure)
        MissingFieldsView(missing: sheet.missing)
    }
}

extension View {
    /// The PDF of `sheet` on the whole screen while the model shows it; a swipe that closes it tells the model.
    func fullPDF(of sheet: ExportSheetViewModel) -> some View {
        let full = Binding(get: { sheet.fullPDF }, set: { full in if full == nil { sheet.closeFullPDF() } })
        return fullScreenPresentation(item: full) { full in
            FullPDFView(full: full, done: { sheet.closeFullPDF() })
        }
    }
}
