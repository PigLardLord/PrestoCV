#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

/// The pill that copies a text shows its word beside its symbol in a row of a list, where the import's review has it
/// (#700): a `Label` there kept the symbol and gave the word no width, so the pill stood taller than wide.
@MainActor
@Suite("Copy pill")
struct CopyPillTests {
    @Test("The pill is a line with its word in it", arguments: [false, true], [DynamicTypeSize.large, .accessibility3])
    func wordBesideTheSymbol(isCopied: Bool, textSize: DynamicTypeSize) throws {
        let measured = Measured()
        let list = List {
            SideBySide(.textAndButton) {
                Text(verbatim: "Leeds\nHobbies: chess\nsailing\nFrench, fluent")
                    .frame(maxWidth: .infinity, alignment: .leading)
                CopyPill("import.review.copy", copied: "import.review.copied", isCopied: isCopied) {}
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { measured.size = $0 }
            }
        }
        _ = try Pixels(of: list.dynamicTypeSize(textSize), in: .light)

        let size = try #require(measured.size, "The pill is drawn")
        #expect(size.width > size.height * 1.5, "The pill is \(size)")
    }

    private final class Measured {
        var size: CGSize?
    }
}
#endif
