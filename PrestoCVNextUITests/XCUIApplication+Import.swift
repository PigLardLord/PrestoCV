import UIKit
import XCTest

/// The import screen as a person uses it: the box for the CV's text, the system's paste button, which shows only while
/// the clipboard holds a text or a PDF, Import in the bar, and the drags that bring each part into reach where the
/// screen is short of room.
extension XCUIApplication {
    /// The box for the CV's text.
    var importBox: XCUIElement {
        textViews["import.text"]
    }

    /// The system's paste button, which keeps the identifier the app gives it and shows the system's label.
    var importPaste: XCUIElement {
        buttons["import.paste"]
    }

    /// Import, in the bar.
    var importButton: XCUIElement {
        buttons["import.button"]
    }

    /// Has the app put the text on the system's clipboard as its own copy once it shows (a launch argument of a Debug
    /// build), for `pasteInImport`. A paste of another app's copy brings the system's notice of it over the bar for a
    /// few seconds, and the notice takes a tap meant for Import.
    @MainActor
    func copiesAtLaunch(_ text: String) {
        launchArguments += ["-PrestoCVNextPasteboard", Data(text.utf8).base64EncodedString()]
    }

    /// Pastes with the paste button the text the app copied at launch (`copiesAtLaunch`), and waits for it in the box.
    @MainActor
    func pasteInImport(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let paste = importPaste
        XCTAssertTrue(paste.waitForExistence(timeout: 30), "The clipboard offers Paste", file: file, line: line)
        scrollImport(until: paste, named: "Paste", file: file, line: line)
        paste.tap()
        let pasted = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value BEGINSWITH %@", String(text.prefix(20))), object: importBox)
        XCTAssertEqual(XCTWaiter().wait(for: [pasted], timeout: 30), .completed, "The text is pasted in the box",
                       file: file, line: line)
    }

    /// Leaves for the home screen and comes back, as a person does to copy in another app: the import asks the
    /// clipboard again once it is active. A copy the test makes while the import shows is another app's, and the app
    /// hears of no such change while it stays in front.
    @MainActor
    func comeBackToImport(file: StaticString = #filePath, line: UInt = #line) {
        XCUIDevice.shared.press(.home)
        activate()
        XCTAssertTrue(importButton.waitForExistence(timeout: 30), "The import is back", file: file, line: line)
    }

    /// Drags the import by its margin, left of the rows (the box takes a drag that starts on it), to show what is below
    /// or what is above. The rows' edge is read from a row on the screen: the PDF's row spans the column, and the box
    /// lies inside its row, whose own margin takes the drag; the box's frame is null once it is scrolled away above
    /// (XCUITest clips a text view's frame to the screen), and a form keeps no row far from the screen. The scroll's
    /// frame is no guide, since it lies under the sidebar on an iPad and under the side's safe area on an iPhone on its
    /// side.
    @MainActor
    func dragImport(showingBelow below: Bool) {
        let window = windows.firstMatch
        let margin = importRowsEdge - 8
        let origin = window.coordinate(withNormalizedOffset: .zero)
        let low = origin.withOffset(CGVector(dx: margin, dy: window.frame.height * 0.7))
        let high = origin.withOffset(CGVector(dx: margin, dy: window.frame.height * 0.35))
        (below ? low : high).press(forDuration: 0.05, thenDragTo: below ? high : low, withVelocity: .slow,
                                   thenHoldForDuration: 0.2)
    }

    /// The leading edge of the first row on the screen, or else of the bar's content: the import's column.
    @MainActor
    private var importRowsEdge: CGFloat {
        for row in [buttons["import.pdf.button"], importBox] where row.exists {
            let frame = row.frame
            if !frame.isNull, !frame.isEmpty, !frame.isInfinite { return frame.minX }
        }
        return navigationBars.containing(.button, identifier: "import.button").firstMatch.frame.minX + 24
    }

    /// Scrolls the import in steps until the element can be tapped.
    @MainActor
    func scrollImport(until element: XCUIElement, named name: String, file: StaticString = #filePath,
                      line: UInt = #line) {
        var drags = 0
        while drags < 12, !element.canBeTapped(in: self) {
            dragImport(showingBelow: element.place(in: self) != .above)
            drags += 1
        }
        XCTAssertTrue(element.canBeTapped(in: self), "\(name) comes into view", file: file, line: line)
    }
}
