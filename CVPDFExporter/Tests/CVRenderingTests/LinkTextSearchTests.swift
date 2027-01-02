import Testing
import CVRendering

@Suite("#390 · where a PDF's text spells out the document's links")
struct LinkTextSearchTests {
    typealias Found = LinkTextSearch.Found

    /// The links and words of a page whose links show `links`, with `text` around them.
    static func links(_ links: [String], text: String = "") -> DocumentLinks {
        DocumentLinks(shown: links.map { .init(destination: $0, text: $0) }, text: ([text] + links).joined(separator: "\n"))
    }

    /// What the search finds, each part as its page and its characters.
    static func found(_ links: DocumentLinks, in pages: [String]) -> [String: [[String]]] {
        Dictionary(grouping: LinkTextSearch.find(links, in: pages), by: \.destination).mapValues { found in
            found.map { $0.parts.map { part in
                "\(part.page):" + String(decoding: Array(pages[part.page].utf16)[part.characters], as: UTF16.self)
            } }
        }
    }

    @Test("a link is found by its words, beside other words of its line")
    func oneLine() {
        #expect(Self.found(Self.links(["https://a.example/me"]), in: ["Ann\nGitHub https://a.example/me Berlin"])
            == ["https://a.example/me": [["0:https://a.example/me"]]])
    }

    @Test("a link that wraps is found whole, also from one page to the next")
    func wraps() {
        let links = Self.links(["https://a.example/long/path"])
        #expect(Self.found(links, in: ["See\nhttps://a.exam\nple/long/path\nEnd"])
            == ["https://a.example/long/path": [["0:https://a.exam\nple/long/path"]]])
        #expect(Self.found(links, in: ["See\nhttps://a.exam\n", "ple/long/path\nEnd"])
            == ["https://a.example/long/path": [["0:https://a.exam", "1:ple/long/path"]]])
    }

    @Test("characters outside the first plane before a link do not move it")
    func emoji() {
        #expect(Self.found(Self.links(["tel:+49301234"]), in: ["👩🏽‍💻 é tel:+49301234"]) == ["tel:+49301234": [["0:tel:+49301234"]]])
    }

    @Test("two links on one line, and one link twice, have a place each")
    func several() {
        let pages = ["https://a.example https://b.example\nhttps://a.example"]
        #expect(Self.found(Self.links(["https://a.example", "https://b.example", "https://a.example"]), in: pages)
            == ["https://a.example": [["0:https://a.example"], ["0:https://a.example"]], "https://b.example": [["0:https://b.example"]]])
    }

    @Test("a link that begins another is not placed on the longer one")
    func prefix() {
        let short = "https://a.example/me", long = "https://a.example/me/blog"
        #expect(Self.found(Self.links([short, long]), in: ["\(short)\nhttps://a.example/me\n/blog"]) == [short: [["0:\(short)"]], long: [["0:https://a.example/me\n/blog"]]])
        #expect(Self.found(Self.links([short, long]), in: ["\(short)\nBerlin\n/blog"]).isEmpty,
                "the longer link is not found, so the one line may be its first and not the shorter link")
    }

    @Test("a link that another text holds inside a longer word has no certain place")
    func insideALongerWord() {
        let links = Self.links(["https://a.example"], text: "Seen on https://a.example.org last year")
        #expect(Self.found(links, in: ["Seen on https://a.example\n.org last year"]).isEmpty,
                "the link itself is not in the PDF, for example past the page limit")
    }

    @Test("a link that another text names as well is placed on both, since both say where it leads")
    func namedInAText() {
        let links = Self.links(["https://a.example"], text: "More on https://a.example today")
        #expect(Self.found(links, in: ["More on https://a.example today\nhttps://a.example"])["https://a.example"]?.count == 2)
    }

    @Test("a link found more often than the document has it has no certain place")
    func tooOften() {
        #expect(Self.found(Self.links(["https://a.example"]), in: ["https://a.example\nhttps://a.example"]).isEmpty)
    }

    @Test("a link whose text the PDF lacks, or runs together with other words, is left out and the others stay", arguments: [
        "https://b.example", "https://b.example\nhttps://a.exampleBerlin", "https://b.example\nxhttps://a.example",
        "https://b.example\nhttps://a.exa Berlin mple", "https://b.example\nHTTPS://A.EXAMPLE",
    ])
    func absent(page: String) {
        #expect(Self.found(Self.links(["https://a.example", "https://b.example"]), in: [page]) == ["https://b.example": [["0:https://b.example"]]])
    }

    @Test("the pieces of a link join over the end of a line or a page, and never over a space inside a line", arguments: [
        ("https://bank.example\n.evil.example", true), ("https://bank.example \n .evil.example", true),
        ("https://bank.example\u{2028}.evil.example", true), ("https://bank.example\r\n.evil.example", true),
        ("https://bank.example .evil.example", false), ("https://bank.example\u{A0}.evil.example", false),
        ("https://bank.example\t.evil.example", false),
    ])
    func spaceInsideALine(page: String, isFound: Bool) {
        let links = Self.links(["https://bank.example.evil.example"])
        #expect(Self.found(links, in: [page]).isEmpty == !isFound)
        #expect(Self.found(links, in: ["https://bank.example", ".evil.example"]).count == 1)
    }

    @Test("punctuation that closes or opens around an address is not part of it", arguments: [
        "Portfolio: https://ann.example.", "See https://ann.example, then call", "https://ann.example; https://b.example",
        "Seen (https://ann.example).", "«https://ann.example»", "[https://ann.example]:", "\"https://ann.example\"", "“https://ann.example”",
    ])
    func punctuation(text: String) {
        let url = "https://ann.example", links = Self.links([url], text: text)
        #expect(Self.found(links, in: [text + "\n" + url]) == [url: [["0:\(url)"], ["0:\(url)"]]])
        #expect(Self.found(links, in: [text.replacing("ann.example", with: "ann.\nexample") + "\n" + url])[url]?.count == 2)
    }

    @Test("punctuation with more of an address after it still makes another address", arguments: [
        "https://ann.example.evil.example", "https://ann.example:8080", "https://ann.example).evil.example", "https://ann.example...x",
        "x(https://ann.example)", "https://ann.example/", "https://ann.example?",
    ])
    func punctuationInsideAnAddress(text: String) {
        #expect(Self.found(Self.links(["https://ann.example"], text: text), in: [text + "\nhttps://ann.example"]).isEmpty)
    }

    @Test("a link whose destination ends in punctuation is not taken for the one without it")
    func destinationWithPunctuation() {
        let short = "https://a.example/x", long = "https://a.example/x."
        let links = Self.links([short, long])
        #expect(Self.found(links, in: ["\(long)\n\(short)"]) == [long: [["0:\(long)"]], short: [["0:\(short)"]]])
        #expect(Self.found(links, in: ["\(short) .\n\(short)"]).isEmpty, "the longer one is not found, so either line may be its")
    }

    @Test("no page and no link give nothing")
    func nothing() {
        #expect(LinkTextSearch.find(Self.links(["https://a.example"]), in: []).isEmpty)
        #expect(LinkTextSearch.find(Self.links([]), in: ["https://a.example"]).isEmpty)
    }

    @Test("the longest document with the most links is searched at once", .timeLimit(.minutes(1)))
    func largest() {
        let urls = (0..<DocumentLinks.limit).map { "https://a.example/\($0)/" + String(repeating: "h", count: 1_000) }
        let text = String(repeating: "https://a.example/h ", count: 13_000)
        #expect(LinkTextSearch.find(Self.links(urls, text: text), in: [text, urls.joined(separator: "\n")]).count == urls.count)
    }
}

