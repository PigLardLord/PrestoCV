import UIKit
import XCTest

/// The titles the editor gives its bar are whole in German, where the words are long: the bar cuts a title that needs
/// more room than it has to "…". The editor of a new CV used to read "Neuer Leben…" (5-15c), and the bar's words are the shorter ones the released app used.
///
/// A cut title is drawn narrower than its text, so each check measures the text, in the font of the bar's title (#696:
/// small and semibold, over the save status), against the width the bar gives it, over the top of the form and once
/// the form has scrolled. VoiceOver reads the whole text either way, which is the text measured.
final class GermanTitlesUITests: RuntimeIssueFailingTestCase {

    /// `shell.bar.new` and `shell.bar.untitled` in `PrestoCVNext/Resources/Localizable.xcstrings`, in German: the bar's own
    /// words. The list keeps "Neuer Lebenslauf" and "Lebenslauf ohne Titel".
    private static let newCV = "Lebenslauf"
    private static let untitled = "Ohne Titel"

    private let nameless = "9D2C4B7E-5A1F-4E83-B6C0-2F7A8D9E1B34"

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 240
    }

    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
        try await super.tearDown()
    }

    // MARK: Tests

    /// A blank draft from the first run, at the normal text size: the title stands between Back and the bar's
    /// buttons. The first run it starts from offers its import in German: the app speaks the device's language, not one
    /// it fell back to and not the key.
    @MainActor
    func testTheTitleOfANewCVIsWhole() throws {
        let storage = ["-PrestoCVNextEmptyStorage"]
        let app = launchInGerman(arguments: storage)
        let blank = app.buttons["start.blank"]
        XCTAssertTrue(blank.waitForExistence(timeout: 30), "The first run offers a blank CV")
        XCTAssertEqual(
            app.buttons["start.import"].label,
            "Lebenslauf einfügen oder importieren, Aus einer PDF oder einem kopierten Text",
            "The first run speaks the device's language")
        blank.tap()

        assertTheTitleIsWhole(Self.newCV, in: app)
    }

    /// A stored CV with no name of its own, no name of its person and no role: the list and the editor call it by the
    /// words for a CV without a title.
    @MainActor
    func testTheTitleOfACVWithoutANameIsWhole() throws {
        let json = XCUIApplication.storedCV(identity: nameless, title: "", person: "")
        let storage = [
            "-PrestoCVNextEmptyStorage", "-PrestoCVNextSeed", try XCUIApplication.seed(["\(nameless).cv.json": json]),
        ]
        let app = launchInGerman(arguments: storage)
        let row = app.element("shell.row")
        XCTAssertTrue(row.waitForExistence(timeout: 30), "The list shows the CV without a name")
        row.tap()
        XCTAssertTrue(app.element("shell.detail.opened").waitForExistence(timeout: 30), "The editor of the CV opens")

        assertTheTitleIsWhole(Self.untitled, in: app)
    }

    // MARK: Helpers

    /// The title of the editor's bar at the normal text size: the subheadline, semibold (`Font.barTitle`).
    private static let titleFont = UIFont.systemFont(
        ofSize: UIFont.preferredFont(forTextStyle: .subheadline).pointSize, weight: .semibold)

    @MainActor
    private func launchInGerman(arguments: [String]) -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-PrestoCVNextReadyDesigns"] + arguments
        app.launch()
        return app
    }

    /// The title of the editor's bar is drawn as wide as its text needs, over the top of the form and once the form
    /// has scrolled: the bar that carries it is the one with Export, which on a wide screen tells it from
    /// the sidebar's bar beside it. An iPad turns on its side before the scroll: upright, its screen holds the whole
    /// form of a new CV, and nothing scrolls.
    @MainActor
    private func assertTheTitleIsWhole(_ text: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let bar = app.editorBar
        XCTAssertTrue(bar.waitForExistence(timeout: 30), "The editor has its bar", file: file, line: line)
        assertDrawnWhole(text, in: bar, context: "over the top of the form", file: file, line: line)

        if UIDevice.current.userInterfaceIdiom == .pad {
            XCTAssertTrue(app.turn(to: .landscapeLeft), "The app turns to landscape", file: file, line: line)
        }
        let first = app.editorCard
        let top = first.frame.minY
        app.scrollForm(
            until: { !first.exists || first.frame.minY < top - 40 }, named: "The scrolled form", file: file, line: line)
        assertDrawnWhole(text, in: bar, context: "once the form has scrolled", file: file, line: line)
    }

    /// The copies of the title the bar shows are as wide as the text needs in the bar's line. A copy that has moved out
    /// of the bar may stay in the tree, outside the bar's frame: it is not one the bar shows.
    @MainActor
    private func assertDrawnWhole(
        _ text: String, in bar: XCUIElement, context: String, file: StaticString, line: UInt
    ) {
        let titles = bar.staticTexts.matching(NSPredicate(format: "label == %@", text))
        XCTAssertTrue(
            titles.firstMatch.waitForExistence(timeout: 30), "The bar shows its title, \"\(text)\", \(context)",
            file: file, line: line)
        let shown = titles.allElementsBoundByIndex.map(\.frame)
            .filter { bar.frame.contains(CGPoint(x: $0.midX, y: $0.midY)) }
        let drawn = shown.map(\.width).max() ?? 0
        let needed = (text as NSString).size(withAttributes: [.font: Self.titleFont]).width
        XCTAssertGreaterThanOrEqual(
            drawn + 1, needed,
            "\"\(text)\" needs \(Int(needed.rounded())) points and is drawn in \(Int(drawn.rounded())) \(context): "
                + "it is cut to \"…\" (bar \(bar.frame), copies \(shown))",
            file: file, line: line)
    }
}
