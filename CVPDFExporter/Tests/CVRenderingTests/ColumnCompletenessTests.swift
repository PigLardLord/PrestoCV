import Testing
@testable import CVRendering

@Suite("#469 · what a PDF in two columns can get wrong")
struct ColumnCompletenessTests {
    private static let page = PDFBox(x: 0, y: 0, width: 595, height: 842)
    private let document = RenderedDocument(
        html: "", textNodes: [],
        columns: .init(header: [["Ada Example", "Engineer", "ada@example.com", "000 000 0000"]],
                       side: ["Skills", "Swift", "Git", "Safety course for night work", "2008"],
                       main: ["Experience", "Engineer", "03/2019 – Present", "Writes compilers"])
    )

    private func line(_ text: String, _ x: Double, _ y: Double, page: Int = 0, width: Double = 90, height: Double = 12) -> PDFTextLine {
        PDFTextLine(pageIndex: page, text: text, box: PDFBox(x: x, y: y, width: width, height: height), glyphHeight: 10)
    }

    /// The header across the page, then the two columns side by side, the main one going on to page 2.
    private var good: [PDFTextLine] {
        [line("Ada Example", 24, 786, width: 300, height: 20), line("Engineer", 24, 772, height: 11), line("ADA@EXAMPLE.COM", 24, 758), line("000 000 0000", 300, 758),
         line("Skills", 24, 732),  line("Swift Git", 24, 717), line("Safety course", 24, 702),
         line("for night work", 24, 688), line("2008", 24, 674), line("Experience", 220, 50),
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
        let document = RenderedDocument(html: "", textNodes: [], columns: .init(header: [["Ada"]], side: ["Git"], main: ["Chief Engineer", "2008", "Text"]))
        let lines = [line("Ada", 24, 780), line("Git", 24, 700), line("Chief", 220, 700), line("2008", 480, 700.5, height: 10), line("Engineer", 220, 686), line("Text", 220, 672)]
        #expect(violations(lines, of: document) == [])
    }

    /// The document of one header text, `side` in the side column and one text in the main one.
    private func beside(_ side: [String]) -> RenderedDocument {
        RenderedDocument(html: "", textNodes: [], columns: .init(header: [["Ada"]], side: side, main: ["Text"]))
    }

    @Test("a name made of the words of two others, with a third between them, leaves those whole")
    func nameOfOtherNames() {
        let names = ["Data", "Python", "Analysis", "Data analysis"]
        let lines = names.enumerated().map { line($1, 24, 700 - 14 * Double($0)) }
        let others = [line("Ada", 24, 780), line("Text", 220, 700)]
        #expect(violations(others + lines, of: beside(names)) == [])
        #expect(violations(others + lines.dropLast(), of: beside(names)) == [.misplaced(["Data analysis"])])
    }

    @Test("a name that wraps in the middle of a word beside another text is whole, and a text stands for no other")
    func wrappedWord() {
        let document = RenderedDocument(html: "", textNodes: [], columns: .init(header: [["Ada"]], side: ["Git"], main: ["night-shift", "2008", "Text"]))
        let lines = [line("Ada", 24, 780), line("Git", 24, 700), line("night-", 220, 700), line("2008", 480, 700), line("shift", 220, 686), line("Text", 220, 672)]
        #expect(violations(lines, of: document) == [])
        // The rest of the name stands under its date, goes on as another word, or is lost.
        for rest in [line("shift", 480, 686), line("shelf", 220, 686), line("Text", 220, 686)] {
            #expect(violations(lines.map { $0.text == "shift" ? rest : $0 }, of: document) == [.misplaced(["night-shift"])])
        }
        // Its start is a piece of another word.
        for start in ["fortnight-", "night-time"] {
            #expect(violations(lines.map { $0.text == "night-" ? line(start, 220, 700) : $0 }, of: document) == [.misplaced(["night-shift"])])
        }
    }

    private func headed(_ header: [String]) -> RenderedDocument {
        RenderedDocument(html: "", textNodes: [], columns: .init(header: [header], side: ["Git"], main: ["Text"]))
    }
    private var columns: [PDFTextLine] { [line("Git", 24, 600), line("Text", 220, 600)] }

    @Test("contacts that wrap beside others are whole, wherever their lines break and whichever stands higher", arguments: [
        // In one row, the first one wraps in the middle of a word.
        [("maximiliana@", 24, 740), ("Berlin", 200, 740), ("example.com", 24, 726)],
        // Read as one line with what stands beside it.
        [("maximiliana@ Berlin", 24, 740), ("example.com", 24, 726)],
        // The second wraps, and the first is centred beside its three lines, or ends with them.
        [("maximiliana@example.com", 24, 726), ("Ber", 200, 740), ("l", 200, 726), ("in", 200, 712)],
        [("maximiliana@example.com", 24, 712), ("Ber", 200, 740), ("l", 200, 726), ("in", 200, 712)],
    ] as [[(String, Double, Double)]])
    func wrappedContacts(contacts: [(String, Double, Double)]) {
        let header = [line("Ada", 24, 780)] + contacts.map { line($0.0, $0.1, $0.2, width: $0.0.contains(" ") ? 260 : 120) }
        #expect(violations(header + columns, of: headed(["Ada", "maximiliana@example.com", "Berlin"])) == [])
        #expect(violations(header.dropLast() + columns, of: headed(["Ada", "maximiliana@example.com", "Berlin"])) != [])
    }

    @Test("a text beside the one before it is out of order on its left, and one above it is too")
    func wrongOrder() {
        let document = headed(["Ada", "maximiliana@example.com", "Berlin"])
        let left = [line("Ada", 24, 780), line("Berlin", 24, 740), line("maximiliana@example.com", 200, 740, width: 150)]
        #expect(violations(left + columns, of: document) == [.misplaced(["Berlin"])])
        let above = [line("Ada", 24, 780), line("Berlin", 200, 760), line("maximiliana@example.com", 24, 740, width: 150)]
        #expect(violations(above + columns, of: document) == [.misplaced(["Berlin"])])
    }

    @Test("a line that reaches into a margin is cut, at the foot and at the top; one wholly in a margin is a copy nobody sees")
    func cut() {
        #expect(violations(changed("Experience", to: line("Experience", 220, 30))) == [.cut(page: 0, text: "Experience")])
        #expect(violations(changed("Writes compilers", to: line("Writes compilers", 220, 798, page: 1), line("Writes compilers", 220, 765, page: 1)))
            == [.cut(page: 1, text: "Writes compilers")])
        #expect(violations(good + [line("Engineer", 220, 20), line("Experience", 220, 815, page: 1)]) == [])
    }

