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

    @Test("A short block keeps two thirds of its height clear of the fade")
    func aShortBlockStaysReadable() async throws {
        let whole = try await Self.settledRedRows(of: Self.block(60, contentHeight: 300), in: .light)
        #expect(whole >= 39 && whole < 50, "\(whole) rows of 60 are whole")
    }

    @Test("Under a bar, as in the editor, content a little too tall shows the edge, and content that fits does not",
          arguments: [(120.0, true), (100.0, false)])
    func underABar(contentHeight: Double, isCut: Bool) async throws {
        let plain = try await Self.settledRedRows(
            of: Self.underTheBar(contentHeight: contentHeight, hasEdge: false), in: .light
        )
        let edged = try await Self.settledRedRows(
            of: Self.underTheBar(contentHeight: contentHeight, hasEdge: true), in: .light
        )
        #expect(plain > 90, "The block shows under the bar: \(plain) of 100")
        #expect(isCut ? edged < plain - 5 : edged == plain,
                "\(contentHeight) in 100: \(edged) rows with the edge, \(plain) without")
    }

    @Test("Under a bar, content scrolled to its end shows whole, but for the line")
    func theEndUnderABar() async throws {
        let plain = try await Self.settledRedRows(
            of: Self.underTheBar(contentHeight: 300, hasEdge: false), in: .light, atTheEnd: true
        )
        let edged = try await Self.settledRedRows(
            of: Self.underTheBar(contentHeight: 300, hasEdge: true), in: .light, atTheEnd: true
        )
        #expect(plain > 90, "The block shows under the bar: \(plain) of 100")
        #expect(edged >= plain - 2 && edged < plain, "\(edged) rows with the edge, \(plain) without")
    }

    // MARK: Helpers

    /// A block of 100 points right under a navigation bar, as the notice in the editor.
    private static func underTheBar(contentHeight: CGFloat, hasEdge: Bool) -> some View {
        NavigationStack {
            VStack(spacing: 0) {
                scroll(100, contentHeight: contentHeight, hasEdge: hasEdge)
                Color.groupedBackground
            }
            .navigationTitle(Text(verbatim: "CV"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    /// A block of `height` points with a red content.
    @ViewBuilder
    private static func scroll(_ height: CGFloat, contentHeight: CGFloat, hasEdge: Bool) -> some View {
        let scroll = ScrollView {
            Rectangle().fill(Color(red: 1, green: 0, blue: 0)).frame(height: contentHeight)
        }
        .frame(height: height)
        if hasEdge { scroll.cutShortEdge() } else { scroll }
    }

    /// The block at the bottom of the window, clear of the status bar, which would push its content down.
    private static func block(
        _ height: CGFloat = height, contentHeight: CGFloat, hasEdge: Bool = true
    ) -> some View {
        scroll(height, contentHeight: contentHeight, hasEdge: hasEdge)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .background(Color.groupedBackground)
            .ignoresSafeArea()
    }

    /// The red rows of a view, at rest or scrolled to its end, once it had the time to show an edge, if there were one.
    private static func settledRedRows(
        of view: some View, in style: UIUserInterfaceStyle, atTheEnd: Bool = false
    ) async throws -> CGFloat {
        let window = try Pixels.window(showing: view, in: style)
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(500))
        if atTheEnd {
            let scroll = try #require(scrollView(in: window))
            scroll.contentOffset.y = scroll.contentSize.height + scroll.adjustedContentInset.bottom
                - scroll.bounds.height
            try await Task.sleep(for: .milliseconds(500))
        }
        return try await redRows(in: window) { _ in true }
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
