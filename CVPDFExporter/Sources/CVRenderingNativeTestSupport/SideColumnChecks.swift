#if canImport(WebKit) && canImport(PDFKit)   // Apple platforms only (R11)
import CVDocumentModel
import CVDesignCatalog
import CVRendering
import CVRenderingTestSupport
import CVRenderingPDFKitInspector
import CVBundledHeadings

/// The checks of a PDF in two columns that `NativeRendererChecks.sideColumns`, which moves the page breaks, does not make
/// (#469).
extension NativeRendererChecks {
    /// Under a header taller than the first page nothing stands beside, and the PDF holds every text on its pages.
    public func sideColumnUnderATallHeader() async throws {
        for words in [75, 200] {
            let title = Array(repeating: "manager of many warehouses", count: words).joined(separator: " ")
            let person = Person(name: "Alex Example", professionalTitle: title, email: "alex@example.org")
            let (document, layout) = try await printed(SideColumnDocument.document(of: person), css: "")
            let faults = GeometricCompleteness.violations(in: layout, minimumGlyphHeight: GeometricCompleteness.minimumGlyphHeight)
            guard document.columns == nil, faults.isEmpty else {
                throw NativeCheckFailure.sideColumnCase("a title of \(title.count) characters", faults: faults.map { "\($0)" })
            }
        }
    }

    /// The PDF of `document` in the plain design with the rules of `css`, which holds every text of it.
    private func printed(_ document: CVDocument, css: String,
                         head: EntryHead = .stacked) async throws -> (document: RenderedDocument, layout: PDFLayout) {
        let design = try SideColumnDocument.design(adding: css, head: head)
        let headings = try HeadingsCatalog(source: BundleHeadingTableSource()).headings(for: document.language)
        let rendered = DocumentHTMLBuilder().render(document, stylesheet: design.stylesheet, palette: design.manifest.defaultPalette.palette,
                                                    fonts: design.manifest.defaultFonts, headings: headings)
        let pdf = try await renderer.render(html: rendered.html, page: PageBreakDocument.page)
        guard !pdf.truncated, let layout = inspector.layout(of: pdf.data) else { throw NativeCheckFailure.unreadablePDF }
        try Self.complete(inspector.text(of: pdf.data) ?? "", rendered.textNodes)
        return (rendered, layout)
    }
}
#endif
