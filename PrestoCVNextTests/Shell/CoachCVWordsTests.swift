import PrestoCVPresentation
import Testing
@testable import PrestoCV

/// An option of the coach goes into the CV in the CV's language, whatever language the app shows (R13, #968).
@Suite("The words of the coach's options in the CV's language")
struct CoachCVWordsTests {
    @Test("A quality and a language read in the language of the CV", arguments: [
        ("en", "Attention to detail", "French"),
        ("it", "Precisione", "Francese"),
    ])
    func inTheLanguageOfTheCV(tag: String, precision: String, french: String) throws {
        let language = ExportLanguage.preferred([tag])
        #expect(CoachCVWords.text(for: "coach.quality.precision", in: language) == precision)
        #expect(CoachCVWords.text(for: "coach.language.fr", in: language) == french)
    }
}
