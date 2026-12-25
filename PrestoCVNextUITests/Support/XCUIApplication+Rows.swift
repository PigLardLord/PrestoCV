import XCTest

/// The one CV the row tests open.
enum RowsCV {
    static let identity = "8D3A8E3A-3DAE-4E3D-9F77-3B5D4EAD9C03"
    static let title = "Site Foreman"
}

/// The rows of the open CV's sections: a CV opened on them, a row added, a field's cursor and the keyboard.
extension XCUIApplication {

    /// A store folder of its own with one CV holding `sections` (`XCUIApplication.storedCV`), in English, opened.
    /// `autosavePause`, in whole seconds, replaces the pause after typing before the text is stored.
    @MainActor
    static func openRows(
        holding sections: [String: String] = [:], largestText: Bool = false, autosavePause: String? = nil
    ) throws -> XCUIApplication {
        let cv = XCUIApplication.storedCV(identity: RowsCV.identity, title: RowsCV.title, sections: sections)
        let pause = autosavePause.map { ["-PrestoCVNextAutosavePause", $0] } ?? []
        let app = try XCUIApplication.seeded(
            [(RowsCV.identity, cv)], largestText: largestText, startsInFirst: true, arguments: pause)
        app.launch()
        app.waitForForm(of: RowsCV.title)
        return app
    }

    /// Adds a row to the section from the CV's form, leaving the page of a row first where one is open, and waits for
    /// the keyboard of its first field. On a narrow screen the new row's page opens. `pastTheWords` taps the far end of
    /// the add row.
    @MainActor
    func addRow(to section: String, pastTheWords: Bool = false) {
        if entryPage.exists { leaveEntryPage() }
        let add = buttons["editor.add.\(section)"]
        scrollForm(until: add, named: "The add button of \(section)")
        if pastTheWords { tapPastTheWords(ofTheAddRow: section) } else { add.tap() }
        if opensOnAPage(section) {
            XCTAssertTrue(entryPage.waitForExistence(timeout: 30), "A new row of \(section) opens its page")
        }
        XCTAssertTrue(keyboards.firstMatch.waitForExistence(timeout: 30), "A new row of \(section) takes the keyboard")
    }

    /// The row that adds an entry is as wide as its words, after a green plus (#696; `TappableRowTests` measures its
    /// width): the form's row around it is at least as tall as the smallest tap target, and takes a tap at its far end,
    /// past the words.
    @MainActor
    private func tapPastTheWords(ofTheAddRow section: String) {
        let holdsTheAddRow = NSPredicate(format: "identifier == %@", "editor.add.\(section)")
        let row = openForm.cells.containing(holdsTheAddRow).firstMatch
        XCTAssertTrue(row.exists, "The add row stands in a row of the form")
        // A frame comes as a float: 44 points read 43.99…
        XCTAssertGreaterThan(row.frame.height, 43.99, "The add row is tall enough to tap: \(row.frame)")
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
    }

    /// Taps Done above the keyboard and waits for the keyboard to go.
    @MainActor
    func putKeyboardAway() {
        buttons["keyboard.done"].tap()
        XCTAssertTrue(keyboards.firstMatch.waitUntilGone(), "Done puts the keyboard away")
    }

    /// Taps Done in the sheet of the open chip and waits for the sheet to go.
    @MainActor
    func closeChip() {
        let done = buttons["editor.chip.done"]
        done.tap()
        XCTAssertTrue(done.waitUntilGone(), "Done closes the sheet of the chip")
    }

    /// The chip of the skill called `name`, or its row while the sections are being reordered.
    @MainActor
    func skill(_ name: String) -> XCUIElement {
        descendants(matching: .any).matching(identifier: "editor.chip.skill")
            .matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
    }

    /// Taps the field at the offset and checks that the tap puts the cursor in it, then puts the keyboard away.
    @MainActor
    func assertATap(at offset: CGVector, of field: XCUIElement, startsTyping place: String) {
        let frame = field.frame
        field.coordinate(withNormalizedOffset: offset).tap()
        let focused = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: field)
        XCTAssertEqual(XCTWaiter().wait(for: [focused], timeout: 10), .completed,
                       "A tap on \(place) (frame \(frame)) puts the cursor in it")
        putKeyboardAway()
    }
}
