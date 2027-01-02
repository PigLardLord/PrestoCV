#if canImport(WebKit)   // Apple-only adapter support (R11): the whole file is platform-guarded
import WebKit

/// Keeps the process of a web view's page awake while other work waits for it, such as a print.
///
/// A web view that is shown nowhere gives its page's process a foreground priority only while the page loads or a
/// script call is pending. About a second later the process has the lowest priority, and on a busy device a print that
/// waits for it may get nothing for a minute (#942). So one script call stays pending during the work. It waits for a
/// promise in the readiness world, which the page can neither see nor settle (R8).
@MainActor
public enum PageHold {
    /// The function that ends the hold, in the readiness world: there while the hold lasts, then gone.
    static let marker = "cvEndHold"
    private static let begin = "await new Promise(end => { globalThis.\(marker) = end; }); delete globalThis.\(marker);"
    private static let end = "globalThis.\(marker)?.();"

    /// Does `work` with the page held, and ends the hold however the work ends. One hold at a time for each web view.
    /// Nothing waits for the two calls: WebKit runs them in the order they are made, and ends the first one itself when
    /// the page's process is gone.
    public static func keepAwake<Value>(_ webView: WKWebView,
                                        during work: @MainActor () async throws -> Value) async rethrows -> Value {
        webView.callAsyncJavaScript(begin, in: nil, in: DocumentReadiness.world) { _ in }
        defer { webView.callAsyncJavaScript(end, in: nil, in: DocumentReadiness.world) { _ in } }
        return try await work()
    }
}
#endif
