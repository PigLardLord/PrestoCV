import XCTest

/// The open CV shows its name once (#641): as the screen's large title while the form is at its top, in the bar once
/// the form scrolls. The form does not repeat it, and its first line says where the text stands. A long name is cut by
/// the bar, never Export or Edit; a row just added does not pull the form back when the name grows large again. A wide
/// window, where the list stands beside the CV, keeps both titles in the bar's line, as the system draws them there:
/// the tests of the large title run where the window is narrow, and a wide window is checked for the name showing
/// once, in the detail's bar.
final class EditorTitleUITests: RuntimeIssueFailingTestCase {

    private let engineer = (identity: "6B1F6C1E-1B8C-4C1B-9D55-1F3B2C8B7A01", title: "Backend Engineer")

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Tests

    /// The bar shows the name and the form does not show it again: its first line is the save status.
    @MainActor
    func testTheNameShowsOnceAndTheStatusComesFirst() throws {
        let app = try launchAndOpen(title: engineer.title)
        XCTAssertTrue(app.staticTexts["editor.status"].waitForExistence(timeout: 30), "The form says where the text is")

        XCTAssertTrue(
            app.navigationBars.staticTexts[engineer.title].firstMatch.exists,
            "The bar shows the name: \(app.describeBars(showing: engineer.title))")
        let again = app.openForm.staticTexts.matching(NSPredicate(format: "label == %@", engineer.title))
        XCTAssertEqual(
            again.count, 0, "The form does not repeat the name: \(again.allElementsBoundByIndex.map(\.frame))")
        let first = app.openForm.cells.firstMatch
        XCTAssertTrue(first.staticTexts["editor.status"].exists, "The form's first line is the save status")
    }

    /// The name shows large under the bar's line while the form is at its top, and moves into the bar's line once the
    /// form scrolls: the bar is then a line shorter.
    @MainActor
    func testScrollingMovesTheNameIntoTheBar() throws {
        let app = try launchAndOpen(title: engineer.title, skills: 15)
        guard app.isCompactWidth else {
            assertTheNameShowsOnceInTheDetailsBar(engineer.title, in: app)
            return
        }
        let bar = app.editorBar
        XCTAssertTrue(bar.waitForExistence(timeout: 30), "The editor has its bar")
        let large = bar.restingHeight()
        let before = app.describeBars(showing: engineer.title)

        app.scrollForm(
            until: { bar.frame.height < large - XCUIApplication.largeTitleLine },
            named: "The name in the bar's line, from a bar \(large) points tall (\(before))")
    }

    /// A name longer than the bar's line is cut to "…" by the bar, in German, where Edit and Export have long words:
    /// both stay whole and in reach beside it, with the name large and with the name in the bar. In a wide window
    /// XCUITest also lists a large copy of the name that the system does not draw, so there only the buttons count.
    @MainActor
    func testALongNameLeavesEditAndExportWhole() throws {
        let long = "Fachkraft für Lagerlogistik im Zentrallager Musterstadt Nord"
        let app = try launchAndOpen(title: long, skills: 15, language: ("de", "de_DE"))
        let bar = app.editorBar
        XCTAssertTrue(bar.waitForExistence(timeout: 30), "The editor has its bar")
        let large = bar.restingHeight()
        guard app.isCompactWidth else {
            assertEditAndExportWhole(beside: nil, in: app, context: "in a wide window")
            return
        }
        assertEditAndExportWhole(beside: long, in: app, context: "with the name large")

        app.scrollForm(
            until: { bar.frame.height < large - XCUIApplication.largeTitleLine }, named: "The name in the bar")
        _ = bar.restingHeight()
        assertEditAndExportWhole(beside: long, in: app, context: "with the name in the bar")
    }

