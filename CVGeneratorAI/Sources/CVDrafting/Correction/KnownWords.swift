/// What a language's dictionary says about single words. The check of a correction uses it so that no word the person
/// may have meant is replaced by another (ADR 0047).
public protocol KnownWords: Sendable {
    /// Those of `words` the language has, written exactly like this, capitals and accents included; nil when the
    /// device has no dictionary of the language. When in doubt, a word is known: a known word is not respelled.
    func known(among words: Set<String>, in language: CorrectionLanguage) async -> Set<String>?

    /// The spellings the dictionary offers for a word it does not have, the likeliest first, in one list for each
    /// variety of the language it holds; the word is in small letters. Empty when it has none to offer.
    ///
    /// The order is the dictionary's opinion of the moment: the system's checker changes it from one run to the next.
    func guesses(for word: String, in language: CorrectionLanguage) async -> [[String]]
}

/// The answers of a dictionary about the words of one correction.
struct Lexicon {
    /// Nil without a dictionary: then every word counts as known.
    let known: Set<String>?
    /// The spellings the dictionary offers for each unknown word of the person, in one list for each variety.
    var guesses: [String: [[String]]] = [:]

    /// Whether the language has the word, however its first letter is written.
    func has(_ word: String) -> Bool {
        guard let known else { return true }
        return Self.forms(of: word).contains(where: known.contains)
    }

    /// Whether the language has the word in small letters, so not as a name alone.
    func hasInSmallLetters(_ word: String) -> Bool { known?.contains(word.lowercased()) ?? true }

    /// Whether a variety offers the spelling first, and none offers another one as near to the word or nearer. The
    /// order alone does not do: the system's checker puts "abnormal" before "a normal" while its language model loads.
    func offers(_ spelling: String, for word: String, in language: CorrectionLanguage) -> Bool {
        let spelling = spelling.lowercased()
        let lists = guesses[word, default: []].map { $0.map { $0.lowercased() } }
        guard lists.contains(where: { $0.first == spelling }) else { return false }
        let nearness = Spelling.Nearness(of: spelling, to: word, in: language)
        return lists.joined().allSatisfy {
            $0 == spelling || nearness < Spelling.Nearness(of: $0, to: word, in: language)
        }
    }

    static func forms(of word: String) -> Set<String> {
        let small = word.lowercased()
        return [word, small, small.prefix(1).uppercased() + small.dropFirst()]
    }
}
