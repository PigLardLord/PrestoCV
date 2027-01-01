import UIKit
import XCTest

/// LinkedIn's data archive (#166): the import offers "Choose LinkedIn's archive", which shows the four steps to
/// download the archive from LinkedIn in a sheet, whose Choose the ZIP opens the picker of files, and the ZIP chosen
/// opens in the editor with its review; Cancel in the sheet or in the picker changes nothing. The steps at the largest
/// text size are tested in process (`ImportViewTests`).
///
/// The simulator's picker of files shows only the files of its own folders: the tests launch with
/// `-PrestoCVNextArchive`, which puts in its place a stand-in whose Choose hands over a ZIP of the corpus
/// (`PrestoCVCore/Tests/ImportFixtures/archives`, Emily Carter's invented data; `LinkedInArchiveCorpusTests` holds
/// what each gives). The row's place and the alerts of a ZIP that is not LinkedIn's or is damaged are in
/// `ImportViewTests` and `ImportProblemWordsTests`, and a ZIP opened from another app in `OpenedArchiveTests`.
final class ImportLinkedInUITests: RuntimeIssueFailingTestCase {
    /// The four steps, in English, as LinkedIn's help names its menus.
    private let steps = [
        "1. On a computer, go to Me › Settings & Privacy › Data Privacy › Download your data.",
        "2. Choose the larger download, then Request archive.",
        "3. Don’t wait for the full archive: LinkedIn’s first email, within minutes, already has your profile.",
        "4. Download the ZIP within 72 hours and choose it here.",
    ]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: The row and the steps

    /// The row opens the four steps in a large sheet under their title, with the note that only the profile is read,
    /// and Choose the ZIP in view. Cancel in the steps closes them and opens nothing, and Cancel in the picker leads
    /// back to the screen as it was. The ZIP chosen then opens in the editor as Emily Carter's CV, with the review of
    /// what to check and what to copy.
    @MainActor
    func testGuideAndPickerCancelledThenTheArchiveOpensInTheEditor() {
        let app = openImport(copying: "Leeds")
        app.pasteInImport("Leeds")
        let choose = openGuide(in: app)
        XCTAssertTrue(app.navigationBars["Get your LinkedIn data"].exists, "The sheet's title")
        for (index, step) in steps.enumerated() {
            XCTAssertEqual(app.staticTexts["import.linkedin.step\(index + 1)"].label, step)
        }
        XCTAssertEqual(app.staticTexts["import.linkedin.footer"].label, "Only your profile is read, on this device.")
        XCTAssertEqual(choose.label, "Choose the ZIP")
        XCTAssertTrue(choose.canBeTapped(in: app), "Choose the ZIP is in view")
        XCTAssertLessThanOrEqual(app.staticTexts["import.linkedin.footer"].frame.maxY, choose.frame.minY,
                                 "The sheet opens large: the steps and their note show whole over Choose the ZIP")
        keepScreenshot("linkedin-guide", of: app)

        app.buttons["import.linkedin.cancel"].tap()
        XCTAssertTrue(choose.waitForNonExistence(timeout: 30), "The steps close")
        XCTAssertFalse(app.buttons["archive.standIn.choose"].waitForExistence(timeout: 3), "No picker opens")
        XCTAssertFalse(app.alerts.firstMatch.exists, "Cancel is no problem")
        XCTAssertEqual(app.importBox.value as? String, "Leeds", "The text stays")

        openPicker(in: app)
        let cancel = app.buttons["archive.standIn.cancel"]
        cancel.tap()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 30), "The picker closes")
        XCTAssertFalse(app.alerts.firstMatch.exists, "Cancel is no problem")
        XCTAssertFalse(app.buttons["import.cancel"].exists, "Nothing is read")
        XCTAssertEqual(app.importBox.value as? String, "Leeds", "The text stays")

        openPicker(in: app)
        app.buttons["archive.standIn.choose"].tap()
        let name = app.editorCard
        XCTAssertTrue(name.waitForExistence(timeout: 60), "The archive is read and opens in the editor")
        XCTAssertTrue(name.label.hasPrefix("Emily Carter"), "The card names the person: \(name.label)")
        XCTAssertFalse(app.importBox.exists, "The editor takes the import's place")
        let review = app.buttons["import.review.notice.review"]
        XCTAssertTrue(review.waitForExistence(timeout: 30), "The notice offers the review")
        let notice = element("import.review.notice", in: app).staticTexts.allElementsBoundByIndex.map(\.label)
        XCTAssertTrue(notice.contains("Imported from your LinkedIn data"),
                      "The notice names LinkedIn's data: \(notice)")
        review.tap()
        let done = app.buttons["import.review.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 30), "Review opens the sheet")
        XCTAssertTrue(element("import.review.entry.1", in: app).exists, "French's level is to check")
        XCTAssertTrue(element("import.review.notImported", in: app).exists, "The licence number is to copy")
        keepScreenshot("linkedin-review", of: app)
        done.tap()
    }

    // MARK: Helpers

    /// Launches on an empty store with the picker's stand-in handing over Emily Carter's archive, and opens the import
    /// from the first run; with a text, the app copies it at launch.
    @MainActor
    private func openImport(copying text: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns",
            "-PrestoCVNextArchive", "linkedin",
        ]
        if let text {
            app.copiesAtLaunch(text)
        }
        app.launch()
        let start = app.buttons["start.import"]
        XCTAssertTrue(start.waitForExistence(timeout: 30), "The first run offers the import")
        start.tap()
        XCTAssertTrue(app.importBox.waitForExistence(timeout: 30), "The import opens")
        return app
    }

    /// Taps the row and waits for the steps, by their Cancel in the bar and their first step; returns their Choose the
    /// ZIP.
    @MainActor
    @discardableResult
    private func openGuide(in app: XCUIApplication) -> XCUIElement {
        let row = app.linkedInRow
        app.scrollImport(until: row, named: "Choose your LinkedIn archive")
        row.tap()
        XCTAssertTrue(app.buttons["import.linkedin.cancel"].waitForExistence(timeout: 30), "The steps open")
        XCTAssertTrue(app.staticTexts["import.linkedin.step1"].exists, "The first step shows first")
        return app.buttons["import.linkedin.choose"]
    }

    /// Goes from the row through the steps, which close, to the picker.
    @MainActor
    private func openPicker(in app: XCUIApplication) {
        let choose = openGuide(in: app)
        XCTAssertTrue(choose.waitForExistence(timeout: 30), "Choose the ZIP shows")
        choose.tap()
        XCTAssertTrue(choose.waitForNonExistence(timeout: 30), "The steps close")
        XCTAssertTrue(app.buttons["archive.standIn.choose"].waitForExistence(timeout: 30),
                      "The picker of files opens once the steps closed")
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// Keeps a picture of the whole screen, alerts included, for the review of what the person sees.
    @MainActor
    private func keepScreenshot(_ name: String, of app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}

private extension XCUIApplication {
    /// The row that shows how to get LinkedIn's archive and then picks its ZIP.
    var linkedInRow: XCUIElement {
        buttons["import.linkedin.button"]
    }
}
