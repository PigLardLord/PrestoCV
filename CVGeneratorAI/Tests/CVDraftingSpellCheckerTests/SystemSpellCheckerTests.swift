#if canImport(AppKit) || canImport(UIKit)
import CVDrafting
import CVDraftingSpellChecker
import CVDraftingTestSupport
import Testing

/// The system's checker answers as `SampleWords`, the stand-in of the tests on Linux, says it does.
@Suite("The system's spelling checker")
struct SystemSpellCheckerTests {
    @Test("Has none of the misspelt words, in small letters or with a capital", arguments: CorrectionLanguage.allCases)
    func unknown(language: CorrectionLanguage) async throws {
        let words = SampleWords.unknown(language)
        let asked = words.union(words.map { $0.prefix(1).uppercased() + $0.dropFirst() })

        let known = try #require(await SystemSpellChecker().known(among: asked, in: language))

        #expect(known.isEmpty, "\(known.sorted())")
    }

    @Test("Has the words that a correction may not put in place of one another", arguments: CorrectionLanguage.allCases)
    func known(language: CorrectionLanguage) async throws {
        let words = SampleWords.known(language)

        let known = try #require(await SystemSpellChecker().known(among: words, in: language))

        #expect(known == words, "\(words.subtracting(known).sorted())")
    }

    @Test("A cancelled question has no answer, rather than half of one")
    func cancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await SystemSpellChecker().known(among: ["waiter"], in: .english)
        }

        #expect(await task.value == nil)
    }
}
#endif
