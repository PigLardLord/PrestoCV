import XCTest

/// The title of the open CV's screen, as XCUITest shows it: the CV's name in the middle of the editor's bar, over its
/// save status where the bar holds it (#696).
extension XCUIApplication {
    /// The editor's bar: the one that holds Export, also where the list's bar stands beside it.
    var editorBar: XCUIElement {
        navigationBars.containing(.button, identifier: "editor.export").firstMatch
    }

    /// The bars, and where each draws `title`, in words for a failure.
    @MainActor
    func describeBars(showing title: String) -> String {
        navigationBars.allElementsBoundByIndex.map { bar in
            let copies = bar.staticTexts.matching(NSPredicate(format: "label == %@", title)).allElementsBoundByIndex
            return "bar \(bar.identifier) \(bar.frame), \(title) at \(copies.map(\.frame))"
        }.joined(separator: "; ")
    }

    /// The editor offers to preview and export once, in its bar, and leaves no bar below the form: the form reaches the
    /// bottom of the screen, save the strip of the home indicator, which is narrower than any button.
    @MainActor
    func assertOneExportControlInTheNavigationBar(
        context: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(
            navigationBars.buttons["editor.export"].waitForExistence(timeout: 10),
            "The bar offers to preview and export \(context)", file: file, line: line)
        XCTAssertEqual(
            buttons.matching(identifier: "editor.export").count, 1,
            "The editor offers to preview and export only once \(context)", file: file, line: line)
        let form = openForm
        XCTAssertTrue(form.exists, "The editor shows its form \(context)", file: file, line: line)
        XCTAssertGreaterThan(
            form.frame.maxY, windows.firstMatch.frame.maxY - 44, "Nothing sits below the form \(context)",
            file: file, line: line)
    }
}
