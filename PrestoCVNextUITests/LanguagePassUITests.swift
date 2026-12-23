import XCTest

/// The first run of the app speaks the language of the device, in each of the six (5-15c; German is checked in
/// `GermanTitlesUITests`, which starts from the same screen): on an empty store the offer
/// of the import reads in that language, not in another one the app fell back to and not as its key.
final class LanguagePassUITests: RuntimeIssueFailingTestCase {

    /// The label of the first run's import row in each language checked here: its title and its second line,
    /// `start.import` and `start.import.detail` in `PrestoCVNext/Resources/Localizable.xcstrings`. They all
    /// differ, so a launch that falls back to another language or shows the key fails.
    private static let importOffer = [
        "en": "Paste or import a CV, From a PDF or a copied text",
        "es": "Pega o importa un CV, Desde un PDF o un texto copiado",
        "fr": "Coller ou importer un CV, À partir d’un PDF ou d’un texte copié",
        "it": "Incolla o importa un CV, Da un PDF o da un testo copiato",
        "pt": "Colar ou importar um CV, De um PDF ou de um texto copiado",
    ]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Tests

    @MainActor
    func testLaunchesInEnglish() throws {
        try assertTheFirstRunSpeaks(language: "en", locale: "en_US")
    }

    @MainActor
    func testLaunchesInSpanish() throws {
        try assertTheFirstRunSpeaks(language: "es", locale: "es_ES")
    }

    @MainActor
    func testLaunchesInFrench() throws {
        try assertTheFirstRunSpeaks(language: "fr", locale: "fr_FR")
    }

    @MainActor
    func testLaunchesInItalian() throws {
        try assertTheFirstRunSpeaks(language: "it", locale: "it_IT")
    }

    @MainActor
    func testLaunchesInPortuguese() throws {
        try assertTheFirstRunSpeaks(language: "pt", locale: "pt_PT")
    }

    // MARK: Checks

    /// Launches on an empty store in `language` and waits for the first run's import button, whose label begins with
    /// the text written above for that language.
    @MainActor
    private func assertTheFirstRunSpeaks(language: String, locale: String) throws {
        XCTAssertEqual(
            Set(Self.importOffer.values).count, Self.importOffer.count, "The texts differ, or the check proves nothing")
        let expected = try XCTUnwrap(Self.importOffer[language], "A text is written for \"\(language)\"")
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(\(language))", "-AppleLocale", locale, "-PrestoCVNextEmptyStorage",
            "-PrestoCVNextReadyDesigns"]
        app.launch()

        let importing = app.buttons["start.import"]
        XCTAssertTrue(importing.waitForExistence(timeout: 30), "The first run offers the import in \"\(language)\"")
        // The way to start reads its title, then the line under it: the title alone is checked
        XCTAssertTrue(
            importing.label.hasPrefix(expected + ", "),
            "The import is offered in \"\(language)\": it reads \"\(importing.label)\"")
    }
}
