#if os(iOS)
@testable import PrestoCV
import SwiftUI
import Testing
import UIKit

@MainActor
@Suite("A field that wraps its text never scrolls it")
struct WrappedTextLockTests {
    /// The fields' text views lie side by side with each other: the lock takes the one it stands on.
    @Test("Only the text view of the field that wraps stops scrolling")
    func onlyTheFieldThatWraps() async throws {
        let long = String(repeating: "Baker of bread and cakes. ", count: 20)
        let fields = VStack {
            TextEditor(text: .constant(long)).frame(height: 100).wrappedTextNeverScrolls(true)
            TextEditor(text: .constant(long)).frame(height: 100).wrappedTextNeverScrolls(false)
        }
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: fields)
        window.isHidden = false
        defer { window.isHidden = true }

        var scrolls: [Bool] = []
        for _ in 0..<200 where scrolls != [false, true] {
            try await Task.sleep(for: .milliseconds(25))
            scrolls = textViews(in: window)
                .sorted { $0.convert($0.bounds, to: window).minY < $1.convert($1.bounds, to: window).minY }
                .map(\.isScrollEnabled)
        }
        #expect(scrolls == [false, true])
    }

    private func textViews(in view: UIView) -> [UITextView] {
        view.subviews.flatMap { subview in (subview as? UITextView).map { [$0] } ?? textViews(in: subview) }
    }
}
#endif
