import XCTest

/// The title of the open CV's screen, as XCUITest shows it. A large title takes a line of its own under the bar's line,
/// which makes the bar taller; once the form scrolls, the title moves into the bar's line and the bar is a line
/// shorter. While it moves, the bar may hold the title twice, large and small.
extension XCUIApplication {
    /// How much shorter the bar is at least once its large title has moved into the bar's line. The large title's line
    /// is some 52 points; the bar's own line stays.
    static let largeTitleLine: CGFloat = 30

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

extension XCUIElement {
    /// Whether this bar draws `title` large: on a line of its own, under the line that holds the bar's buttons.
    @MainActor
    func showsLargeTitle(_ title: String) -> Bool {
        let export = buttons["editor.export"]
        guard exists, export.exists else { return false }
        let line = export.frame.maxY
        return staticTexts.matching(NSPredicate(format: "label == %@", title)).allElementsBoundByIndex
            .contains { $0.frame.minY >= line - 1 }
    }

    /// The element's height once it has come to rest: the same on two reads a tenth of a second apart, within thirty
    /// seconds. A bar grows as a screen with a large title slides in.
    @MainActor
    func restingHeight() -> CGFloat {
        var last = -1.0
        let deadline = Date.now.addingTimeInterval(30)
        repeat {
            let height = exists ? frame.height : -1
            if height > 0, height == last { return height }
            last = height
            _ = XCTWaiter.wait(for: [XCTestExpectation(description: "A tenth of a second")], timeout: 0.1)
        } while Date.now < deadline
        return last
    }

    /// Whether the element's height drops under `height` within `timeout` seconds.
    @MainActor
    func waitUntilShorter(than height: CGFloat, timeout: TimeInterval = 30) -> Bool {
        let shorter = NSPredicate { element, _ in
            guard let element = element as? XCUIElement, element.exists else { return false }
            return element.frame.height < height
        }
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: shorter, object: self)], timeout: timeout)
            == .completed
    }
}
