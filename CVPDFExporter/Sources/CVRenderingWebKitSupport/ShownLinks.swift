#if canImport(WebKit)   // Apple-only adapter support (R11): the whole file is platform-guarded
import Foundation
import WebKit
import CVRendering

/// Reads the links a loaded document shows, with its text, for a print path that does not keep them (#390). The script
/// runs in the readiness world, which the page can neither see nor change, and `DocumentLinks` checks what it reads.
@MainActor
public enum ShownLinks {
    static let script = """
        const texts = [], walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
        while (walker.nextNode()) { texts.push(walker.currentNode.data); }
        const links = [...document.querySelectorAll('a[href]')]
            .map(link => ({ destination: link.getAttribute('href'), text: link.textContent }));
        return JSON.stringify({ links, text: texts.join('\\n') });
        """

    private struct Page: Decodable { let links: [DocumentLinks.Shown], text: String }

    public static func read(in webView: WKWebView, timeout: MainActorTimeLimit) async throws(DocumentReadiness.Failure) -> DocumentLinks {
        guard let json = try await DocumentReadiness.evaluate(script, in: webView, timeout: timeout) else { throw .scriptFailed }
        do {
            let page = try JSONDecoder().decode(Page.self, from: Data(json.utf8))
            return DocumentLinks(shown: page.links, text: page.text)
        } catch { throw .scriptFailed }
    }
}
#endif
