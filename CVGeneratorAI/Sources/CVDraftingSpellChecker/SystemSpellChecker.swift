#if canImport(AppKit) || canImport(UIKit)
import CVDrafting
import Foundation
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

/// The words the system's spelling checker has. A word one variety of the language has is known ("colour", "color");
/// so is a word the person taught the system.
public struct SystemSpellChecker: KnownWords {
    public init() {}

    /// Asks one word at a time, so that a long text does not hold the main actor, where the checker lives.
    @concurrent
    public func known(among words: Set<String>, in language: CorrectionLanguage) async -> Set<String>? {
        let varieties = await Self.varieties(of: language)
        guard !varieties.isEmpty else { return nil }
        var known: Set<String> = []
        for word in words {
            // Half an answer would make the words not asked about unknown.
            guard !Task.isCancelled else { return nil }
            if await Self.has(word, in: varieties) { known.insert(word) }
        }
        return known
    }

    /// The order is not steady: asked while the system loaded its language models, the checker put other spellings
    /// first than it did later (macOS 27.0.1).
    @MainActor
    public func guesses(for word: String, in language: CorrectionLanguage) async -> [[String]] {
        let whole = NSRange(location: 0, length: word.utf16.count)
        return Self.varieties(of: language).compactMap { variety in
            #if canImport(AppKit)
            NSSpellChecker.shared.guesses(
                forWordRange: whole, in: word, language: variety, inSpellDocumentWithTag: 0
            )
            #else
            UITextChecker().guesses(forWordRange: whole, in: word, language: variety)
            #endif
        }.filter { !$0.isEmpty }
    }

    @MainActor
    private static func varieties(of language: CorrectionLanguage) -> [String] {
        #if canImport(AppKit)
        let all = NSSpellChecker.shared.availableLanguages
        #else
        let all = UITextChecker.availableLanguages
        #endif
        return all.filter { $0.split { $0 == "_" || $0 == "-" }.first.map(String.init) == language.rawValue }
    }

    @MainActor
    private static func has(_ word: String, in varieties: [String]) -> Bool {
        #if canImport(UIKit) && !canImport(AppKit)
        let checker = UITextChecker()
        let whole = NSRange(location: 0, length: word.utf16.count)
        #endif
        return varieties.contains { variety in
            #if canImport(AppKit)
            NSSpellChecker.shared.checkSpelling(
                of: word, startingAt: 0, language: variety, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil
            ).location == NSNotFound
            #else
            checker.rangeOfMisspelledWord(
                in: word, range: whole, startingAt: 0, wrap: false, language: variety
            ).location == NSNotFound
            #endif
        }
    }
}
#endif
