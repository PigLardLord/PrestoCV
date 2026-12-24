#if os(iOS)
@testable import PrestoCV
import SwiftUI
import Testing
import UIKit

@MainActor
@Suite("A field of several lines shows its whole text")
struct ParagraphFieldTests {
    private struct Host: View {
        @State var text: String
        @FocusState private var keyboard: String?
        @AccessibilityFocusState private var voiceOver: String?

        var body: some View {
            ScrollView {
                ParagraphField(
                    "Summary", text: $text, focus: FieldFocus(keyboard: $keyboard, voiceOver: $voiceOver),
                    as: "summary")
            }
        }
    }

    /// The editor never scrolls its text, so a text taller than the editor would lose its last lines.
    @Test(
        "The editor is as tall as its text",
        arguments: [
            "", "Baker", "Baker\n", "Baker\n\n\n\n\n\n",
            String(repeating: "Baker of bread and cakes. ", count: 40),
            String(repeating: "Baker of bread and cakes.\n", count: 20)
        ],
        [DynamicTypeSize.large, .accessibility5])
    func holdsItsText(text: String, size: DynamicTypeSize) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Host(text: text).dynamicTypeSize(size))
        window.isHidden = false
        defer { window.isHidden = true }

        var found: UITextView?
        for _ in 0..<200 where found == nil {
            try await Task.sleep(for: .milliseconds(25))
            window.layoutIfNeeded()
            found = textView(in: window).flatMap { $0.bounds.height > 0 ? $0 : nil }
        }
        let editor = try #require(found)
        let needed = editor.sizeThatFits(CGSize(width: editor.bounds.width, height: .greatestFiniteMagnitude)).height
        #expect(editor.text == text)
        #expect(!editor.isScrollEnabled)
        #expect(editor.bounds.height >= ParagraphHeight.minimum)
        let lastLine = editor.caretRect(for: editor.endOfDocument)
        #expect(editor.contentOffset == .zero)
        #expect(lastLine.maxY <= editor.bounds.height, "The last line is whole")
        #expect(editor.bounds.height < max(needed, ParagraphHeight.minimum * 4) + 4, "No empty room under a long text")
    }

    private func textView(in view: UIView) -> UITextView? {
        for subview in view.subviews {
            if let found = subview as? UITextView ?? textView(in: subview) { return found }
        }
        return nil
    }
}
#endif
