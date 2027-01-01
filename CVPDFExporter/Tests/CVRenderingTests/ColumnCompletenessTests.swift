import Testing
@testable import CVRendering

@Suite("#469 · what a PDF in two columns can get wrong")
struct ColumnCompletenessTests {
    private static let page = PDFBox(x: 0, y: 0, width: 595, height: 842)
    private let document = RenderedDocument(
        html: "", textNodes: [],
        columns: .init(side: ["ada@example.com", "Skills", "Swift", "Git", "Safety course for night work", "2008"],
                       main: ["Ada Example", "Experience", "Engineer", "03/2019 – Present", "Writes compilers"])
    )

    private func line(_ text: String, _ x: Double, _ y: Double, page: Int = 0, width: Double = 90, height: Double = 12) -> PDFTextLine {
        PDFTextLine(pageIndex: page, text: text, box: PDFBox(x: x, y: y, width: width, height: height), glyphHeight: 10)
    }

    /// The two columns side by side, the main one going on to page 2.
    private var good: [PDFTextLine] {
        [line("ADA@EXAMPLE.COM", 24, 780), line("Skills", 24, 760), line("Swift Git", 24, 745), line("Safety course", 24, 730),
         line("for night work", 24, 716), line("2008", 24, 702), line("Ada Example", 220, 780, height: 20), line("Experience", 220, 50),
         line("Engineer", 220, 780, page: 1), line("03/2019 – Present", 480, 780.5, page: 1, height: 10.5), line("Writes compilers", 220, 765, page: 1)]
    }

    private func violations(_ lines: [PDFTextLine], of document: RenderedDocument? = nil) -> [ColumnViolation] {
        ColumnCompleteness.violations(in: PDFLayout(pages: [Self.page, Self.page], lines: lines), of: document ?? self.document, page: .a4)
    }

    private func changed(_ text: String, to new: PDFTextLine...) -> [PDFTextLine] { good.flatMap { $0.text == text ? new : [$0] } }

    @Test("a whole PDF passes, in whatever order its lines are read")
    func whole() {
        #expect(violations(good) == [])
        #expect(violations(good.reversed()) == [])
    }

    @Test("a name that wraps beside its dates is in its place")
    func wrappedName() {
        let document = RenderedDocument(html: "", textNodes: [], columns: .init(side: ["Git"], main: ["Chief Engineer", "2008", "Text"]))
        let lines = [line("Git", 24, 700), line("Chief", 220, 700), line("2008", 480, 700.5, height: 10), line("Engineer", 220, 686), line("Text", 220, 672)]
        #expect(violations(lines, of: document) == [])
    }

    @Test("a line that reaches into a margin is cut, at the foot and at the top; one wholly in a margin is a copy nobody sees")
    func cut() {
        #expect(violations(changed("Experience", to: line("Experience", 220, 30))) == [.cut(page: 0, text: "Experience")])
        #expect(violations(changed("Engineer", to: line("Engineer", 220, 798, page: 1))) == [.cut(page: 1, text: "Engineer")])
        #expect(violations(good + [line("Engineer", 220, 20), line("Experience", 220, 815, page: 1)]) == [])
    }

    @Test("two lines one over the other are reported, in one column or across both")
    func overlap() {
        #expect(violations(changed("Skills", to: line("Skills", 24, 748))) == [.overlap(page: 0, text: "Skills", other: "Swift Git")])
        #expect(violations(changed("ADA@EXAMPLE.COM", to: line("ADA@EXAMPLE.COM", 24, 780, width: 210)))
            == [.overlap(page: 0, text: "ADA@EXAMPLE.COM", other: "Ada Example")])
        #expect(violations(changed("Skills", to: line("Skills", 24, 752))) == [])          // close lines share a little
    }

    @Test("a text lost, in the other column or out of the document's order is reported")
    func misplaced() {
        #expect(violations(changed("Writes compilers")) == [.misplaced(["Writes compilers"])])
        #expect(violations(changed("2008", to: line("2008", 220, 702))) == [.misplaced(["2008"])])
        #expect(violations(changed("ADA@EXAMPLE.COM", to: line("ADA@EXAMPLE.COM", 24, 600)))
            == [.misplaced(["Skills", "Swift", "Git", "Safety course for night work", "2008"])])
        #expect(violations(changed("Engineer", to: line("Engineer", 220, 600, page: 1))) == [.misplaced(["03/2019 – Present", "Writes compilers"])])
    }

    @Test("a document with one column is not checked")
    func single() {
        #expect(violations([line("Anything", 24, 30)], of: RenderedDocument(html: "", textNodes: ["Something"])) == [])
    }
}
