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
        #expect(editor.bounds.height >= needed, "A line with too little room is not drawn at all")
        #expect(editor.bounds.height < max(needed, ParagraphHeight.minimum * 4) + 4, "No empty room under a long text")
    }

    /// The text view leaves out the last line of a paragraph that lacks a point of room, and says nothing: only the
    /// picture shows it.
    @Test("The last line of a paragraph is drawn, at every text size", arguments: DynamicTypeSize.allCases, [20, 50])
    func drawsItsLastLine(size: DynamicTypeSize, words: Int) async throws {
        let text = Array(repeating: "Mmm", count: words).joined(separator: " ")
        let window = try Pixels.window(
            showing: Host(text: text).dynamicTypeSize(size), size: CGSize(width: 390, height: 2400), in: .light)
        defer { window.isHidden = true }
        var found: UITextView?
        for _ in 0..<200 where found == nil {
            try await Task.sleep(for: .milliseconds(25))
            window.layoutIfNeeded()
            found = textView(in: window).flatMap { $0.bounds.height > 0 ? $0 : nil }
        }
        let editor = try #require(found)
        let frame = editor.convert(editor.bounds, to: window)
        let needed = editor.sizeThatFits(CGSize(width: frame.width, height: .greatestFiniteMagnitude)).height
        let line = try #require(editor.font).lineHeight
        let end = frame.minY + needed - EditorInset.vertical
        let pixels = try Pixels(of: window)
        let last = Int(end - line * 0.8)..<Int(end)
        try #require(needed > line * 2 && last.upperBound < pixels.height)
        let hasInk = last.contains { row in
            pixels.colours[(row * pixels.width)..<((row + 1) * pixels.width)].contains { $0.red < 0.3 }
        }
        #expect(hasInk, "Rows \(last) of a field at \(frame) that needs \(needed)")
    }

    private func textView(in view: UIView) -> UITextView? {
        for subview in view.subviews {
            if let found = subview as? UITextView ?? textView(in: subview) { return found }
        }
        return nil
    }
}
#endif
