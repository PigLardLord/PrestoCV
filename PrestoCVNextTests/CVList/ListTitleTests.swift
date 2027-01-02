#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import SwiftUI
import Testing
import UIKit

/// The title over the list beside the editor, between the gear and "+": the bar cuts one that needs more room to "…",
/// as it did "Os meus currí…" (#1018).
@MainActor
@Suite("The title of the list beside the editor")
struct ListTitleTests {

    /// An iPad Pro 13-inch in portrait, the one of the store pictures
    private static let pad = ScreenShape(width: 1032, height: 1376, widthClass: .regular)

    @Test(
        "The title is whole in every language",
        .enabled("An iPhone has no list beside the editor") { await ListDevice.current == .pad },
        arguments: [
            ("en", "My CVs"), ("es", "Mis CV"), ("fr", "Mes CV"), ("de", "Lebensläufe"), ("it", "I miei CV"),
            ("pt", "Meus currículos"), ("es-ES", "Mis CV"), ("pt-PT", "Currículos"),
        ])
    func whole(tag: String, title: String) async throws {
        try await ShellInProcess.show([.foreman], in: Self.pad, locale: Locale(identifier: tag)) { app in
            try await app.waitForList(["Site Foreman"])
            try await app.screen.wait("The bar reads \(title)") { Self.label(of: title, in: app.screen) != nil }
            let label = try #require(Self.label(of: title, in: app.screen))
            let needed = label.intrinsicContentSize.width
            #expect(label.bounds.width + 1 >= needed, "\(title) has \(label.bounds.width) of \(needed) points")
        }
    }

    /// The label the bar draws `title` in, nil while it shows none.
    private static func label(of title: String, in screen: ScreenInProcess) -> UILabel? {
        bars(under: screen.window).flatMap { labels(under: $0) }.first { $0.text == title && $0.bounds.width > 0 }
    }

    private static func bars(under view: UIView) -> [UINavigationBar] {
        (view as? UINavigationBar).map { [$0] } ?? view.subviews.flatMap(bars)
    }

    private static func labels(under view: UIView) -> [UILabel] {
        guard !view.isHidden, view.alpha > 0 else { return [] }
        return (view as? UILabel).map { [$0] } ?? view.subviews.flatMap(labels)
    }
}
#endif
