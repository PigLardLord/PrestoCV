/// The words that cannot end an item in the six languages: a conjunction, a preposition or an article ("and", "für",
/// "e", "y", "et", "com", "of the"). A line of pasted text that ends with one was cut by a PDF's wrap, and goes on in
/// the next line, whatever its case (#788).
///
/// Capitals are no evidence: a word in lower case counts, but a capital may make the same letters a name or a code.
/// "Das", "Do" and "An" end names, "MIT" and "DE" are an institute and a country's code, "Vitamin E" and "Plan B" end
/// whole items. So a word in title case counts only when no name ends with it, a word in capitals only when it is one
/// of the longer words no name or code is spelt like and the whole line is in capitals, and a word of one letter only
/// in lower case. Words that also end whole items are left out: "alle" (Italian "to the", German "für alle"), "die"
/// ("tool and die"), "uno" ("Arduino Uno"), "in" and "on" ("log in", "hands on").
enum JoiningWords {

    /// Whether the line ends with a word that cannot end an item.
    static func endLeavesOpen(_ line: String) -> Bool {
        guard let token = line.split(separator: " ").last else { return false }
        if token == "&" { return true }
        let word = String(token)
        let folded = word.folded
        guard joining.contains(folded) else { return false }
        if word == word.lowercased() { return true }
        let isTitle = word.first?.isUppercase == true && word.dropFirst() == word.dropFirst().lowercased()
        if isTitle { return titleSafe.contains(folded) || capitalsSafe.contains(folded) }
        return capitalsSafe.contains(folded) && !line.contains(where: \.isLowercase)
    }

    /// Conjunctions, prepositions and articles, by language: English, German, Italian, Spanish, French, Portuguese.
    private static let joining: Set<String> = Set([
        "and", "or", "with", "of", "for", "the", "a", "an", "to", "from", "into", "at", "by", "as", "via",
        "und", "oder", "mit", "für", "von", "vom", "zur", "zum", "zu", "der", "das", "des", "dem", "den", "ein", "eine",
        "einer", "eines", "einem", "einen", "bei", "im", "sowie", "über", "nach", "durch",
        "e", "ed", "o", "con", "per", "di", "del", "dello", "della", "dei", "degli", "delle", "da", "dal", "dallo",
        "dalla", "dai", "dagli", "dalle", "al", "allo", "alla", "ai", "agli", "nel", "nello", "nella", "nei", "negli",
        "nelle", "sul", "sullo", "sulla", "sui", "sugli", "sulle", "tra", "fra", "il", "lo", "la", "gli", "le", "un",
        "una", "presso", "su",
        "y", "u", "para", "por", "de", "en", "el", "los", "las", "sobre", "entre", "desde", "hacia",
        "et", "ou", "avec", "pour", "du", "à", "au", "aux", "les", "une", "sur", "dans", "par", "chez", "sans",
        "com", "do", "dos", "das", "em", "no", "na", "nos", "nas", "ao", "aos", "os", "as", "um", "uma", "pelo", "pela",
        "pelos", "pelas",
    ].map(\.folded))

    /// The joining words of three letters or more that no name or code is spelt like, which count in capitals too.
    private static let capitalsSafe: Set<String> = Set([
        "and", "with", "for", "the", "from", "into", "und", "oder", "für", "von", "vom", "zur", "zum", "der", "dem",
        "sowie", "über", "nach", "durch", "eine", "einer", "eines", "einem", "einen", "con", "della", "delle", "degli",
        "dello", "dalla", "dalle", "nella", "nelle", "presso", "para", "por", "sobre", "entre", "desde", "avec", "pour",
        "dans", "chez", "pela", "pelo",
    ].map(\.folded))

    /// The shorter joining words that count in title case: no name ends with them.
    private static let titleSafe: Set<String> = ["of", "or", "at", "by", "to", "mit", "bei", "ein"]
}
