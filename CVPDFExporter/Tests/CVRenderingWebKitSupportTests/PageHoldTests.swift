#if canImport(WebKit)   // Apple platforms only (R11)
import Testing
import Foundation
import WebKit
@testable import CVRenderingWebKitSupport
import CVRenderingNativeTestSupport

@MainActor
@Suite("#942 · a page kept awake while it is printed", .timeLimit(.minutes(3)))
struct PageHoldTests {
    struct WorkFailed: Error {}

    /// A page in a secure web view, as the renderers load it.
    private func loadedPage() async throws -> (view: WKWebView, delegate: SingleLoadNavigationDelegate) {
        let rules = try await SecureWebViewConfiguration.compileRules()
        let view = WKWebView(frame: .zero, configuration: SecureWebViewConfiguration.make(rules: rules))
        let delegate = SingleLoadNavigationDelegate()
        try await delegate.load("<p>Printed</p>", in: view, timeout: patient)
        return (view, delegate)
    }

    /// "function" while the hold's script waits for its end, "undefined" before it starts and once it has gone on.
    private func mark(in view: WKWebView) async throws -> String? {
        try await DocumentReadiness.evaluate("return typeof globalThis.\(PageHold.marker)", in: view, timeout: patient)
    }

    private func processOfPage(in view: WKWebView) -> pid_t? {
        (view.value(forKey: "_webProcessIdentifier") as? NSNumber)?.int32Value
    }

    @Test("a script waits in the page during the work, and has ended after it")
    func success() async throws {
        let (view, delegate) = try await loadedPage()
        let during = try await PageHold.keepAwake(view) { try await mark(in: view) }
        #expect(during == "function")
        #expect(try await mark(in: view) == "undefined")
        withExtendedLifetime(delegate) {}
    }

    @Test("the script has ended after work that fails, and the failure is the work's own")
    func failure() async throws {
        let (view, delegate) = try await loadedPage()
        var during: String?
        await #expect(throws: WorkFailed.self) {
            try await PageHold.keepAwake(view) {
                during = try await mark(in: view)
                throw WorkFailed()
            }
        }
        #expect(during == "function")
        #expect(try await mark(in: view) == "undefined")
        withExtendedLifetime(delegate) {}
    }

    @Test("the page's own world cannot see the hold, so nothing in a document can end it")
    func ownWorld() async throws {
        let (view, delegate) = try await loadedPage()
        try await PageHold.keepAwake(view) {
            let script = "typeof globalThis.\(PageHold.marker)"
            let inThePage = try await view.evaluateJavaScript(script, in: nil, contentWorld: .page)
            #expect(inThePage as? String == "undefined")
            #expect(try await mark(in: view) == "function")
        }
        withExtendedLifetime(delegate) {}
    }

    @Test("a hold on a page whose process ends during the work keeps neither the work nor the web view")
    func processGone() async throws {
        weak var kept: WKWebView?
        do {
            let (view, delegate) = try await loadedPage()
            kept = view
            let during = try await PageHold.keepAwake(view) {
                let mark = try await mark(in: view)
                let process = try #require(processOfPage(in: view))
                try #require(process > 0, "no process to end: 0 would end the tests' own group")
                kill(process, SIGKILL)
                #expect(await eventually { processOfPage(in: view) != process }, "WebKit did not see the process end")
                return mark
            }
            #expect(during == "function")
            withExtendedLifetime(delegate) {}
        }
        #expect(await eventually { kept == nil })
    }
}
#endif
