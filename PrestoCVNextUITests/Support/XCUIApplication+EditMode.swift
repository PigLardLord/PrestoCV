import XCTest

/// Edit mode of the CV's form, as XCUITest shows it.
extension XCUIApplication {

    /// The red minus that Edit mode puts at the start of the row holding the element `identifier`: a field of the
    /// row, or the row that opens a page. With `text`, only the row where that element's value or label holds it.
    /// XCUITest shows the minus as an image of the row's cell, `minus.circle.fill`, not as a button. A tap on it opens
    /// the row to its Delete, as a swipe does.
    @MainActor
    func deleteControl(ofRow identifier: String, holding text: String? = nil) -> XCUIElement {
        let row = text.map {
            NSPredicate(format: "identifier == %@ AND (value == %@ OR label CONTAINS %@)", identifier, $0, $0)
        } ?? NSPredicate(format: "identifier == %@", identifier)
        return cells.containing(row).images.matching(identifier: "minus.circle.fill").firstMatch
    }

    /// The handles that move a row in Edit mode: buttons read "Reorder <row>".
    var reorderHandles: XCUIElementQuery {
        buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Reorder"))
    }
}
