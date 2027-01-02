#if canImport(WebKit) && canImport(PDFKit)   // Apple platforms only (R11)
import CoreGraphics
import Foundation
import PDFKit
import CVDocumentModel
import CVDesignCatalog
import CVRendering
import CVRenderingTestSupport

/// What a column of a side column's design shows of its text, by the ink on the page: the text of a PDF holds also what a
/// column cuts away (#469).
extension NativeRendererChecks {
    /// However a design pads, borders, spaces or widens the containers and the sections in them, and whether or not a
    /// section stands beside, each line is seen to its ends or the PDF is refused.
    public func sideColumnsShowTheirLines() async throws {
        var bare = SideColumnDocument.document
        bare.sections = bare.sections.filter { if case .experience = $0 { true } else if case .summary = $0 { true } else { false } }
        var faults: [String] = []
        for css in SideColumnDocument.stylesThatMoveTheEdges {
            // A letter stands up to 2.5 pt from the end of its line, and the space a design puts after it comes on top.
            let gap = css.contains("letter-spacing:3pt") ? 5.5 : 2.5
            for document in [SideColumnDocument.document, bare] {
                let rendered: RenderedDocument, layout: PDFLayout, pdf: Data
                do { (rendered, layout, pdf) = try await printedFile(document, css: css, head: .twoLines) }
                catch NativeCheckFailure.incomplete { continue }   // refused
                let refusals = ColumnCompleteness.violations(in: layout, of: rendered, page: PageBreakDocument.page).count
                    + GeometricCompleteness.violations(in: layout, minimumGlyphHeight: GeometricCompleteness.minimumGlyphHeight).count
                guard let page = PageInk(firstPageOf: pdf) else { throw NativeCheckFailure.unreadablePDF }
                let hidden = layout.lines.filter { $0.pageIndex == 0 && !page.showsEnds(of: $0.box, gap: gap) }
                if refusals == 0, let line = hidden.first {
                    faults.append("\(rendered.columns == nil ? "nothing beside" : "two columns"), \(hidden.count) lines, \(line): \(css)")
                }
            }
        }
        guard faults.isEmpty else { throw NativeCheckFailure.sideColumnCase("lines cut by their column", faults: faults) }
    }

    /// The letters of a column's first line may stand over a line this low: an accent is printed there as it is under a
    /// space, and a name that opens the page is not taken for a cut one.
    public func sideColumnsShowTheirFirstLine() async throws {
        let low = "font-size:48pt;line-height:1;text-transform:uppercase;font-weight:700;margin:0}"
        let css = ".cv-header{margin-bottom:40pt}.cv-name{" + low + ".cv-section-title{" + low
        let person = Person(name: "Élodie")
        let job = ExperienceItem(role: "Chef", company: "Atelier")
        let document = CVDocument(language: "fr", person: person, sections: [.experience([job])])
        var tops: [Double] = []
        for space in [0, 20] {
            let design = try SideColumnDocument.design(adding: css + ".cv-main{padding-top:\(space)pt}")
            let (rendered, layout, pdf) = try await printedFile(document, design: design, fonts: .avenir)
            let faults = ColumnCompleteness.violations(in: layout, of: rendered, page: PageBreakDocument.page)
            guard let title = layout.lines.first(where: { $0.text.uppercased().hasPrefix("EXP") }),
                  let top = PageInk(firstPageOf: pdf)?.top(of: title.box), faults.isEmpty else {
                throw NativeCheckFailure.sideColumnCase("a first line", faults: faults.map { "\($0)" } + layout.lines.map { "\($0)" })
            }
            tops.append(title.box.maxY - top)
        }
        guard abs(tops[0] - tops[1]) <= 1 else {
            throw NativeCheckFailure.sideColumnCase("a first line", faults: ["ink \(tops) pt under the top of its box"])
        }
    }
}

/// The ink on the first page of a PDF, drawn at twice its size.
struct PageInk {
    /// The darkest of a point is 0, white is 255. A border in the line colour of a palette is lighter than any text.
    static let any: UInt8 = 250, text: UInt8 = 160
    private static let scale = 2
    private let pixels: [UInt8], width = 595 * Self.scale, height = 842 * Self.scale

    init?(firstPageOf pdf: Data) {
        guard let page = PDFDocument(data: pdf)?.page(at: 0),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                      space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: CGFloat(Self.scale), y: CGFloat(Self.scale))
        page.draw(with: .mediaBox, to: context)
        guard let data = context.data else { return nil }
        pixels = Array(UnsafeRawBufferPointer(start: data, count: width * height))
    }

    /// How many pixels are darker than `shade` between the heights `y`, measured from the foot of the page.
    func marks(x: ClosedRange<Double>, y: ClosedRange<Double>, darkerThan shade: UInt8 = Self.any) -> Int {
        rows(y).reduce(0) { sum, row in sum + columns(x).filter { pixels[row * width + $0] < shade }.count }
    }

    /// Whether a line's first and last letters are drawn to its ends: text lies within `gap` points of each.
    func showsEnds(of box: PDFBox, gap: Double) -> Bool {
        let y = box.y...box.maxY
        return marks(x: box.x...min(box.x + gap, box.maxX), y: y, darkerThan: Self.text) > 0
            && marks(x: max(box.x, box.maxX - gap)...box.maxX, y: y, darkerThan: Self.text) > 0
    }

    /// The height of the highest text in `box`.
    func top(of box: PDFBox) -> Double? {
        rows(box.y...box.maxY).first { row in columns(box.x...box.maxX).contains { pixels[row * width + $0] < Self.text } }
            .map { Double(height - $0) / Double(Self.scale) }
    }

    /// The first row of the bitmap is the top of the page.
    private func rows(_ y: ClosedRange<Double>) -> Range<Int> {
        let fromFoot = pixels(of: y, limit: height)
        return (height - fromFoot.upperBound)..<(height - fromFoot.lowerBound)
    }

    private func columns(_ x: ClosedRange<Double>) -> Range<Int> { pixels(of: x, limit: width) }

    private func pixels(of range: ClosedRange<Double>, limit: Int) -> Range<Int> {
        func place(_ points: Double) -> Int { min(max(0, Int((points * Double(Self.scale)).rounded())), limit) }
        return place(range.lowerBound)..<place(range.upperBound)
    }
}
#endif
