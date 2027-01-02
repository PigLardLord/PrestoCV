import Foundation
import CVDocumentModel
import CVDesignCatalog

/// Implements the catalog's `DesignRenderingGate`: renders a fixture document that exercises every
/// section with the candidate design, and requires the complete text in the PDF, inside its pages and at a readable
/// size (`GeometricCompleteness`). A truncated fixture fails.
///
/// A user can choose any font scheme for a design, and fonts change pagination, so the fixture is rendered under every
/// one: the design's default first, then the others, and the first render that fails rejects the design. The palette is
/// the design's own default; palettes change colours only, so one is enough.
public struct FixtureRenderingGate: DesignRenderingGate {
    /// `outsidePage` and `glyphTooSmall` name the text of the lines at fault, in page order; a line whose glyph height
    /// the inspector cannot read counts as too small.
    public enum Rejection: Error, Equatable { case truncated, missing([String]), unreadablePDF, outsidePage([String]), glyphTooSmall([String]),
                                                 columns([ColumnViolation]) }
    let renderer: any PDFRendering, inspector: any PDFLayoutInspecting, fixture: CVDocument, headings: Headings

    public init(renderer: any PDFRendering, inspector: any PDFLayoutInspecting, fixture: CVDocument, headings: Headings) {
        self.renderer = renderer; self.inspector = inspector; self.fixture = fixture; self.headings = headings
    }

    public func verify(_ design: ValidatedDesign) async throws {
        let palette = design.manifest.defaultPalette.palette
        let defaultFonts = design.manifest.defaultFonts
        for fonts in [defaultFonts] + FontScheme.allCases.filter({ $0 != defaultFonts }) {
            let doc = DocumentHTMLBuilder().render(fixture, stylesheet: design.stylesheet, palette: palette, fonts: fonts, headings: headings)
            let pdf = try await renderer.render(html: doc.html, page: .a4)
            guard !pdf.truncated else { throw Rejection.truncated }
            guard let text = inspector.text(of: pdf.data), let layout = inspector.layout(of: pdf.data) else { throw Rejection.unreadablePDF }
            let missing = DocumentCompleteness.missing(in: text, expected: doc.textNodes)
            try Task.checkCancellation()   // a cancelled check names a text, and rejects no design
            guard missing.isEmpty else { throw Rejection.missing(missing) }
            try Self.check(GeometricCompleteness.violations(in: layout, minimumGlyphHeight: GeometricCompleteness.minimumGlyphHeight))
            let columns = ColumnCompleteness.violations(in: layout, of: doc, page: .a4)
            try Task.checkCancellation()   // nor does a cancelled check of the columns
            guard columns.isEmpty else { throw Rejection.columns(columns) }
        }
    }

    /// Text outside a page is rejected before text that is too small: it cannot be read at any size.
    static func check(_ violations: [GeometryViolation]) throws {
        var outside: [String] = [], tooSmall: [String] = []
        for violation in violations {
            switch violation {
            case .noPage, .noText: throw Rejection.unreadablePDF
            case .outsidePage(_, let text): outside.append(text)
            case .unknownGlyphHeight(_, let text), .glyphTooSmall(_, let text): tooSmall.append(text)
            }
        }
        guard outside.isEmpty else { throw Rejection.outsidePage(outside) }
        guard tooSmall.isEmpty else { throw Rejection.glyphTooSmall(tooSmall) }
    }
}
