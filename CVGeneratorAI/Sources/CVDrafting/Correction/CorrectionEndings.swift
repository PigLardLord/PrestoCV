/// The endings that tell who does a thing and when: a correction that changes one tells another fact ("leggo", I read;
/// "leggi", you read).
struct CorrectionEndings: Sendable {
    /// Endings of a past: a word may not gain or lose one.
    let past: [String]
    /// Last vowels that stand for another person, time or gender when they change, without a final "s".
    let vowels: [Set<Character>]
    /// Pairs of whole endings, accents kept.
    let pairs: [(String, String)]

    static func of(_ language: CorrectionLanguage) -> CorrectionEndings {
        switch language {
        case .english:
            CorrectionEndings(past: ["ed"], vowels: [], pairs: [])
        case .italian:
            CorrectionEndings(past: ["avo", "evo", "ivo", "ava", "eva", "iva", "avamo", "evamo", "ivamo", "avano",
                                     "evano", "ivano"],
                              vowels: [["o", "i"], ["o", "a"], ["o", "e"], ["a", "i"]],
                              pairs: [("o", "ò"), ("iste", "isti")])
        case .german:
            CorrectionEndings(past: ["te", "ten"], vowels: [], pairs: [])
        case .french:
            CorrectionEndings(past: ["ais", "ait", "aient"], vowels: [], pairs: [("e", "é"), ("es", "és")])
        case .spanish:
            CorrectionEndings(past: ["aba", "abas", "abamos", "aban"],
                              vowels: [["o", "a"], ["o", "e"], ["a", "e"]],
                              pairs: [("o", "ó"), ("ara", "ará"), ("era", "erá"), ("iera", "ierá"), ("ira", "irá")])
        case .portuguese:
            CorrectionEndings(past: ["ava", "avas", "avamos", "avam"],
                              vowels: [["o", "a"], ["o", "e"], ["a", "e"]],
                              pairs: [("o", "ou"), ("a", "ou"), ("amos", "ámos"), ("ara", "ará"), ("era", "erá"),
                                      ("ira", "irá")])
        }
    }

    /// Whether `new` tells another person, time or gender than `old`, two spellings of one word otherwise.
    func differ(_ old: CorrectionText.Piece, _ new: CorrectionText.Piece) -> Bool {
        let isPast = { (word: String) in past.contains { word.hasSuffix($0) } }
        let gainsPast = past.contains { old.key + $0 == new.key || new.key + $0 == old.key }
        if isPast(old.key) != isPast(new.key) || gainsPast { return true }
        if let last = Self.vowel(old.key), let other = Self.vowel(new.key), last != other,
           vowels.contains([last, other]) { return true }
        return tellAnother(old, new)
    }

    /// Whether the accents alone tell another time: "lavoro" and "lavorò", "trabajé" and "trabaje".
    func tellAnother(_ old: CorrectionText.Piece, _ new: CorrectionText.Piece) -> Bool {
        if old.key == new.key, let last = old.exact.last, last != new.exact.last,
           CorrectionText.folded(String(last)) != String(last) { return true }
        return pairs.contains { one, two in
            (old.exact.hasSuffix(one) && new.exact.hasSuffix(two) && !old.exact.hasSuffix(two))
                || (old.exact.hasSuffix(two) && new.exact.hasSuffix(one) && !new.exact.hasSuffix(two))
        }
    }

    private static func vowel(_ word: String) -> Character? {
        (word.hasSuffix("s") ? word.dropLast() : word[...]).last
    }
}
