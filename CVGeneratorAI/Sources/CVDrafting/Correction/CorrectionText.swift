/// A text cut into the pieces the check of a correction compares: words and numbers, without punctuation.
struct CorrectionText {
    struct Piece: Equatable {
        /// The word in small letters without accents or apostrophes; a number's value, however it is written.
        let key: String
        /// The folded word a number was written with; the same as `key` for a word.
        let word: String
        /// The word in small letters, accents kept.
        let exact: String
        let isNumber: Bool
        let isName: Bool
        /// Has a capital where a sentence does not start.
        let isCapital: Bool
        /// The word as written, its apostrophes in one form.
        let text: String
        /// The signs between the word before and this one: everything but blanks, sentence punctuation, and the
        /// apostrophes and hyphens inside words.
        let signs: String
        /// Follows a full stop, a question or exclamation mark, a colon or a new line, or is the first of the text.
        let starts: Bool
        /// Follows a comma, or a semicolon or dots, which part words as a comma does.
        let hasComma: Bool
    }

    /// The signs after the last word.
    let lastSigns: String
    let pieces: [Piece]

    /// Reads a text. A slip people often make ("abit") is read as the words it stands for.
    init(_ text: String, in language: CorrectionLanguage) {
        let words = CorrectionWords.of(language)
        var raw: [Raw] = []
        let (split, lastSigns) = Self.split(text, atApostrophes: language == .french)
        for word in split {
            guard let stands = words.slips[word.key] else {
                raw.append(word)
                continue
            }
            for (index, part) in stands.enumerated() {
                raw.append(Raw(text: part, starts: word.starts && index == 0, signs: index == 0 ? word.signs : "",
                               hasComma: index == 0 && word.hasComma))
            }
        }
        self.lastSigns = lastSigns
        pieces = Self.pieces(raw, names: Self.names(in: raw, language: language), numbers: .of(language))
    }

    private struct Raw {
        let text: String
        let key: String
        let starts: Bool
        let signs: String
        let hasComma: Bool

        init(text: String, starts: Bool, signs: String, hasComma: Bool) {
            self.text = text
            key = CorrectionText.folded(text)
            self.starts = starts
            self.signs = signs
            self.hasComma = hasComma
        }

        func piece(key: String, word: String, exact: String, isNumber: Bool, isName: Bool = false,
                   isCapital: Bool = false, signs: String? = nil) -> Piece {
            Piece(key: key, word: word, exact: exact, isNumber: isNumber, isName: isName, isCapital: isCapital,
                  text: text, signs: signs ?? self.signs, starts: starts, hasComma: hasComma)
        }
    }

    private static func pieces(_ raw: [Raw], names: Set<Int>, numbers: WrittenNumbers) -> [Piece] {
        let keys = raw.map(\.key)
        // "Venti, cinque" are two numbers.
        let phraseEnd = { (start: Int) in raw[(start + 1)...].firstIndex(where: \.hasComma) ?? raw.count }
        var pieces: [Piece] = []
        var index = 0
        while index < raw.count {
            let word = raw[index]
            if word.text.first?.isWholeNumber == true {
                pieces.append(word.piece(key: digits(word.text), word: word.key, exact: word.key, isNumber: true))
            } else if let number = numbers.read(keys[index..<phraseEnd(index)]) {
                let written = keys[index..<index + number.count].joined()
                let signs = raw[index..<index + number.count].map(\.signs).joined()
                pieces.append(word.piece(key: String(number.value), word: written, exact: written, isNumber: true,
                                         signs: signs))
                index += number.count - 1
            } else {
                let isCapital = !word.starts && word.text.contains { $0.isUppercase }
                pieces.append(word.piece(key: word.key, word: word.key, exact: plain(word.text), isNumber: false,
                                         isName: names.contains(index), isCapital: isCapital))
            }
            index += 1
        }
        return pieces
    }

