import SwiftUI
import Testing
@testable import PrestoCV

/// The alert of an import that gave no draft names its problem in its title, one title for each problem the import
/// gives (#640): "Nothing to Import" said the same for a PDF with a password as for a text too long.
@MainActor
@Suite("Titles of the import's problems")
struct ImportProblemWordsTests {

    @Test("Each problem has a title of its own, and its message under it")
    func eachProblemHasItsOwnTitle() {
        let titles = keys(ImportProblemAlert.title(of:))
        #expect(titles.count == 7, "Every problem has a title")
        #expect(Set(titles.values).count == titles.count, "No two problems share a title: \(titles.values.sorted())")
        let messages = keys(ImportProblemAlert.message(of:))
        #expect(Set(titles.values).isDisjoint(with: messages.values), "A title is never its message")
    }

    @Test("A PDF with a password says so in the title", arguments: [
        ("en", "Password-Protected PDF"), ("it", "PDF protetto da password"),
    ])
    func aPasswordIsInTheTitle(language: String, title: String) {
        #expect(Self.text(of: ImportProblemAlert.title(of: .encrypted), in: language) == title)
    }

    /// The key of each problem's words, for every problem the import gives.
    private func keys<Problem: CaseIterable & Hashable>(
        _ words: @MainActor (Problem) -> LocalizedStringResource
    ) -> [Problem: String] {
        Dictionary(uniqueKeysWithValues: Problem.allCases.map { ($0, words($0).key) })
    }

    private static func text(of words: LocalizedStringResource, in language: String) -> String {
        var words = words
        words.locale = Locale(identifier: language)
        return String(localized: words)
    }
}
