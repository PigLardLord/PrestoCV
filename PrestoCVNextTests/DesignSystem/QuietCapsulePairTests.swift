#if os(iOS)
import SwiftUI
import Testing
@testable import PrestoCV

@Suite("QuietCapsulePair: two quiet buttons side by side while both titles fit, else one under the other")
@MainActor
struct QuietCapsulePairTests {
    @Test("Up to the default size the buttons are side by side, each with the room for its own words",
          arguments: DynamicTypeSize.allCases.filter { $0 <= .large })
    func upToTheDefaultSize(textSize: DynamicTypeSize) {
        #expect(QuietCapsuleArrangement.toTry(at: textSize)
                == [QuietCapsuleArrangement(isSideBySide: true, words: .asTheyFit)])
    }

    @Test("At the larger regular sizes one line each comes first, then a column with symbols, then one without",
          arguments: DynamicTypeSize.allCases.filter { $0 > .large && !$0.isAccessibilitySize })
    func atTheLargerRegularSizes(textSize: DynamicTypeSize) {
        #expect(QuietCapsuleArrangement.toTry(at: textSize) == [
            QuietCapsuleArrangement(isSideBySide: true, words: .symbolAndOneLine),
            QuietCapsuleArrangement(isSideBySide: false, words: .symbolAndWords),
            QuietCapsuleArrangement(isSideBySide: false, words: .wordsAlone),
        ])
    }

    @Test("At the accessibility sizes the buttons are always one under the other",
          arguments: DynamicTypeSize.allCases.filter(\.isAccessibilitySize))
    func atTheAccessibilitySizes(textSize: DynamicTypeSize) {
        #expect(QuietCapsuleArrangement.toTry(at: textSize)
                == [QuietCapsuleArrangement(isSideBySide: false, words: .asTheyFit)])
    }

    /// The width of a column decides, not that of the two together: the short title leaves its room unused.
    @Test("Two short titles share a line; a long one beside a short one does not, though the two would fit on it")
    func theWiderTitleDecides() throws {
        let short = pair("OK", "OK")
        let uneven = pair("Exporter en PDF", "OK")
        let one = try laidOutSize(of: button("OK"), at: .xxxLarge, width: 311).height

        #expect(try laidOutSize(of: short, at: .xxxLarge, width: 311).height == one)
        #expect(try laidOutSize(of: uneven, at: .xxxLarge, width: 311).height == 2 * one + Spacing.small)
    }

    private func pair(_ first: String, _ second: String) -> some View {
        QuietCapsulePair {
            button(first)
            button(second)
        }
    }

    private func button(_ words: String) -> QuietCapsuleButton {
        let title = LocalizedStringResource(stringLiteral: words)
        return QuietCapsuleButton(title, symbol: .export, label: title) {}
    }
}
#endif
