#if os(macOS)   // macOS only (R11)
import Testing
import Foundation
import AppKit
import WebKit
import CVRendering
@testable import CVRenderingMacOS
@testable import CVRenderingWebKitSupport
import CVRenderingTestSupport
import CVRenderingNativeTestSupport

/// Nested in the renderer's serialized suite, so no other test's render runs while these do.
extension MacPDFRendererTests {
    @MainActor
    @Suite("#942 · the page is held awake while AppKit prints it")
    struct PrintHoldTests {
        /// How a render ends.
        enum Exit: CaseIterable, Sendable { case success, limit, cancellation }

        private static func mark(in view: WKWebView) async throws -> String? {
            let patient = MainActorTimeLimit(MacPDFRendererTests.patience, clock: ContinuousClock())
            let script = "return typeof globalThis.\(PageHold.marker)"
            return try await DocumentReadiness.evaluate(script, in: view, timeout: patient)
        }

        /// The web view of the render that started after `existing` was read.
        private static func renderedView(besides existing: Set<ObjectIdentifier>) -> WKWebView? {
            NSApplication.shared.windows.lazy.filter { !existing.contains(ObjectIdentifier($0)) }
                .compactMap { $0.contentView as? WKWebView }.first
        }

        @Test("the hold is there while a print runs, and gone with the web view after every kind of end",
              arguments: Exit.allCases)
        func held(until exit: Exit) async throws {
            let document = try ContractFixture.rendered()
            let lines = String(repeating: "<p>Line of a long document.</p>", count: 5_000)
            let long = document.html.replacingOccurrences(of: "</main>", with: lines + "</main>")
            let rules = try await SecureWebViewConfiguration.compileRules()
            let renderer = MacPDFRenderer(rules: rules, clock: ContinuousClock(),
                                          printTimeout: exit == .limit ? .zero : MacPDFRendererTests.patience)
            #expect(await eventually { PrintJob.runningCount == 0 })
            let existing = Set(NSApplication.shared.windows.map(ObjectIdentifier.init))
            let render = Task { try await renderer.render(html: long, page: .a4) }
            #expect(await MacPDFRendererTests.renderWindowAppears(besides: existing), "the render did not start")
            var view = Self.renderedView(besides: existing)
            weak let kept = view

            // The page answers calls in the order they are made: one made while the print runs sees the hold even when
            // the answer comes later.
            // A print whose limit is zero leaves no time for that, and only its end is looked at.
            if exit != .limit {
                while PrintJob.runningCount == 0, !Task.isCancelled { await Task.yield() }
                #expect(try await Self.mark(in: try #require(view)) == "function")
            }
            if exit == .cancellation { render.cancel() }
            let result = await render.result
            switch exit {
            case .success: #expect(throws: Never.self) { _ = try result.get() }
            case .limit: #expect(throws: MacPDFRenderer.Failure.printTimedOut) { _ = try result.get() }
            case .cancellation: #expect(throws: CancellationError.self) { _ = try result.get() }
            }
            #expect(try await Self.mark(in: try #require(view)) == "undefined")
            view = nil
            #expect(await eventually { kept == nil }, "the web view outlives its render")
        }
    }
}
#endif