    @Test("two lines one over the other are reported, in one column or across both")
    func overlap() {
        #expect(violations(changed("Skills", to: line("Skills", 24, 720))) == [.overlap(page: 0, text: "Skills", other: "Swift Git")])
        #expect(violations(changed("Experience", to: line("Experience", 100, 732))) == [.overlap(page: 0, text: "Skills", other: "Experience"), .misplaced(["Experience"])])
        #expect(violations(changed("ADA@EXAMPLE.COM", to: line("ADA@EXAMPLE.COM", 24, 758, width: 300)))
            == [.overlap(page: 0, text: "ADA@EXAMPLE.COM", other: "000 000 0000")])
        #expect(violations(changed("Skills", to: line("Skills", 24, 724))) == [])          // close lines share a little
    }

    @Test("a line that ends more than a point past its column is reported, in the side column and in the main one")
    func pastColumn() {
        // The side column ends at 196.35, the main one with the page at 595.
        #expect(violations(changed("Swift Git", to: line("Swift Git", 24, 717, width: 173))) == [])
        #expect(violations(changed("Swift Git", to: line("Swift Git", 24, 717, width: 174))) == [.pastColumn(page: 0, text: "Swift Git")])
        #expect(violations(changed("Experience", to: line("Experience", 220, 50, width: 375.5))) == [])
        #expect(violations(changed("Experience", to: line("Experience", 220, 50, width: 377)))
            == [.pastColumn(page: 0, text: "Experience")])
    }

    @Test("a text lost, in the other column or out of the document's order is reported")
    func misplaced() {
        #expect(violations(changed("Writes compilers")) == [.misplaced(["Writes compilers"])])
        #expect(violations(changed("2008", to: line("2008", 220, 674))) == [.misplaced(["2008"])])
        #expect(violations(changed("Skills", to: line("Skills", 24, 600)))
            == [.misplaced(["Swift", "Git", "Safety course for night work", "2008"])])
        #expect(violations(good.map { $0.pageIndex == 1 && $0.text == "Engineer" ? line("Engineer", 220, 600, page: 1) : $0 })
            == [.misplaced(["03/2019 – Present", "Writes compilers"])])
    }

    @Test("the header is a part of its own, above both columns: a text of it lost or out of order, or a column's text in it, is reported")
    func header() {
        #expect(violations(changed("000 000 0000")) == [.misplaced(["000 000 0000"])])
        #expect(violations(changed("ADA@EXAMPLE.COM", to: line("ADA@EXAMPLE.COM", 24, 600))) == [.misplaced(["000 000 0000"])])
        #expect(violations(changed("000 000 0000", to: line("000 000 0000", 24, 700, page: 1))) == [.misplaced(["000 000 0000"])])
        // A title of the main column beside the contacts: it is not in its column.
        #expect(violations(changed("Experience", to: line("Experience", 420, 758))) == [.misplaced(["Experience"])])
        // The header's job title never stands for the same words missing from a column.
        #expect(violations(good.filter { !($0.pageIndex == 1 && $0.text == "Engineer") }) == [.misplaced(["Engineer"])])
    }

    @Test("a header that starts at the main column's edge is whole too, its name on two lines")
    func indentedHeader() {
        let header = [line("Ada", 224, 786, height: 20), line("Example", 224, 764, height: 20), line("Engineer", 224, 750, height: 11),
                      line("ada@example.com", 224, 736), line("000 000 0000", 400, 736)]
        // The side column starts 24 points lower; the main one's lines stay at the foot and on page 2.
        let columns = good.dropFirst(4).map { $0.box.x < 196 ? line($0.text, $0.box.x, $0.box.y - 24) : $0 }
        #expect(violations(header + columns) == [])
    }

    @Test("a document with one column is not checked")
    func single() {
        #expect(violations([line("Anything", 24, 30)], of: RenderedDocument(html: "", textNodes: ["Something"])) == [])
    }
}
