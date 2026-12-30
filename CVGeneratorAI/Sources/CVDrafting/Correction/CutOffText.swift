/// Tells a text the person left in the middle of a sentence, by its last word alone and with no model.
///
/// A wrong notice on a good sentence costs trust, so each list holds only words that a sentence does not end with, as
/// people write it without accents too. Left out, for example: English and German prepositions, which close a sentence
/// ("people I work with", "ich arbeite mit"), "la" and "da" in Italian ("là", "dà"), "el" in Spanish ("con él").
public enum CutOffText {
    /// Whether `text` ends with a comma, or with no punctuation and a word that asks for another one.
    public static func isCutOff(_ text: String, in language: CorrectionLanguage) -> Bool {
        guard let end = text.lastIndex(where: { !$0.isWhitespace }) else { return false }
        let text = text[...end]
        if text.last == "," { return true }
        let words = text.split { $0.isWhitespace }.map(String.init)
        // A word in capitals is an abbreviation or a grade ("patente E"). One with a hyphen ("check-in") is not in a
        // list.
        guard let last = words.last?.replacing("’", with: "'") else { return false }
        let previous = words.count > 1 ? CorrectionText.folded(words[words.count - 2]) : ""
        if openPairs(language).contains(where: { $0.before.contains(previous) && $0.last.contains(last) }) {
            return true
        }
        guard open(language).contains(last) else { return false }
        guard words.count > 1 else { return true }
        if last == "in", loanVerbs.contains(previous) { return false }
        // "Patente a", "patente c e": a letter that is a grade.
        return last.count > 1 || !(previous.count == 1 || CorrectionWords.grades.contains(previous))
    }

    private static let loanVerbs: Set<String> = ["check", "log", "plug", "drop", "sign", "stand", "walk", "all"]

    /// Last words that close a sentence after most words, and not after these: "la" can be "là", "un" can stand alone
    /// ("j'en ai un"), "comme" can end a question. The words before are folded.
    private static func openPairs(_ language: CorrectionLanguage) -> [(before: Set<String>, last: Set<String>)] {
        switch language {
        case .english: [(["work", "worked", "working", "experience", "job", "employed"], ["as"])]
        case .italian: [
            (["di", "con", "per", "in", "a", "da"], ["una", "uno"]),
            (["lavoro", "lavorato", "lavoravo", "esperienza", "assunto", "assunta"], ["come"]),
        ]
        case .german: [(["mit", "in", "bei", "fur", "auf", "an", "von", "zu"],
                        ["dem", "den", "einer", "eine", "einen", "meinem", "meiner"])]
        case .french: [
            (["de", "a", "dans", "pour", "avec", "chez"], ["la", "un", "une"]),
            (["travaille", "travail", "travaillais", "experience", "embauche", "embauchee"], ["comme"]),
        ]
        case .spanish: [
            (["de", "a", "en", "con", "por", "para"], ["una"]),
            (["trabajo", "trabaje", "trabajaba", "trabajado", "experiencia"], ["como"]),
        ]
        case .portuguese: [
            (["com", "para", "por", "em", "de"], ["um", "uma", "a", "o", "as", "os"]),
            (["trabalho", "trabalhei", "trabalhava", "trabalhado", "experiencia"], ["como"]),
        ]
        }
    }

    private static func open(_ language: CorrectionLanguage) -> Set<String> {
        switch language {
        case .english: ["the", "a", "an", "and", "or", "but", "because", "during"]
        case .italian: [
            "il", "i", "gli", "le", "un", "di", "a", "in", "con", "per", "tra", "fra", "del", "dello", "della", "dei",
            "degli", "delle", "al", "allo", "alla", "ai", "agli", "alle", "dal", "dallo", "dalla", "dagli", "dalle",
            "nel", "nello", "nella", "nei", "negli", "nelle", "sul", "sullo", "sulla", "sui", "sugli", "sulle", "e",
            "ed", "ma", "oppure",
        ]
        case .german: ["der", "des", "einem", "für", "vom", "zum", "zur", "im", "am", "beim", "und", "oder", "sowie",
                       "als"]
        case .french: ["le", "les", "de", "des", "du", "au", "aux", "en", "dans", "chez", "par", "à", "et", "mais",
                       "d'un", "d'une"]
        case .spanish: [
            "la", "los", "las", "un", "de", "del", "al", "a", "en", "con", "por", "desde", "hasta", "y", "o", "pero",
        ]
        case .portuguese: [
            "de", "do", "dos", "no", "na", "nas", "num", "numa", "ao", "aos", "em", "com", "desde", "entre", "e", "ou",
            "mas",
        ]
        }
    }
}
