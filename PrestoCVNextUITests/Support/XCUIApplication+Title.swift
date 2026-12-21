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
}
