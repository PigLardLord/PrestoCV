import Foundation

/// The links a printed document may open, and the words around them (#390).
///
/// They are read back from the page that is printed, so nothing about them is taken on trust: a link is kept only when its
/// destination is one the builder lets through (`WebLink`), already in the form the builder prints, and its text says it in
/// full. A document may come from a file someone else wrote, and what a link opens must be what its reader sees.
public struct DocumentLinks: Sendable, Equatable {
    /// A link of the page: where it leads, and the text it shows.
    public struct Shown: Sendable, Equatable, Decodable {
        public let destination: String, text: String
        public init(destination: String, text: String) { self.destination = destination; self.text = text }
    }

    /// The most links a PDF gets. A document may hold thousands, and each is looked for in the whole text.
    public static let limit = 200

    /// The destination of each link, in the page's order.
    public let destinations: [String]
    /// How often the page has each word, those of its links too, in UTF-16 as the text of a PDF is searched.
    let words: [[UInt16]: Int]

    /// `text` is all the text of the page, that of `shown` included.
    public init(shown: [Shown], text: String) {
        destinations = Array(shown.lazy.filter(Self.opensWhatItSays).map(\.destination).prefix(Self.limit))
        words = Dictionary(text.split(whereSeparator: \.isWhitespace).map { (Array($0.utf16), 1) }, uniquingKeysWith: +)
    }

    private static func opensWhatItSays(_ link: Shown) -> Bool {
        WebLink(link.destination)?.url == link.destination
            && URL(string: link.destination)?.absoluteString == link.destination
            && link.text.split(whereSeparator: \.isWhitespace).contains { $0 == link.destination }
    }
}

/// A place on a page of a PDF that opens a link.
public struct PrintedLink: Sendable, Equatable {
    /// 0 for the first page.
    public let pageIndex: Int
    public let box: PDFBox, destination: String
    public init(pageIndex: Int, box: PDFBox, destination: String) {
        self.pageIndex = pageIndex; self.box = box; self.destination = destination
    }
}

/// Outbound port: finds where a PDF prints the links of its document, and checks where they open (PDFKit on Apple platforms).
public protocol PrintedLinkFinding: Sendable {
    /// One place for each line a link stands on. A link whose place is not certain has none: a link over other words is
    /// worse than no link.
    func places(of links: DocumentLinks, in data: Data) -> [PrintedLink]

    /// Whether the links that open in the PDF are `places` and no others.
    func opens(_ places: [PrintedLink], in data: Data) -> Bool
}
