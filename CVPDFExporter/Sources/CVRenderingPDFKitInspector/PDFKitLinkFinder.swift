#if canImport(PDFKit)   // Apple-only adapter (R11): the whole file is platform-guarded
import Foundation
import PDFKit
import CVRendering

/// Finds where a PDF prints the links of its document, with PDFKit (#390): the characters that spell a link out, then the
/// box of each line they are on. A box counts only when PDFKit, asked what stands inside it, answers with that line of the
/// link and nothing else; a link with a box that fails is left out whole.
public struct PDFKitLinkFinder: PrintedLinkFinding {
    public init() {}

    public func places(of links: DocumentLinks, in data: Data) -> [PrintedLink] {
        guard !links.destinations.isEmpty, let document = PDFDocument(data: data) else { return [] }
        let pages = (0..<document.pageCount).map(document.page(at:))
        return LinkTextSearch.find(links, in: pages.map { $0?.string ?? "" }).flatMap { Self.places(of: $0, on: pages) ?? [] }
    }

    public func opens(_ places: [PrintedLink], in data: Data) -> Bool {
        guard let document = PDFDocument(data: data) else { return false }
        var left = places
        for index in 0..<document.pageCount {
            for annotation in document.page(at: index)?.annotations ?? [] {
                guard let place = left.firstIndex(where: { Self.lies(annotation, at: $0, onPage: index) }) else { return false }
                left.remove(at: place)
            }
        }
        return left.isEmpty
    }

    /// Whether a link of the PDF is `place`, within a tenth of a point: a PDF rounds its numbers.
    private static func lies(_ annotation: PDFAnnotation, at place: PrintedLink, onPage index: Int) -> Bool {
        let box = annotation.bounds, apart = [box.minX - place.box.x, box.minY - place.box.y, box.maxX - place.box.maxX, box.maxY - place.box.maxY]
        return place.pageIndex == index && annotation.url?.absoluteString == place.destination && apart.allSatisfy { abs($0) < 0.1 }
    }

    private static func places(of link: LinkTextSearch.Found, on pages: [PDFPage?]) -> [PrintedLink]? {
        var places: [PrintedLink] = [], spelledOut = ""
        for part in link.parts {
            guard let page = pages[part.page], let selection = page.selection(for: NSRange(part.characters)) else { return nil }
            for line in selection.selectionsByLine() {
                let text = characters(of: line)
                guard !text.isEmpty else { continue }
                let box = line.bounds(for: page)
                guard characters(of: page.selection(for: middle(of: box))) == text else { return nil }
                spelledOut += text
                places.append(PrintedLink(pageIndex: part.page, box: PDFBox(x: box.minX, y: box.minY, width: box.width, height: box.height),
                                          destination: link.destination))
            }
        }
        return spelledOut == link.destination ? places : nil
    }

    private static func characters(of selection: PDFSelection?) -> String {
        (selection?.string ?? "").filter { !$0.isWhitespace }
    }

    /// The box without its upper and lower edge, where the glyph boxes of lines set close reach into each other.
    private static func middle(of box: CGRect) -> CGRect { box.insetBy(dx: 0.5, dy: box.height * 0.3) }
}
#endif
