import SwiftUI
import Testing
@testable import PrestoCV

/// Where the save status of the open CV stands (#696): the bar holds a brief status under the CV's name, below the
/// accessibility text sizes; at those sizes, and for a status that explains a problem, the form shows it. The bar and
/// the form follow the same rule, so the words show in one place at a time.
@Suite("Save status title: in the bar or in the form, never both")
struct SaveStatusTitleTests {

    @Test("A brief status stands in the bar below the accessibility text sizes, and in the form at them",
          arguments: DynamicTypeSize.allCases)
    func briefStatus(_ textSize: DynamicTypeSize) {
        #expect(SaveStatusTitle.barHoldsTheStatus(isBrief: true, textSize: textSize) == !textSize.isAccessibilitySize)
    }

    @Test("A status that explains a problem stands in the form at every text size", arguments: DynamicTypeSize.allCases)
    func explainedStatus(_ textSize: DynamicTypeSize) {
        #expect(!SaveStatusTitle.barHoldsTheStatus(isBrief: false, textSize: textSize))
    }
}