    /// The words that are names as far as their letters tell. German writes every noun with a capital, so there a name
    /// is a run of capitals right after a word that introduces one ("bei Holzbau Rieder").
    private static func names(in raw: [Raw], language: CorrectionLanguage) -> Set<Int> {
        let introducing: Set<String> = ["bei", "firma", "in", "nach", "aus", "von", "mit", "namens"]
        var names: Set<Int> = []
        for (index, word) in raw.enumerated() {
            let isCapital = word.text.contains { $0.isUppercase }
            if word.text.dropFirst().contains(where: \.isUppercase) {
                names.insert(index)
            } else if isCapital, !word.starts, language != .german {
                names.insert(index)
            } else if isCapital, language == .german, index > 0,
                      names.contains(index - 1) || introducing.contains(raw[index - 1].key) {
                names.insert(index)
            }
        }
        // English writes "I" with a capital anywhere.
        return language == .english ? names.filter { !["i", "im", "ive", "id"].contains(raw[$0].key) } : names
    }

    /// Runs of letters and runs of digits, each with whether a sentence starts there and the signs before it, and the
    /// signs at the end.
    private static func split(_ text: String, atApostrophes: Bool) -> (words: [Raw], lastSigns: String) {
        var words: [Raw] = []
        var current = ""
        var starts = true
        var signs = ""
        var hasComma = false
        let characters = Array(text)
        func close() {
            guard !current.isEmpty else { return }
            words.append(Raw(text: current, starts: starts, signs: signs, hasComma: hasComma))
            starts = false
            signs = ""
            hasComma = false
            current = ""
        }
        for (index, character) in characters.enumerated() {
            let last = index > 0 ? characters[index - 1] : " "
            let next = index + 1 < characters.count ? characters[index + 1] : " "
            if character.isLetter {
                if current.last?.isNumber == true { close() }
                current.append(character)
            } else if character.isNumber {
                if current.last?.isLetter == true { close() }
                current.append(character)
            } else if ".,".contains(character), current.last?.isNumber == true, next.isNumber {
                current.append(character)
            } else if apostrophes.contains(character), last.isLetter || (next.isLetter && "'’".contains(character)) {
                if !current.isEmpty, next.isLetter {
                    if atApostrophes { close() } else { current.append("'") }
                }
            } else {
                close()
                let joins = character == "-" && last.isLetter && next.isLetter
                if !joins, !character.isWhitespace, !isPunctuation(character, last: last, next: next) {
                    signs.append(character)
                }
                if ",;…".contains(character) { hasComma = true }
                if ".!?:\n".contains(character) { starts = true }
            }
        }
        close()
        return (words, signs)
    }

    /// As people type an apostrophe or, after a letter, an accent.
    private static let apostrophes: Set<Character> = ["'", "’", "`", "´"]

    /// What is no sign of its own: commas and sentences are judged apart. A question mark is a sign: it takes back what
    /// the person says. So are a stop or a colon inside a word ("node.js"), and a stop or a comma that begins a number
    /// (".5").
    private static func isPunctuation(_ character: Character, last: Character, next: Character) -> Bool {
        switch character {
        case ",": !next.isNumber || !last.isWhitespace
        case ".": !(last.isLetter && next.isLetter) && !(last.isWhitespace && next.isNumber)
        case ":": !(last.isLetter && next.isLetter)
        case ";", "!", "¡", "…": true
        default: false
        }
    }

    /// "1.200", "1,200" and "1200" are one number; so are "7.5" and "7,5".
    private static func digits(_ text: String) -> String {
        let parts = text.split { $0 == "." || $0 == "," }
        let isGrouped = parts.count > 1 && parts[0].count < 4 && parts.dropFirst().allSatisfy { $0.count == 3 }
        return parts.joined(separator: isGrouped ? "" : ".")
    }

    private static func plain(_ text: String) -> String {
        text.lowercased().filter { !apostrophes.contains($0) }
    }

    static func folded(_ text: String) -> String {
        var folded = ""
        for character in plain(text) {
            switch character {
            case "à", "á", "â", "ã", "ä": folded += "a"
            case "è", "é", "ê", "ë": folded += "e"
            case "ì", "í", "î", "ï": folded += "i"
            case "ò", "ó", "ô", "õ", "ö": folded += "o"
            case "ù", "ú", "û", "ü": folded += "u"
            case "ñ": folded += "n"
            case "ç": folded += "c"
            case "ß": folded += "ss"
            case "œ": folded += "oe"
            case "æ": folded += "ae"
            default: folded.append(character)
            }
        }
        return folded
    }
}