@Suite("#390 · the links a document may open")
struct DocumentLinksTests {
    @Test("a link opens what the builder lets through and its text says", arguments: [
        "https://a.example/x?y=1&z=(2)#p", "http://a.example", "mailto:ann@a.example", "tel:+49-30-1234",
    ])
    func kept(url: String) {
        #expect(DocumentLinks(shown: [.init(destination: url, text: "Site \(url)")], text: "").destinations == [url])
    }

    @Test("any other destination is dropped", arguments: [
        "javascript:alert(1)", "file:///etc/passwd", "data:text/html,x", "ftp://a.example/", "prestocv://open", "/relative", "",
        "https://ann:secret@a.example/", "https://a.example:8443/", "https://аpple.example/", "https://a.example/ x", "https://a.example/\n",
        "HTTPS:", "mailto:ann@a.example?bcc=eve@b.example", "sms:+4930123", "https:///a", "x-apple.systempreferences:",
    ])
    func dropped(url: String) {
        #expect(DocumentLinks(shown: [.init(destination: url, text: url)], text: url).destinations.isEmpty)
    }

    @Test("a link whose text does not say its whole destination is dropped", arguments: [
        "https://bank.example", "My site", "", "https://evil.example/", "https://evil.example.bank.example", "see:https://evil.example",
    ])
    func textSaysOtherwise(text: String) {
        #expect(DocumentLinks(shown: [.init(destination: "https://evil.example", text: text)], text: text).destinations.isEmpty)
    }

    @Test("a document with more links than the limit keeps the first ones")
    func limit() {
        let urls = (0...DocumentLinks.limit).map { "https://a.example/\($0)" }
        #expect(DocumentLinks(shown: urls.map { .init(destination: $0, text: $0) }, text: "").destinations == Array(urls.dropLast()))
    }
}
