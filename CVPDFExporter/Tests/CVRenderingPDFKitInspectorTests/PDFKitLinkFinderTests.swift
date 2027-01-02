#if canImport(PDFKit)   // Apple platforms only (R11)
import Testing
import Foundation
import CVRendering
import CVRenderingNativeTestSupport
import CVRenderingPDFKitInspector

/// Links found in PDFs drawn at known positions, in 12 pt Helvetica, on macOS and on the iOS simulator.
@Suite("#390 · where PDFKit finds a document's links")
struct PDFKitLinkFinderTests {
    static let site = "https://a.example/me", blog = "https://a.example/blog/of/ann"

    static func line(_ text: String, x: Double = 40, y: Double) -> DrawnPDF.Line {
        DrawnPDF.Line(text: text, size: 12, x: x, y: y, scale: 1)
    }

    static func places(of urls: [String], in pages: [[DrawnPDF.Line]]) -> [PrintedLink] {
        let links = DocumentLinks(shown: urls.map { .init(destination: $0, text: $0) }, text: urls.joined(separator: "\n"))
        return PDFKitLinkFinder().places(of: links, in: DrawnPDF.pages(pages))
    }

    @Test("a link's box starts after the words before it and ends with the link")
    func besideOtherWords() throws {
        let places = Self.places(of: [Self.site, Self.site], in: [[Self.line(Self.site, y: 700), Self.line("GitHub \(Self.site) Berlin", y: 600)]])
        try #require(places.count == 2 && places.allSatisfy { $0.pageIndex == 0 && $0.destination == Self.site })
        let alone = places[0].box, amid = places[1].box
        #expect(abs(alone.x - 40) < 0.5 && alone.y < 700 && alone.maxY > 708 && alone.height < 20)
        #expect(amid.x > 80 && abs(amid.width - alone.width) < 0.5, "\(amid)")
    }

    @Test("a link on two lines has a box for each, and one that goes on over the page too")
    func wrapped() {
        let places = Self.places(of: [Self.site, Self.blog], in: [
            [Self.line("https://a.exam", y: 700), Self.line("ple/me", y: 685), Self.line("https://a.example/", y: 50)],
            [Self.line("blog/of/ann", y: 780)],
        ])
        #expect(places.map(\.pageIndex) == [0, 1, 0, 0])
        #expect(places.map(\.destination) == [Self.blog, Self.blog, Self.site, Self.site])
        #expect(zip(places, [50, 780, 700, 685]).allSatisfy { abs($0.box.y - $1) < 5 }, "\(places)")
    }

    @Test("a link whose box other words cover is left out, and the others stay")
    func covered() {
        let places = Self.places(of: [Self.site, Self.blog], in: [[
            Self.line(Self.site, y: 700), Self.line("Other words", x: 60, y: 702), Self.line(Self.blog, y: 600),
        ]])
        #expect(places.map(\.destination) == [Self.blog])
    }

    @Test("a link the text spells out whole is left out when other words stand in its box too", arguments: [
        [line(" Other words", x: 57, y: 700)], [line(" Other words", x: 57, y: 703)],
        [line("Berlin", y: 600), line("Other words", x: 60, y: 700)],
    ])
    func sharedBox(others: [DrawnPDF.Line]) throws {
        let text = try #require(PDFKitInspector().text(of: DrawnPDF.pages([[Self.line(Self.site, y: 700)] + others])))
        try #require(text.split(whereSeparator: \.isWhitespace).contains { $0 == Self.site }, "\(text.debugDescription)")
        #expect(Self.places(of: [Self.site], in: [[Self.line(Self.site, y: 700)] + others]).isEmpty)
    }

    @Test("punctuation around a link is outside its box")
    func punctuation() throws {
        let links = DocumentLinks(shown: [.init(destination: Self.site, text: Self.site)], text: "(\(Self.site)).\n\(Self.site)")
        let data = DrawnPDF.pages([[Self.line(Self.site, y: 700), Self.line("(\(Self.site)).", y: 600)]])
        let places = PDFKitLinkFinder().places(of: links, in: data)
        try #require(places.count == 2)
        #expect(places[1].box.x > places[0].box.x + 3 && abs(places[1].box.width - places[0].box.width) < 0.5, "\(places)")
    }

    @Test("a PDF opens the links it has, where they lie, and no others")
    func opens() {
        let place = PrintedLink(pageIndex: 0, box: PDFBox(x: 40, y: 700, width: 120, height: 12), destination: Self.site)
        func moved(_ change: (inout PDFBox) -> Void) -> PrintedLink {
            var box = place.box
            change(&box)
            return PrintedLink(pageIndex: 0, box: box, destination: Self.site)
        }
        let data = DrawnPDF.linked(place), finder = PDFKitLinkFinder()
        #expect(finder.opens([place], in: data))
        #expect(!finder.opens([], in: data) && !finder.opens([place, place], in: data) && !finder.opens([place], in: Data()))
        #expect(!finder.opens([moved { $0.y += 1 }], in: data) && !finder.opens([moved { $0.width += 1 }], in: data))
        #expect(!finder.opens([PrintedLink(pageIndex: 0, box: place.box, destination: Self.blog)], in: data))
        #expect(!finder.opens([PrintedLink(pageIndex: 1, box: place.box, destination: Self.site)], in: data))
    }

    @Test("data that is not a PDF has no link")
    func notAPDF() {
        let links = DocumentLinks(shown: [.init(destination: Self.site, text: Self.site)], text: Self.site)
        #expect(PDFKitLinkFinder().places(of: links, in: Data("not a PDF".utf8)).isEmpty)
    }
}
#endif
