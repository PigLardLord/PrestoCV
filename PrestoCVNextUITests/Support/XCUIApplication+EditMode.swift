import XCTest

/// Edit mode of the CV's form, as XCUITest shows it: the menu of the bar turns it on (Reorder), and Done turns it off.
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

    /// The handles that move a row in Edit mode: buttons read "Reorder <row>". The menu's own Reorder, while the menu
    /// is open, reads the word alone.
    var reorderHandles: XCUIElementQuery {
        buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Reorder "))
    }

    /// The "…" of the editor's bar, which opens its menu (#696).
    var moreActions: XCUIElement {
        buttons["editor.more"]
    }

    /// The system's Done of edit mode in the editor's bar, shown while edit mode is on.
    var editModeDone: XCUIElement {
        buttons["editor.edit"]
    }

    /// Opens the menu of the editor's bar and returns its item that reads `words`, once it shows.
    @MainActor
    func moreActionsItem(_ words: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        XCTAssertTrue(moreActions.waitForExistence(timeout: 30), "The bar has More actions", file: file, line: line)
        moreActions.tap()
        let item = buttons.matching(NSPredicate(format: "label == %@", words)).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 30), "The menu offers \(words)", file: file, line: line)
        return item
    }

    /// Closes the menu of the bar that shows `item` with a tap outside it, and asserts that it closed: in the form's
    /// margin beside its cards, halfway down the room between the menu and the keyboard or the window's bottom. The
    /// menu drops from the bar over the bar's title on an iPhone, where a tap on the title chose Rename; the margin
    /// takes no tap, should the tap reach it. The menu is taken to reach 150 points below the item, two items' height.
    @MainActor
    func closeMenu(showing item: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let window = windows.firstMatch.frame
        let card = openForm.cells.firstMatch.frame
        let x = card.isEmpty ? window.minX + 6 : max(window.minX + 2, card.minX - 6)
        let keyboard = keyboards.firstMatch
        let bottom = keyboard.exists ? keyboard.frame.minY : window.maxY
        let menuBottom = min(item.frame.maxY + 150, bottom - 44)
        coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: (menuBottom + bottom) / 2)).tap()
        XCTAssertTrue(item.waitForNonExistence(timeout: 30), "The menu closes", file: file, line: line)
    }

    /// Turns the rows' edit mode on with the menu's Reorder, and returns the bar's Done, which turns it off.
    @MainActor
    @discardableResult
    func startReordering(file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let reorder = moreActionsItem("Reorder", file: file, line: line)
        XCTAssertTrue(reorder.isEnabled, "A row turns Reorder on", file: file, line: line)
        reorder.tap()
        XCTAssertTrue(editModeDone.waitForExistence(timeout: 30), "Edit mode shows Done", file: file, line: line)
        return editModeDone
    }
}

extension XCUIElement {
    /// Taps the Add chip of a section of chips (#697) where the chip is drawn, at its start. A form row that holds only
    /// that chip reads as one button as wide as the row, and a tap at the row's middle, where no chip is, adds nothing; a
    /// containing element around the chips made the chip no target for a tap at all.
    @MainActor
    func tapAddChip() {
        coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 44, dy: 0)).tap()
    }
}
