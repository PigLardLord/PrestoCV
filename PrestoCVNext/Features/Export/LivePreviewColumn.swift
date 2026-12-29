import PrestoCVPresentation
import SwiftUI

/// The CV's page beside its form on an iPad held sideways (#703): the first page of the PDF as it would be sent, how
/// many pages it has, and under it the look and the language of the headings, as in the export sheet. It follows what
/// the person types a short pause after they stop; the page on screen stays, undimmed, until the new one is made. See
/// all opens the page of all the designs in a sheet. Export, in the editor's bar, opens the system's share sheet with
/// the PDF. VoiceOver skips the page. The PDF, its timing and the look are the model's (R5).
struct LivePreviewColumn: View {
    let preview: LivePreviewViewModel
    let editor: EditorViewModel
    /// How many phrases wait for a value of the person's, so that the PDF does not hold them (#720).
    let linesWaiting: Int
    /// Opens the page of the phrases at the first that waits.
    let review: () -> Void

    var body: some View {
        let sheet = preview.sheet
        VStack(spacing: Spacing.medium) {
            ExportedPage(sheet: sheet, place: PagePreviewPlace.column, dimsReplaced: false)
            PageCountLine(pages: sheet.preview.shownPDF?.pages)
            // Right under the page, not after the look: a tap on Export that sends nothing is answered in view,
            // and what the PDF will not hold is seen before it is sent
            ExportLines(sheet: sheet, saysItRuns: false)
            ReadyLinesExportNotice(waiting: linesWaiting, review: review)
            ExportChoices(sheet: sheet)
        }
        .onChange(of: editor.content) { preview.contentChanged() }
        .task { await sheet.watchDesigns() }
        // A problem is told once, not at each pause of the typing, and so is a tap on Export that sends nothing
        .announce(sheet.standingProblem) { $0.words }
        .announce(preview.unsent) { _ in "export.share.unavailable" }
        .announce(sheet.shareOutcome) { $0.words }
        .announce(sheet.shareFailure) { $0.words }
        .announce(sheet.remadeToAnnounce) { $0.words }
        .announce(sheet.designsToAnnounce) { $0.words }
        .haptic(.success, trigger: sheet.savesWentThrough)
    }
}

/// Puts the column beside the list and the open CV on an iPad; an iPhone never has the room, and its screen stays as it
/// is. It goes around the split view, never around the stack of the form: there the system takes the column for a part
/// of the form, and a page opened over the form took it away.
struct LivePreviewBesideTheForm: ViewModifier {
    let shell: ShellNavigationModel

    func body(content: Content) -> some View {
        if ListDevice.current == .pad {
            content
                .inspectorPanel(
                    isShown: shell.showsPreview, roomChanged: { shell.previewRoomChanged(to: $0) }
                ) {
                    if let preview = shell.preview, let editor = shell.editor {
                        LivePreviewColumn(
                            preview: preview, editor: editor, linesWaiting: shell.readyLines?.count.waiting ?? 0,
                            review: { shell.reviewReadyLines() }
                        )
                            .id(ObjectIdentifier(preview))
                    }
                }
                .modifier(LivePreviewSheets(sheet: shell.preview?.sheet))
        } else {
            content
        }
    }
}

/// What the column opens over the screen: the PDF on the whole screen and the page of all the designs. They stand on
/// the screen, not on the lines of the column, which the column makes as it scrolls. The share hangs from Export, in
/// the editor's bar (`EditorView.share`).
private struct LivePreviewSheets: ViewModifier {
    let sheet: ExportSheetViewModel?

    func body(content: Content) -> some View {
        content
            .modifier(FullPDFOfPreview(sheet: sheet))
            .sheet(isPresented: allDesigns) {
                if let sheet {
                    NavigationStack {
                        AllDesignsView(sheet: sheet)
                            .sheetTitleBar(
                                Text("look.all.title"), button: .done, words: "export.done",
                                actionIdentifier: "look.all.done", action: { sheet.closeAllDesigns() }
                            )
                    }
                }
            }
    }

    private var allDesigns: Binding<Bool> {
        Binding(get: { sheet?.showsAllDesigns == true }, set: { shown in if !shown { sheet?.closeAllDesigns() } })
    }
}

private struct FullPDFOfPreview: ViewModifier {
    let sheet: ExportSheetViewModel?

    func body(content: Content) -> some View {
        content.background {
            if let sheet {
                Spacer().fullPDF(of: sheet)
            }
        }
    }
}