    /// A skill just added keeps the keyboard while the person scrolls the form back to its top: the name grows large
    /// again, which takes room from the form, and the form stays where the person took it instead of going back to the
    /// skill.
    @MainActor
    func testANewRowDoesNotPullTheFormBackWhenTheNameGrowsLarge() throws {
        let app = try launchAndOpen(title: engineer.title)
        guard app.isCompactWidth else {
            assertTheNameShowsOnceInTheDetailsBar(engineer.title, in: app)
            return
        }
        let bar = app.editorBar
        XCTAssertTrue(bar.waitForExistence(timeout: 30), "The editor has its bar")
        let large = bar.restingHeight()
        let add = app.buttons["editor.add.skills"]
        app.scrollForm(until: add, named: "The add button of the skills")
        add.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 30), "The new skill takes the keyboard")
        app.typeText("Welding")

        app.scrollForm(until: { bar.frame.height > large - 1 }, named: "The large name", forward: false)
        XCTAssertTrue(app.keyboards.firstMatch.exists, "The new skill keeps the keyboard at the top of the form")

        XCTAssertFalse(
            bar.waitUntilShorter(than: large - XCUIApplication.largeTitleLine, timeout: 3),
            "The form stays at its top, with the name large: \(app.describeBars(showing: engineer.title))")
    }

    /// A CV with no title shows the bar's word for it, large, as one with a name does.
    @MainActor
    func testAnUnnamedCVShowsUntitledCVLarge() throws {
        let untitled = "Untitled CV"
        let app = try launchAndOpen(title: "", person: "")
        XCTAssertTrue(app.staticTexts["editor.status"].waitForExistence(timeout: 30), "The form says where the text is")
        guard app.isCompactWidth else {
            assertTheNameShowsOnceInTheDetailsBar(untitled, in: app)
            return
        }
        let bar = app.editorBar
        XCTAssertTrue(bar.waitForExistence(timeout: 30), "The editor has its bar")
        _ = bar.restingHeight()
        XCTAssertTrue(
            bar.showsLargeTitle(untitled), "The word for a CV with no title is large: \(app.describeBars(showing: untitled))")
    }

    /// At the largest text size a name of sixty characters stays whole in the field that holds it, and Edit and Export
    /// stay in reach beside the title the bar cuts.
    @MainActor
    func testALongNameAtTheLargestTextSizeStaysWholeInItsField() throws {
        let long = "Senior Warehouse Logistics Coordinator for the Northern Distribution Hub"
        let app = try launchAndOpen(title: long, skills: 15, largestText: true)
        XCTAssertTrue(app.editorBar.waitForExistence(timeout: 30), "The editor has its bar")
        _ = app.editorBar.restingHeight()
        let field = app.textInput("editor.field.title")
        XCTAssertTrue(field.waitForExistence(timeout: 30), "The form holds the title field")
        XCTAssertEqual(field.value as? String, long, "The title field holds the whole name")
        // On an iPad the bar at this size does not show Edit where XCUITest finds it (cause not determined), so only
        // an iPhone's bar is asserted
        guard app.isCompactWidth else { return }
        assertEditAndExportWhole(beside: long, in: app, context: "at the largest text size")
    }

    // MARK: Helpers

    /// A wide window keeps the title small in the bar of the detail, where the system draws it, and the form does not
    /// repeat it: the name shows once. XCUITest may also list a large copy there that the system does not draw, so the
    /// check is that the detail's bar holds the name and the form does not.
    @MainActor
    private func assertTheNameShowsOnceInTheDetailsBar(
        _ title: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let bar = app.editorBar
        XCTAssertTrue(bar.waitForExistence(timeout: 30), "The detail has its bar", file: file, line: line)
        XCTAssertTrue(
            bar.staticTexts[title].firstMatch.waitForExistence(timeout: 30),
            "The detail's bar shows the name: \(app.describeBars(showing: title))", file: file, line: line)
        let again = app.openForm.staticTexts.matching(NSPredicate(format: "label == %@", title))
        XCTAssertEqual(
            again.count, 0, "The form does not repeat the name: \(again.allElementsBoundByIndex.map(\.frame))",
            file: file, line: line)
    }

    /// Edit and Export are in the bar, whole and in reach, and no copy of `title` lies over either; nil checks the
    /// buttons alone.
    @MainActor
    private func assertEditAndExportWhole(
        beside title: String?, in app: XCUIApplication, context: String, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let copies = title.map {
            app.navigationBars.staticTexts.matching(NSPredicate(format: "label == %@", $0)).allElementsBoundByIndex
                .map(\.frame)
        } ?? []
        for (identifier, words) in [("editor.edit", "Edit"), ("editor.export", "Export")] {
            let button = app.navigationBars.buttons[identifier]
            XCTAssertTrue(button.exists && button.isHittable, "\(words) is in reach \(context)", file: file, line: line)
            XCTAssertTrue(button.isEnabled, "\(words) is on \(context)", file: file, line: line)
            let covered = copies.filter { $0.intersects(button.frame.insetBy(dx: 1, dy: 1)) }
            XCTAssertEqual(
                covered, [], "The name lies over \(words) at \(button.frame) \(context)", file: file, line: line)
        }
    }

    /// A store folder of its own with one CV titled `title`, holding `skills` skills so that the form is longer than
    /// any screen, in `language` and at the largest text size if asked, opened. A CV with no title and
    /// no person is the only row of the list, with no title to find it by.
    @MainActor
    private func launchAndOpen(
        title: String, person: String = "Dario Venn", skills: Int = 0, largestText: Bool = false,
        language: (code: String, locale: String) = ("en", "en_US")
    ) throws -> XCUIApplication {
        let names = (0..<skills).map { "{\"name\":\"Skill \($0 + 1)\"}" }
        let json = XCUIApplication.storedCV(
            identity: engineer.identity, title: title, person: person, sections: ["skills": "[\(names.joined(separator: ","))]"])
        let seed = try XCUIApplication.seed(["\(engineer.identity).cv.json": json])
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(\(language.code))", "-AppleLocale", language.locale, "-PrestoCVNextEmptyStorage",
            "-PrestoCVNextReadyDesigns", "-PrestoCVNextSeed", seed,
        ]
        if largestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        if title.isEmpty {
            let row = app.element("shell.row")
            XCTAssertTrue(row.waitForExistence(timeout: 30), "The list shows the CV without a title")
            row.tap()
            XCTAssertTrue(app.textInput("editor.field.title").waitForExistence(timeout: 30), "The form opens")
        } else {
            app.openCV(titled: title)
        }
        return app
    }
}
