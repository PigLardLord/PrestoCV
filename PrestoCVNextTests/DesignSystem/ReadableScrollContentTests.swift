#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

@MainActor
@Suite("readableScrollContent: the rows of a form follow the width of its window")
struct ReadableScrollContentTests {
    @Test("A window made narrow and wide again has the right rows in the same layout")
    func rowsFollowTheWidth() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Form {
            ForEach(0..<5, id: \.self) { Text(verbatim: "Row \($0)") }
        }.formStyle(.grouped).readableScrollContent())
        window.showForTheTest()
        defer { window.isHidden = true }

        for width in [1032, 375, 1032, 375] as [CGFloat] {
            window.frame = CGRect(x: 0, y: 0, width: width, height: 700)
            window.layoutIfNeeded()

            let rows = try #require(Self.form(under: window)).visibleCells.map(\.frame)
            #expect(!rows.isEmpty)
            if width == 1032 {
                #expect(rows.allSatisfy { $0.minX == 236 && $0.width == 560 }, "\(rows)")
            } else {
                // The system's own margins, 16 or 20 points
                #expect(rows.allSatisfy { $0.minX <= 20 && $0.width >= 335 }, "\(rows)")
            }
        }
    }

    private static func form(under view: UIView) -> UICollectionView? {
        if let form = view as? UICollectionView { return form }
        return view.subviews.lazy.compactMap { form(under: $0) }.first
    }
}
#endif
