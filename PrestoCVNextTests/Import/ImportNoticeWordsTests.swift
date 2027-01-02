import PrestoCVPresentation
import SwiftUI
import Testing
@testable import PrestoCV

/// The notice over a draft from LinkedIn's archive says that it came from the person's LinkedIn data, not from their CV
/// (#166), and then what the review holds, as the notice of any other draft says it. The words of the import's rows and
/// of its review are here too, in English.
@MainActor
@Suite("Words of the import's notice")
struct ImportNoticeWordsTests {

    @Test("LinkedIn's notice names its data in the title, and says the rest as any other notice", arguments: [
        ("en", "Imported from your LinkedIn data", "Imported from your CV"),
        ("it", "Importato dai tuoi dati LinkedIn", "Importato dal tuo CV"),
    ])
    func linkedInNoticeNamesTheData(language: String, linkedIn: String, cv: String) {
        let pairs: [(ReviewNoticeKind, ReviewNoticeKind)] = [
            (.linkedInCheckAndCopy, .checkAndCopy), (.linkedInCheckOnly, .checkOnly), (.linkedInCopyOnly, .copyOnly),
        ]
        for (fromLinkedIn, fromCV) in pairs {
            #expect(Self.text(of: fromLinkedIn.title, in: language) == linkedIn, "\(fromLinkedIn)")
            #expect(Self.text(of: fromCV.title, in: language) == cv, "\(fromCV)")
            #expect(Self.text(of: fromLinkedIn.words, in: language) == Self.text(of: fromCV.words, in: language))
        }
    }

    @Test("The notice of a CV names neither a text nor a PDF, which the person may not have given")
    func theNoticeNamesNoSource() {
        #expect(Self.text(of: ReviewNoticeKind.checkAndCopy.words, in: "en")
            == "Check every field before you send your CV. Text that does not match any field was not added; you can copy it.")
        #expect(Self.text(of: ReviewNoticeKind.checkOnly.words, in: "en")
            == "Check every field before you send your CV.")
        #expect(Self.text(of: ReviewNoticeKind.scanCheckOnly.title, in: "en") == "Imported from your CV")
    }

    @Test("The rows of the import say what they take, and where it is read", arguments: [
        ("import.button", "Import"), ("import.text.title", "Your CV as text"),
        ("import.pdf.button", "Choose a PDF"),
        ("import.linkedin.button", "Choose your LinkedIn archive"),
        ("import.pdf.footer", "A PDF of your CV, with text or scanned, or your LinkedIn data archive."),
        ("import.privacy", "Your CV is read on this device. It is not sent anywhere."),
    ])
    func theRowsOfTheImport(key: String, words: String) {
        #expect(Self.text(of: LocalizedStringResource(String.LocalizationValue(key)), in: "en") == words)
    }

    @Test("The notice's buttons name the import, and the sheet says what to do with each part", arguments: [
        ("import.notice.review.label", "Review the import"),
        ("import.notice.dismiss.label", "Dismiss the import notice"),
        ("import.notice.checks", "What to check"),
        ("import.review.footer.tap", "Tap a row to go to the field to correct."),
        ("import.review.checkTitle", "Values to check"), ("import.review.notImportedTitle", "Not imported"),
        ("import.review.reason.order", "Role and employer were told apart by their order: swap them if needed."),
        ("import.review.reason.levelNotCEFR",
         "The level is not one from A1 to C2, so the language was not added. Add it with a level from A1 to C2."),
        ("import.review.copy", "Copy"), ("import.review.copied", "Copied"),
        ("import.review.notImportedFooter", "This text does not match any field of the CV. Copy what you need into your CV."),
        ("import.done", "Done"),
    ])
    func theWordsOfTheReview(key: String, words: String) {
        #expect(Self.text(of: LocalizedStringResource(String.LocalizationValue(key)), in: "en") == words)
    }

    @Test("A value to check says which part of the CV it is")
    func thePlaceOfAValue() {
        #expect(Self.text(of: "import.review.field.experience \(1)", in: "en") == "Experience 1")
        #expect(Self.text(of: "import.review.field.languageNotKept \(1)", in: "en") == "Language 1 in your CV")
    }

    private static func text(of words: LocalizedStringResource, in language: String) -> String {
        var words = words
        words.locale = Locale(identifier: language)
        return String(localized: words)
    }
}
