import PrestoCVPresentation
import SwiftUI
import Testing
@testable import PrestoCV

/// The notice over a draft from LinkedIn's archive says that it came from the person's LinkedIn data, not from their CV
/// (#166), and then what the review holds, as the notice of any other draft says it.
@MainActor
@Suite("Words of the import's notice")
struct ImportNoticeWordsTests {

    @Test("LinkedIn's notice starts with LinkedIn's data, and keeps the rest of the notice of the same review", arguments: [
        ("en", "Imported from your LinkedIn data. ", "Imported from your CV. "),
        ("it", "Importato dai tuoi dati LinkedIn. ", "Importato dal tuo CV. "),
    ])
    func linkedInNoticeNamesTheData(language: String, linkedIn: String, cv: String) throws {
        let pairs: [(ReviewNoticeKind, ReviewNoticeKind)] = [
            (.linkedInCheckAndCopy, .checkAndCopy), (.linkedInCheckOnly, .checkOnly), (.linkedInCopyOnly, .copyOnly),
        ]
        for (fromLinkedIn, fromCV) in pairs {
            let other = Self.text(of: fromCV.words, in: language)
            let rest = try #require(other.hasPrefix(cv) ? String(other.dropFirst(cv.count)) : nil, "\(other)")
            #expect(Self.text(of: fromLinkedIn.words, in: language) == linkedIn + rest, "\(fromLinkedIn)")
        }
    }

    private static func text(of words: LocalizedStringResource, in language: String) -> String {
        var words = words
        words.locale = Locale(identifier: language)
        return String(localized: words)
    }
}
