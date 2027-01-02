#if canImport(WebKit) && canImport(PDFKit)   // Apple platforms only (R11)
import CoreGraphics
import Foundation
import PDFKit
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

    /// Contacts that wrap beside others, in the forms a design may give the header, each stand whole in the header.
    public func sideColumnHeaderForms() async throws {
        let columns = ".cv-header{display:grid;column-gap:12pt;grid-template-columns:"
        let forms = [
            ".cv-header{display:flex;column-gap:12pt}",
            ".cv-header{display:flex;flex-wrap:wrap;column-gap:12pt}.cv-name,.cv-title{width:100%}.cv-contact,.cv-phone,.cv-location,.cv-website{width:120pt}",
            columns + "1fr 1fr 1fr;align-items:center}",
            columns + "1fr 1fr 1fr 1fr}",
        ]
        let person = Person(name: "Alex Example", professionalTitle: "Warehouse manager",
                            email: "maximiliana-konstantina.example-family@warehouse-example.org", phone: "+49 30 0000000",
                            location: "Frankfurt an der Oder, near the old harbour and the station",
                            website: "https://portfolio.example.org/maximiliana/konstantina/work")
        for css in forms {
            let (document, layout) = try await printed(SideColumnDocument.document(of: person), css: css)
            let faults = ColumnCompleteness.violations(in: layout, of: document, page: PageBreakDocument.page)
            guard document.columns != nil, faults.isEmpty else { throw NativeCheckFailure.sideColumnCase(css, faults: faults.map { "\($0)" }) }
        }
    }

    /// A design that names every other form of markup too, with the contacts beside the name (#1052), and a CV whose side column
    /// has signs the system draws as pictures: every part is whole and in order, in every font scheme and whether the name
    /// and the contacts take one line each or wrap.
    public func sideColumnWithEveryOtherForm() async throws {
        let design = try SideColumnDocument.designInEveryOtherForm()
        let short = Person(name: "Alex Example", professionalTitle: "Warehouse manager", email: "warehouse@example.org",
                           phone: "+49 30 0000000", location: "Berlin", website: "https://example.org")
        let long = Person(name: "Maximiliana Konstantina Example-Family", professionalTitle: "Manager of warehouses and of their night work",
                          email: "maximiliana-konstantina.example-family@warehouse-example.org", phone: "+49 30 0000000",
                          location: "Frankfurt an der Oder, near the old harbour and the station",
                          website: "https://portfolio.example.org/maximiliana/konstantina/work")
        var faults: [String] = []
        for person in [short, long] {
            for fonts in FontScheme.allCases {
                let (document, layout, _) = try await printedFile(SideColumnDocument.documentWithSigns(of: person), design: design, fonts: fonts)
                guard let columns = document.columns, columns.side.contains("🎯") else {
                    throw NativeCheckFailure.sideColumnCase("\(person.name), \(fonts)", faults: ["the signs are not in a side column"])
                }
                let found = ColumnCompleteness.violations(in: layout, of: document, page: PageBreakDocument.page).map { "\($0)" }
                    + GeometricCompleteness.violations(in: layout, minimumGlyphHeight: GeometricCompleteness.minimumGlyphHeight).map { "\($0)" }
                faults += found.map { "\(person.name), \(fonts): \($0)" }
            }
        }
        guard faults.isEmpty else { throw NativeCheckFailure.sideColumnCase("every other form", faults: faults) }
    }

    /// A box wider than its column paints nothing over the other one, on either side, and a text in it that the column cuts
    /// is reported.
    public func sideColumnsKeepTheirPaint() async throws {
        let box = "border:4pt solid var(--color-primary);background-color:var(--color-background)}"
        // The strips hold no text: the padding of the column that a box from the other one would cross.
        let cases = [
            (css: ".cv-skill{width:400pt;" + box, strip: 198.0...214.0),
            (css: ".cv-entry-title-line{display:grid;grid-template-columns:400pt;column-gap:3pt;justify-content:end;text-align:right}.cv-entry-title{" + box,
             strip: 184.0...195.0),
        ]
        for (css, strip) in cases {
            let (document, layout, pdf) = try await printedFile(SideColumnDocument.document, css: css, head: .twoLines)
            let faults = ColumnCompleteness.violations(in: layout, of: document, page: PageBreakDocument.page).map { "\($0)" }
            guard let title = document.columns?.side.first, let top = layout.lines.first(where: { $0.pageIndex == 0 && $0.text == title })?.box.maxY,
                  let marks = Self.marks(in: strip, below: top, on: pdf) else { throw NativeCheckFailure.unreadablePDF }
            guard faults.isEmpty, marks == 0 else {
                throw NativeCheckFailure.sideColumnCase(css, faults: faults + ["\(marks) marks between the columns"])
            }
        }
        // Nothing stands beside the long text: over the main column's lines it would be read in the middle of them, and the
        // text of the whole PDF would already be refused.
        let long = CVDocument(language: "en", person: SideColumnDocument.document.person, sections: [
            .summary("Text"), .skills((1...8).map { SkillItem(name: "Skill number \($0)") }),
            .interests(["Long walks by the sea in winter with friends from four countries"]),
        ])
        let css = ".cv-interest{display:block;width:400pt}"
        let (document, layout) = try await printed(long, css: css)
        let faults = ColumnCompleteness.violations(in: layout, of: document, page: PageBreakDocument.page)
        guard faults.contains(where: { if case .pastColumn = $0 { true } else { false } }) else {
            throw NativeCheckFailure.sideColumnCase(css, faults: faults.map { "\($0)" })
        }
    }

    /// How many points of the first page of `pdf` are not white in `strip` under `top`, or nil when it cannot be drawn.
    private static func marks(in strip: ClosedRange<Double>, below top: Double, on pdf: Data) -> Int? {
        let width = 595, height = 842
        guard let page = PDFDocument(data: pdf)?.page(at: 0),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        page.draw(with: .mediaBox, to: context)
        guard let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        // The first row of the bitmap is the top of the page.
        return (height - Int(top)..<height).reduce(0) { sum, row in
            sum + (Int(strip.lowerBound)..<Int(strip.upperBound)).filter { pixels[row * width + $0] < 250 }.count
        }
    }

    /// The PDF of `document` in the plain design with the rules of `css`, which holds every text of it.
    private func printed(_ document: CVDocument, css: String,
                         head: EntryHead = .stacked) async throws -> (document: RenderedDocument, layout: PDFLayout) {
        let (document, layout, _) = try await printedFile(document, css: css, head: head)
        return (document, layout)
    }

    /// The same, with the file.
    private func printedFile(_ document: CVDocument, css: String,
                             head: EntryHead) async throws -> (document: RenderedDocument, layout: PDFLayout, pdf: Data) {
        let design = try SideColumnDocument.design(adding: css, head: head)
        return try await printedFile(document, design: design, fonts: design.manifest.defaultFonts)
    }

    private func printedFile(_ document: CVDocument, design: ValidatedDesign,
                             fonts: FontScheme) async throws -> (document: RenderedDocument, layout: PDFLayout, pdf: Data) {
        let headings = try HeadingsCatalog(source: BundleHeadingTableSource()).headings(for: document.language)
        let rendered = DocumentHTMLBuilder().render(document, stylesheet: design.stylesheet, palette: design.manifest.defaultPalette.palette,
                                                    fonts: fonts, headings: headings)
        let pdf = try await renderer.render(html: rendered.html, page: PageBreakDocument.page)
        guard !pdf.truncated, let layout = inspector.layout(of: pdf.data) else { throw NativeCheckFailure.unreadablePDF }
        try Self.complete(inspector.text(of: pdf.data) ?? "", rendered.textNodes)
        return (rendered, layout, pdf.data)
    }
}
#endif
