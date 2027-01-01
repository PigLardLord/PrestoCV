import UIKit
import XCTest

/// The import of a pasted CV: the first run and "+" lead to it, its title shows once, Paste shows only while the
/// clipboard holds something to paste, Import in the bar works with the keyboard up, a read can be cancelled, a problem
/// shows in an alert titled with it that keeps the text, and a good read opens the draft in the editor, which stores it
/// by itself. The texts come through the system's pasteboard and paste button: as the app's own copy where
/// Import is tapped next, since the system's notice of a paste from another app covers the bar for a few seconds, and
/// as another app's copy where Paste shows. What VoiceOver reads on the screen, in which order, and that digits alone
/// start no import, are in `ImportViewTests`.
final class ImportPasteUITests: RuntimeIssueFailingTestCase {
    private let identity = "4B1D2C3E-5F60-4718-89A0-B1C2D3E4F506"

    /// A short CV, as a person copies it from a document
    private let cv = """
        Ada Lovelace
        ada@example.com

        Experience
        Analyst, Example Engines, 2019 – 2024
        Wrote the first programs for the engine.
        """

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// The tests that run next start upright, also after a test that turned the device stopped on a failure.
    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
        try await super.tearDown()
    }

    // MARK: Launching

    /// Launches on an empty store, or on one stored CV, and opens the import from the first run, or from "+". A named
    /// `storage` keeps the store for a later launch.
    @MainActor
    private func openImport(storage: [String] = ["-PrestoCVNextEmptyStorage"], seeded: Bool = false,
                            holdingTheRead: Bool = false, largestText: Bool = false,
                            copying text: String? = nil) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += storage + [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextReadyDesigns",
        ]
        if let text {
            app.copiesAtLaunch(text)
        }
        if seeded {
            let cv = """
            {"schemaVersion":1,"id":"\(identity)","revision":1,
             "createdAt":"2026-01-01T00:00:00Z","updatedAt":"2026-01-02T00:00:00Z","title":"Site Electrician",
             "personal":{"fullName":"Tomas Verlaine","professionalTitle":"","location":"","summary":""},
             "experiences":[],"education":[],"skills":[],"languages":[],"certifications":[],"profiles":[],"interests":[]}
            """
            app.launchArguments += ["-PrestoCVNextSeed", try JSONEncoder().encode(["\(identity).cv.json": cv]).base64EncodedString()]
        }
        if holdingTheRead {
            app.launchArguments += ["-PrestoCVNextHoldImport"]
        }
        if largestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        if seeded {
            let add = app.buttons["shell.add"]
            XCTAssertTrue(add.waitForExistence(timeout: 30))
            add.tap()
        }
        let start = app.buttons["start.import"]
        XCTAssertTrue(start.waitForExistence(timeout: 30))
        start.tap()
        XCTAssertTrue(app.importBox.waitForExistence(timeout: 30), "The import opens")
        return app
    }

    // MARK: Elements

    /// Scrolls until a tap target's height of the box lies between a tap target under the bars at the top and seven
    /// tenths of the window, and taps the middle of that part: a tap 24 pt under the bar (iPhone on its side), or near
    /// the bottom edge, reaches the box but gives it no focus.
    @MainActor
    private func focusBox(in app: XCUIApplication, _ way: String) {
        let box = app.importBox
        let window = app.windows.firstMatch.frame
        let top = (app.navigationBars.allElementsBoundByIndex.map(\.frame.maxY).max() ?? window.minY) + 44
        let band = CGRect(x: window.minX, y: top, width: window.width, height: window.minY + window.height * 0.7 - top)
        for _ in 0..<12 {
            // A box scrolled away above has a null frame, as XCUITest clips a text view to the screen, or is not
            // there at all: the form drops a row that is far enough away
            let frame = box.exists ? box.frame : .null
            if frame.intersection(band).height >= 44 { break }
            app.dragImport(showingBelow: !frame.isNull && frame.midY > band.maxY)
        }
        let part = box.frame.intersection(band)
        XCTAssertGreaterThanOrEqual(part.height, 44, "The box, \(way), comes into view")
        box.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: (part.midY - box.frame.minY) / box.frame.height)).tap()
        let focused = expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: box)
        XCTAssertEqual(XCTWaiter().wait(for: [focused], timeout: 30), .completed, "The box takes the focus, \(way)")
    }

    private func isCompact(_ app: XCUIApplication) -> Bool {
        app.windows.firstMatch.horizontalSizeClass != .regular
    }

    // MARK: Tests

    /// A text longer than a CV scrolls inside the box, which keeps its height and place, with Import in reach. It is
    /// the one problem a paste can bring: the alert says why, OK closes it, and the text stays in the box with the
    /// keyboard focus, ready for another try.
    @MainActor
    func testABadTextShowsItsMessageAndKeepsTheText() throws {
        let text = String(repeating: "Analyst at Example Engines\n", count: 4_000)
        let app = try openImport(copying: text)
        let before = app.importBox.frame
        app.pasteInImport(text)
        let after = app.importBox.frame
        XCTAssertEqual(after.height, before.height, accuracy: 1, "The box keeps its height")
        XCTAssertEqual(after.minY, before.minY, accuracy: 1, "The page does not move")
        XCTAssertTrue(app.importButton.canBeTapped(in: app), "Import stays in reach")
        app.importButton.tap()

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30))
        XCTAssertEqual(alert.label, "Too long for a CV", "The title names the problem")
        XCTAssertTrue(alert.staticTexts["This is longer than a CV. Paste only the CV, or choose a smaller PDF."].exists)
        alert.buttons["OK"].tap()

        XCTAssertTrue(alert.waitForNonExistence(timeout: 30))
        let box = app.importBox
        XCTAssertEqual((box.value as? String)?.count, text.count, "The text stays")
        let focused = expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: box)
        XCTAssertEqual(XCTWaiter().wait(for: [focused], timeout: 30), .completed, "The box has the keyboard focus again")
    }

    /// Cancel stops the read and leaves the text; Back on a compact screen stops it too, and the first run shows again.
    @MainActor
    func testCancelWhileReading() throws {
        let app = try openImport(holdingTheRead: true, copying: "Leeds")
        app.pasteInImport("Leeds")
        app.importButton.tap()

        let cancel = app.buttons["import.cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 30), "The read offers Cancel")
        XCTAssertTrue(app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Reading your CV'")).firstMatch.exists)
        XCTAssertFalse(app.importBox.canBeTapped(in: app), "The layer covers the text")
        XCTAssertGreaterThan(cancel.frame.height, 43.99)
        cancel.tap()

        XCTAssertTrue(cancel.waitForNonExistence(timeout: 30))
        XCTAssertEqual(app.importBox.value as? String, "Leeds")
        XCTAssertTrue(app.importButton.isEnabled)
        guard isCompact(app) else { return }
        app.importButton.tap()
        XCTAssertTrue(cancel.waitForExistence(timeout: 30))
        app.backButton.tap()
        XCTAssertTrue(app.buttons["start.import"].waitForExistence(timeout: 30), "Back leads to the ways to start")
        XCTAssertFalse(cancel.exists)
    }

    /// At the largest text size, upright and on its side, the rows of a PDF and of LinkedIn, Paste, Import and the
    /// keyboard's Done can be reached. The rows and Done are at least as tall as the smallest tap target; the system
    /// draws Paste 34 pt tall in its row, and Import in the bar, which takes the taps around it. "Import a CV" shows
    /// once, large over the form, and goes into the bar, small, once the form scrolls.
    @MainActor
    func testImportAtTheLargestTextSize() throws {
        let app = try openImport(largestText: true, copying: cv)
        checkTitle(in: app)
        app.pasteInImport(cv)
        checkReach(in: app, "upright")
        guard try app.turnsToLandscape() else { return XCTFail("The import turns with the device") }
        checkReach(in: app, "on its side")
    }

    /// The title shows once, large before the form scrolls and in the bar after: at this size the form is taller than
    /// the screen.
    @MainActor
    private func checkTitle(in app: XCUIApplication) {
        let titles = app.staticTexts.matching(NSPredicate(format: "label == %@", "Import a CV"))
        let bar = app.navigationBars.containing(.button, identifier: "import.button").firstMatch
        XCTAssertEqual(titles.count, 1, "The title shows once")
        let large = bar.frame.height

        app.dragImport(showingBelow: true)
        XCTAssertLessThan(bar.frame.height, large - 20, "The large title went into the bar")
        XCTAssertEqual(titles.count, 1, "The title still shows once")
        XCTAssertTrue(bar.frame.contains(titles.firstMatch.frame), "The title is in the bar")
    }

    @MainActor
    private func checkReach(in app: XCUIApplication, _ way: String) {
        let rows = [("import.pdf.button", "Choose a PDF"), ("import.linkedin.button", "Choose your LinkedIn archive")]
        for (identifier, words) in rows {
            let row = app.buttons[identifier]
            app.scrollImport(until: row, named: "\(words), \(way)")
            XCTAssertGreaterThan(row.frame.height, 43.99, "\(words), \(way)")
            XCTAssertLessThanOrEqual(row.frame.maxX, app.windows.firstMatch.frame.maxX + 0.5,
                                     "\(words) stays within the screen, \(way)")
        }
        for (element, name) in [(app.importPaste, "Paste"), (app.importButton, "Import")] {
            app.scrollImport(until: element, named: "\(name), \(way)")
        }
        XCTAssertGreaterThan(app.importPaste.frame.height, 33.99, "Paste, \(way)")
        focusBox(in: app, way)
        let done = app.buttons["keyboard.done"]
        XCTAssertTrue(done.waitUntilInReach(), "Done, \(way)")
        XCTAssertTrue(done.canBeTapped(in: app), "Done, \(way)")
        XCTAssertGreaterThan(done.frame.height, 43.99, "Done, \(way)")
        done.tap()
        // The folded button stays in XCUITest's tree (`aboveTheKeyboard`), out of reach of a tap
        XCTAssertTrue(done.waitUntilOutOfReach(), "Done, \(way)")
    }

    /// With nothing on the clipboard there is no Paste; once the person copied a text in another app and came back,
    /// there is.
    @MainActor
    func testPasteShowsOnlyWithSomethingToPaste() throws {
        UIPasteboard.general.items = []
        let app = try openImport()
        XCTAssertTrue(app.importButton.waitForExistence(timeout: 30))
        XCTAssertFalse(app.importPaste.exists, "An empty clipboard offers nothing to paste")

        UIPasteboard.general.string = "Analyst at Example Engines"
        app.comeBackToImport()
        XCTAssertTrue(app.importPaste.waitForExistence(timeout: 30), "A text on the clipboard offers Paste")
        XCTAssertEqual(app.importPaste.label, "Paste")
        XCTAssertGreaterThanOrEqual(app.importPaste.frame.minY, app.importBox.frame.maxY - 1, "Paste follows the box")
        XCTAssertLessThanOrEqual(app.importPaste.frame.maxY, app.buttons["import.pdf.button"].frame.minY + 1,
                                 "Paste comes before the files")
    }

    /// From "+" beside a stored CV: Import in the bar stays active and in reach with the keyboard up, and a tap on it
    /// opens the draft in the editor, in place of the import. Back leads to the list, which shows the draft once, and
    /// not to the import.
    @MainActor
    func testPastedCVOpensWithTheKeyboardUpAndIsListedAfterBack() throws {
        let app = try openImport(seeded: true, copying: cv)
        app.pasteInImport(cv)
        focusBox(in: app, "with the keyboard up")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 30), "The keyboard is up")
        XCTAssertTrue(app.importButton.isEnabled, "Import is active with the keyboard up")
        XCTAssertTrue(app.importButton.canBeTapped(in: app), "Import is in reach with the keyboard up")
        XCTAssertTrue(app.keyboards.firstMatch.exists, "The keyboard is still up")
        app.importButton.tap()

        let name = app.editorCard
        XCTAssertTrue(name.waitForExistence(timeout: 30), "The draft opens in the editor")
        XCTAssertTrue(name.label.hasPrefix("Ada Lovelace"), "The card names the person: \(name.label)")
        XCTAssertFalse(app.importBox.exists, "The editor takes the import's place")

        let rows = app.descendants(matching: .any).matching(identifier: "shell.row")
        if isCompact(app) {
            app.backButton.tap()
        } else {
            rows.matching(NSPredicate(format: "label BEGINSWITH 'Site Electrician'")).firstMatch.tap()
        }
        let imported = rows.matching(NSPredicate(format: "label CONTAINS 'Ada Lovelace'")).firstMatch
        XCTAssertTrue(imported.waitForExistence(timeout: 30), "The list shows the imported CV")
        XCTAssertEqual(rows.count, 2)
        XCTAssertFalse(app.importBox.exists, "Back leads to the list, not to the import")
    }

    /// An imported CV nobody touched is stored by itself, with its notice still shown: the app ended by force right
    /// after lists it once at its next launch (#985).
    @MainActor
    func testAnUntouchedImportSurvivesTheAppBeingEnded() throws {
        let storage = ["-PrestoCVNextStorage", "import-\(UUID().uuidString)"]
        let app = try openImport(storage: storage, copying: cv)
        app.pasteInImport(cv)
        app.importButton.tap()
        XCTAssertTrue(app.editorCard.waitForExistence(timeout: 30), "The draft opens in the editor")
        XCTAssertTrue(app.saveStatus.waitUntil(reads: "Saved on this device"), "The draft is stored without a touch")
        XCTAssertTrue(app.descendants(matching: .any)["import.review.notice"].firstMatch.exists, "The notice stays")

        app.terminate()
        app.launchArguments = storage + [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextReadyDesigns",
        ]
        app.launch()

        let rows = app.descendants(matching: .any).matching(identifier: "shell.row")
        let imported = rows.matching(NSPredicate(format: "label CONTAINS 'Ada Lovelace'")).firstMatch
        XCTAssertTrue(imported.waitForExistence(timeout: 30), "The next launch lists the imported CV")
        XCTAssertEqual(rows.count, 1, "Once")
    }

    /// Beside the list, an imported CV nobody touched closes when its row is deleted, as any stored CV does: the detail
    /// says no CV is open, and the CV is not stored again, at the next launch either (#985).
    @MainActor
    func testAnUntouchedImportDeletedBesideTheListCloses() throws {
        let storage = ["-PrestoCVNextStorage", "import-\(UUID().uuidString)"]
        let app = try openImport(storage: storage, copying: cv)
        try XCTSkipIf(isCompact(app), "A compact screen shows the list or the detail, not both")
        app.pasteInImport(cv)
        app.importButton.tap()
        XCTAssertTrue(app.editorCard.waitForExistence(timeout: 30), "The draft opens in the editor")
        let rows = app.descendants(matching: .any).matching(identifier: "shell.row")
        let imported = rows.matching(NSPredicate(format: "label CONTAINS 'Ada Lovelace'")).firstMatch
        XCTAssertTrue(imported.waitForExistence(timeout: 30), "The list shows the imported CV")
        XCTAssertTrue(app.editorCard.exists, "The editor stays open beside its row")

        imported.press(forDuration: 1.2)
        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 30), "The row's menu offers delete")
        delete.tap()
        let confirm = app.buttons["Delete CV"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 30), "The app asks first")
        confirm.tap()

        XCTAssertTrue(imported.waitForNonExistence(timeout: 30), "The row goes")
        let empty = app.descendants(matching: .any).matching(identifier: "shell.detail.empty").firstMatch
        XCTAssertTrue(empty.waitForExistence(timeout: 30), "The detail says no CV is open")
        XCTAssertFalse(app.editorCard.exists, "The editor of the deleted CV is closed")

        app.terminate()
        app.launchArguments = storage + [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextReadyDesigns",
        ]
        app.launch()

        XCTAssertTrue(app.buttons["start.import"].waitForExistence(timeout: 30), "The next launch offers the import")
        XCTAssertEqual(rows.count, 0, "And lists no CV")
    }
}
