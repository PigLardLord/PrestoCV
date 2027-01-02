#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

/// A phrase that a tap copies keeps its height when its small line says that it is the one copied, so that the page
/// does not move under the finger (#1070), and at the largest text it takes the whole width.
@MainActor
@Suite("A row that copies its phrase")
struct CopyRowTests {
    @Test(
        "The row is as tall once its phrase is copied, and a tap target tall with one word",
        arguments: ["Cucio.", CopyRowTests.phrase])
    func height(words: String) throws {
        let before = try size(words, isCopied: false, .large), after = try size(words, isCopied: true, .large)
        #expect(before.height == after.height && before.height >= TapTarget.minimumHeight)
    }

    @Test("The row fills the width at every text size", arguments: [DynamicTypeSize.large, .accessibility5])
    func width(textSize: DynamicTypeSize) throws {
        let short = try size("Cucio.", isCopied: false, textSize)
        let long = try size(Self.phrase, isCopied: true, textSize)
        #expect(short.width == long.width)
    }

    private nonisolated static let phrase =
        "Preparo gli ordini con il lettore di codici a barre e controllo ogni consegna."

    private func size(_ words: String, isCopied: Bool, _ textSize: DynamicTypeSize) throws -> CGSize {
        let measured = Measured()
        let list = List {
            CopyRow(
                verbatim: words, copy: "import.review.copy", copied: "readyLines.examples.copied.description",
                isCopied: isCopied, hint: "readyLines.examples.hint", actionIdentifier: "a") {}
                .onGeometryChange(for: CGSize.self) { $0.size } action: { measured.size = $0 }
        }
        _ = try Pixels(of: list.dynamicTypeSize(textSize), in: .light)
        return try #require(measured.size, "The row is drawn")
    }

    private final class Measured {
        var size: CGSize?
    }
}
#endif
