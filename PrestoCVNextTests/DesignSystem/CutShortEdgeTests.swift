#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

/// The lower edge of a block that is given less height than its content needs (#919): it fades while there is more
/// below, it does not at the end, and a line closes it. Read from the pixels of a red content, in light and dark.
@MainActor
@Suite("cutShortEdge()")
struct CutShortEdgeTests {
    private static let height: CGFloat = 200

    @Test("Content that goes on fades at the lower edge, and shows whole once scrolled to its end",
          arguments: [UIUserInterfaceStyle.light, .dark])
    func fadesUntilTheEnd(in style: UIUserInterfaceStyle) async throws {
        let window = try Pixels.window(showing: Self.block(contentHeight: 600), in: style)
        defer { window.isHidden = true }
        let faded = try await Self.redRows(in: window) { $0 < Self.height - 20 }
        #expect(faded > 0 && faded < Self.height - 20, "The lower end fades: \(faded) rows of \(Self.height) are whole")

        let scroll = try #require(Self.scrollView(in: window))
        scroll.contentOffset.y = scroll.contentSize.height - scroll.bounds.height
        let whole = try await Self.redRows(in: window) { $0 >= Self.height - 2 }
        #expect(whole >= Self.height - 2, "At the end only the line lies over the content: \(whole) of \(Self.height)")
        #expect(whole < Self.height, "The line stays")
    }

    @Test("Content that fits has no fade and no line: it shows as without the edge",
          arguments: [UIUserInterfaceStyle.light, .dark])
    func contentThatFits(in style: UIUserInterfaceStyle) async throws {
        let plain = try await Self.settledRedRows(of: Self.block(contentHeight: Self.height, hasEdge: false), in: style)
        let edged = try await Self.settledRedRows(of: Self.block(contentHeight: Self.height), in: style)
        #expect(plain > Self.height - 2, "The block itself shows whole: \(plain) of \(Self.height)")
        #expect(edged == plain)
    }

    // MARK: Helpers

    /// The block stands at the bottom of the window, clear of the status bar, which would push its content down.
    private static func block(contentHeight: CGFloat, hasEdge: Bool = true) -> some View {
        let scroll = ScrollView {
            Rectangle().fill(Color(red: 1, green: 0, blue: 0)).frame(height: contentHeight)
        }
        .frame(height: height)
        return Group {
            if hasEdge { scroll.cutShortEdge() } else { scroll }
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
        .background(Color.groupedBackground)
        .ignoresSafeArea()
    }

    /// The red rows of a view once it had the time to show an edge, if there were one.
    private static func settledRedRows(of view: some View, in style: UIUserInterfaceStyle) async throws -> CGFloat {
        let window = try Pixels.window(showing: view, in: style)
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(300))
        return try await redRows(in: window) { $0 >= height - 1 }
    }

    /// How many rows of points show the red of the content at full strength, once `isExpected` holds or after 5 seconds
    private static func redRows(in window: UIWindow, until isExpected: (CGFloat) -> Bool) async throws -> CGFloat {
        var rows: CGFloat = 0
        for _ in 0..<100 {
            let pixels = try Pixels(of: window)
            let red = pixels.count { red, green, blue in red > 0.95 && green < 0.2 && blue < 0.2 }
            rows = CGFloat(red) / CGFloat(pixels.width)
            if isExpected(rows) { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        return rows
    }

    private static func scrollView(in view: UIView) -> UIScrollView? {
        if let scroll = view as? UIScrollView { return scroll }
        return view.subviews.lazy.compactMap { scrollView(in: $0) }.first
    }
}
#endif
