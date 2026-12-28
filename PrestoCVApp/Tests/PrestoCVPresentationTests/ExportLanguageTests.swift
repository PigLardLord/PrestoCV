import Testing
import PrestoCVPresentation

/// The app's language, which the export sheet offers first: the first of the app's languages that is a tag (5-12a).
@Suite("Export language")
struct ExportLanguageTests {

    @Test("The app's language is the first of its languages, in canonical case")
    func firstOfTheAppsLanguages() {
        #expect(ExportLanguage.preferred(["de", "en"]).tag == "de")
        #expect(ExportLanguage.preferred(["pt-br", "it"]).tag == "pt-BR")
    }

    @Test("A localization that is no language tag is passed over")
    func passesOverWhatIsNoTag() {
        #expect(ExportLanguage.preferred(["Base", "it"]).tag == "it")
    }

    @Test("The app's variety of a language is the language a PDF offers; one not offered stays itself", arguments: [
        ("pt-PT", "pt"), ("es-ES", "es"), ("es", "es"), ("pt-BR", "pt-BR"), ("fr", "fr"),
    ])
    func varietyAmongTheOffered(app: String, offered: String) throws {
        let languages = try ["en", "pt", "pt-BR", "es"].map { try #require(ExportLanguage($0)) }

        let found = try #require(ExportLanguage(app)).offered(among: languages)

        #expect(found.tag == offered)
    }

    @Test("With no language tag among them the app's language is English", arguments: [[String](), ["Base"]])
    func englishWhenNoneIsATag(_ tags: [String]) {
        #expect(ExportLanguage.preferred(tags).tag == "en")
    }
}
