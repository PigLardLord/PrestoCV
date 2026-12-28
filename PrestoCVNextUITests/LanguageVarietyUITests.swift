import XCTest

/// A phone set to Portugal or to Spain reads the app in its own variety, not in that of Brazil or Latin America (#590).
/// The variety each phone gets without a text of its own is checked in process, by `PhoneLanguageTests`.
final class LanguageVarietyUITests: RuntimeIssueFailingTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Launches on an empty store in a language and region of the phone, waits for the first run, and checks that each
    /// text is on the screen as the catalog of that variety writes it.
    @MainActor
    private func checkFirstRun(language: String, locale: String, reads texts: [String], blank: String) {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(\(language))", "-AppleLocale", locale, "-PrestoCVNextEmptyStorage",
            "-PrestoCVNextReadyDesigns",
        ]
        app.launch()
        let way = app.buttons["start.blank"]
        XCTAssertTrue(way.waitForExistence(timeout: 30), "The first run should offer a blank CV")
        XCTAssertTrue(way.label.contains(blank), "The way to a blank CV reads `\(way.label)`, not `\(blank)`")
        for text in texts {
            XCTAssertTrue(app.staticTexts[text].exists, "The first run should read `\(text)` in \(language)")
        }
    }

    @MainActor
    func testFirstRunReadsInThePortugueseOfPortugal() {
        checkFirstRun(
            language: "pt-PT", locale: "pt_PT", reads: ["Como quer começar?", "Sem conta nem subscrição."],
            blank: "Preencha cada secção")
    }

    @MainActor
    func testFirstRunReadsInTheSpanishOfSpain() {
        checkFirstRun(
            language: "es-ES", locale: "es_ES", reads: ["¿Cómo quieres empezar?", "Sin cuenta ni suscripción."],
            blank: "Tú rellenas cada sección")
    }
}
