#if canImport(WebKit)   // Apple platforms only (R11)
import Testing
import WebKit
import CVRendering
import CVRenderingWebKitSupport

@MainActor
@Suite("#390 · the links a loaded page shows")
struct ShownLinksTests {
    static func links(in body: String) async throws -> DocumentLinks {
        let rules = try await SecureWebViewConfiguration.compileRules()
        let view = WKWebView(frame: .zero, configuration: SecureWebViewConfiguration.make(rules: rules)), delegate = SingleLoadNavigationDelegate()
        defer { withExtendedLifetime(delegate) {} }
        try await delegate.load("<!DOCTYPE html><html><head><title>Ann</title></head><body>\(body)</body></html>", in: view, timeout: patient)
        return try await ShownLinks.read(in: view, timeout: patient)
    }

    @Test("links are read as the page has them, unescaped and not resolved, with all its text")
    func read() async throws {
        let url = "https://a.example/?a=1&amp;b=2"
        let body = "<p>More on <b>paper</b></p><a href=\"\(url)\"><span>Site</span> <span>\(url)</span></a><a href=\"/x\">/x</a><a>none</a>"
        let plain = "https://a.example/?a=1&b=2"
        #expect(try await Self.links(in: body)
            == DocumentLinks(shown: [.init(destination: plain, text: "Site \(plain)")], text: "More on paper Site \(plain) /x none"))
    }

    @Test("a page with no link and no text has none")
    func empty() async throws {
        #expect(try await Self.links(in: "") == DocumentLinks(shown: [], text: ""))
    }
}
#endif
