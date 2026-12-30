#if canImport(AppKit) || canImport(UIKit)
import CVDrafting
import CVDraftingSpellChecker
import CVDraftingTestSupport
import Testing

/// The system's checker has and lacks the words that `SampleWords`, the stand-in of the tests on Linux, says it does.
/// Of the spellings it offers these tests hold only what does not change with the system or the moment.
@Suite("The system's spelling checker")
struct SystemSpellCheckerTests {
    @Test("Has none of the misspelt words, in small letters or with a capital", arguments: CorrectionLanguage.allCases)
    func unknown(language: CorrectionLanguage) async throws {
        let words = Set(SampleWords.unknown(language).keys)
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

    @Test("Has the names with a capital alone", arguments: CorrectionLanguage.allCases)
    func names(language: CorrectionLanguage) async throws {
        let words = SampleWords.names(language)
        let names = Set(words.map { $0.prefix(1).uppercased() + $0.dropFirst() })

        let known = try #require(await SystemSpellChecker().known(among: words.union(names), in: language))

        #expect(known == names, "\(known.symmetricDifference(names).sorted())")
    }

    @Test("Offers the right word for each clear misspelling", arguments: CorrectionLanguage.allCases)
    func guesses(language: CorrectionLanguage) async {
        for (word, right) in SampleWords.clear(language) {
            let offered = await SystemSpellChecker().guesses(for: word, in: language)

            #expect(offered.contains { $0.contains(right) }, "\(word): \(offered)")
        }
    }

    /// Only words whose first spelling stayed the same while the checker's language model was still loading.
    @Test("Keeps the checker's order, the likeliest spelling first", arguments: [
        (CorrectionLanguage.english, "maneger", "manager"), (.italian, "pasticeria", "pasticceria"),
        (.italian, "colega", "collega"), (.italian, "saldatre", "saldatore"),
    ])
    func order(language: CorrectionLanguage, word: String, right: String) async {
        let offered = await SystemSpellChecker().guesses(for: word, in: language)

        #expect(!offered.isEmpty)
        #expect(offered.allSatisfy { $0.first == right && $0.count > 1 }, "\(offered)")
    }

    @Test("Offers nothing for a word the checker has no spelling for")
    func noGuess() async {
        let offered = await SystemSpellChecker().guesses(for: "unofficcina", in: .italian)

        #expect(offered.isEmpty, "\(offered)")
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
