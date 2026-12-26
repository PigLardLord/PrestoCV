import PrestoCVPresentation
import SwiftUI

/// The import of a CV the person already has: they paste or type its text in the box and tap Import, paste or choose a
/// PDF, or scan the printed CV with the camera, and the shell opens the draft in the editor. A form at the readable
/// width under one large title: the box for the text, with Paste under it while the clipboard holds a text or a PDF,
/// then the row that chooses a PDF, on a device whose camera scans the row that opens the camera, and the row of
/// LinkedIn's data archive, which shows how to download it and then picks its ZIP, with the notes on the PDF and on
/// privacy under them. Import, in the bar, reads the text only, and waits for a text it
/// can read; the bar keeps it in reach with the keyboard up. The box keeps its height and a long CV scrolls inside it.
/// While the CV is read, a layer over the screen says so and offers Cancel; a problem shows in an alert, and the text
/// stays.
struct ImportView: View {
    @Bindable var importer: ImportViewModel
    @FocusState private var focused: Bool
    /// Whether the system's picker of files is open, for a PDF
    @State private var choosingPDF = false
    /// Whether the steps to download LinkedIn's archive show, before the picker of its ZIP
    @State private var showingLinkedInGuide = false
    /// Whether the clipboard holds a text or a PDF, which Paste would bring
    @State private var clipboardOffers = false

    var body: some View {
        Form {
            // The rows leave while a CV is read, under the layer that covers them: a form hosts each row apart, and a
            // row under the layer stayed in the accessibility tree whatever hid the form or the row
            if !reading {
                textSection
                pdfSection
            }
        }
        .formStyle(.grouped)
        .readableScrollContent()
        .overlay {
            if reading {
                ImportingOverlay(cancel: { importer.cancel() })
            }
        }
        .navigationTitle(Text("import.title"))
        .largeNavigationTitle()
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                importButton
            }
        }
        .clipboardOffersImport($clipboardOffers)
        .aboveTheKeyboard(shown: focused) { KeyboardDoneBar("import.done") { focused = false } }
        .textBoxRoom()
        .pdfFileImporter(isPresented: $choosingPDF, onPick: { importer.importFile(at: $0) },
                         onFailure: { importer.fileNotOpened() })
        .linkedInArchiveImport(showingGuide: $showingLinkedInGuide, onPick: { importer.importLinkedInArchive(at: $0) },
                               onFailure: { importer.fileNotOpened() })
        .documentCamera(isPresented: scanning, onSave: { importer.importScan($0) },
                        onFailure: { importer.scanFailed() })
        .modifier(ImportProblemAlert(problem: problem) {
            // Back to the text only for a text's or a PDF's problem: a keyboard could hide "Scan a CV"
            if importer.clearProblem() { focused = true }
        } contactSupport: {
            importer.contactSupport()
        })
        // From the model's state, never from the alert's closing: an alert cannot hand over to a sheet on every system
        .sheet(item: supportRequest) { request in
            ImportSupportSheet(request: request) { importer.supportDismissed() }
        }
    }

    /// The text of the CV, and Paste while the clipboard holds something to paste
    private var textSection: some View {
        Section {
            TextBox(
                "import.text.title", hint: "import.text.hint", placeholder: "import.text.placeholder",
                text: $importer.text, focus: $focused
            )
            .accessibilityIdentifier("import.text")
            if clipboardOffers {
                PasteImportButton { importer.paste($0, pdfs: $1) }
            }
        } header: {
            Text("import.text.title")
                .accessibilityIdentifier("import.text.title")
        }
    }

    /// The PDF and the scan, apart from the text: Import never reads them, so each row starts its import at once.
    private var pdfSection: some View {
        Section {
            ActionRow(
                inFormRow: "import.pdf.button", symbol: ImportWay.pdf.symbol, colour: ImportWay.pdf.tile
            ) {
                focused = false
                choosingPDF = true
            }
            .accessibilityHint(Text("import.pdf.button.hint"))
            .accessibilityIdentifier("import.pdf.button")
            if importer.canScan {
                ActionRow(
                    inFormRow: "import.scan.button", symbol: ImportWay.scan.symbol, colour: ImportWay.scan.tile
                ) {
                    focused = false
                    importer.scan()
                }
                .accessibilityHint(Text("import.scan.button.hint"))
                .accessibilityIdentifier("import.scan.button")
            }
            ActionRow(
                inFormRow: "import.linkedin.button", symbol: ImportWay.linkedInArchive.symbol,
                colour: ImportWay.linkedInArchive.tile
            ) {
                focused = false
                showingLinkedInGuide = true
            }
            .accessibilityHint(Text("import.linkedin.button.hint"))
            .accessibilityIdentifier("import.linkedin.button")
        } footer: {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                Text("import.pdf.footer")
                    .accessibilityIdentifier("import.pdf.footer")
                Text("import.privacy")
                    .accessibilityIdentifier("import.privacy")
            }
            .footerTextStyle()
        }
    }

    /// Import, the screen's main action, in the bar as the export sheet's Share is
    private var importButton: some View {
        Button {
            focused = false
            importer.importText()
        } label: {
            Text("import.button")
        }
        .prominentBarButton()
        .disabled(!importer.canImportText)
        .accessibilityHint(Text("import.button.hint"))
        .accessibilityIdentifier("import.button")
    }

    /// Whether a CV is being read, which the layer over the form says
    private var reading: Bool {
        importer.status == .importing
    }

    /// The camera is open while the screen says so; closing it, the person's cancel included, tells the screen
    private var scanning: Binding<Bool> {
        Binding(get: { importer.isScanning }, set: { open in if !open { importer.scanEnded() } })
    }

    /// The sheet shows while the model holds a request; closing it any way tells the model, which drops the CV
    private var supportRequest: Binding<ImportSupportViewModel?> {
        Binding(get: { importer.supportRequest }, set: { request in if request == nil { importer.supportDismissed() } })
    }

    private var problem: ImportProblem? {
        if case .failed(let problem) = importer.status { problem } else { nil }
    }
}
