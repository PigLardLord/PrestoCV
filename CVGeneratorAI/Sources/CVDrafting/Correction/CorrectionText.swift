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
        /// Follows a full stop, a question or exclamation mark, a colon or a new line, or is the first of the text.
        let starts: Bool

        static func number(_ value: String, written: String, starts: Bool) -> Piece {
            Piece(key: value, word: written, exact: written, isNumber: true, isName: false, isCapital: false,
                  starts: starts)
        }
    }

    let pieces: [Piece]

    /// Reads a text. A slip people often make ("abit") is read as the words it stands for.
    init(_ text: String, in language: CorrectionLanguage) {
        let words = CorrectionWords.of(language)
        var raw: [Raw] = []
        for word in Self.split(text, atApostrophes: language == .french) {
            let key = Self.folded(word.text)
            guard let stands = words.slips[key] else {
                raw.append(Raw(text: word.text, key: key, starts: word.starts))
                continue
            }
            for (index, part) in stands.enumerated() {
                raw.append(Raw(text: part, key: part, starts: word.starts && index == 0))
            }
        }
        pieces = Self.pieces(raw, names: Self.names(in: raw, language: language), numbers: .of(language))
    }

    private struct Raw {
        let text: String
        let key: String
        let starts: Bool
    }

    private static func pieces(_ raw: [Raw], names: Set<Int>, numbers: WrittenNumbers) -> [Piece] {
        let keys = raw.map(\.key)
        var pieces: [Piece] = []
        var index = 0
        while index < raw.count {
            let word = raw[index]
            if word.text.first?.isWholeNumber == true {
                pieces.append(.number(digits(word.text), written: word.key, starts: word.starts))
            } else if let number = numbers.read(keys[index...]) {
                let written = keys[index..<index + number.count].joined()
                pieces.append(.number(String(number.value), written: written, starts: word.starts))
                index += number.count - 1
            } else {
                let isCapital = !word.starts && word.text.contains { $0.isUppercase }
                pieces.append(Piece(key: word.key, word: word.key, exact: plain(word.text), isNumber: false,
                                    isName: names.contains(index), isCapital: isCapital, starts: word.starts))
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

    /// Runs of letters and runs of digits, with whether a sentence starts there.
    private static func split(_ text: String, atApostrophes: Bool) -> [(text: String, starts: Bool)] {
        var words: [(text: String, starts: Bool)] = []
        var current = ""
        var starts = true
        let characters = Array(text)
        func close() {
            guard current.contains(where: { $0.isLetter || $0.isNumber }) else { return current = "" }
            words.append((current, starts))
            starts = false
            current = ""
        }
        for (index, character) in characters.enumerated() {
            let next = index + 1 < characters.count ? characters[index + 1] : " "
            if character.isLetter {
                if current.last?.isNumber == true { close() }
                current.append(character)
            } else if character.isNumber {
                if current.last?.isLetter == true { close() }
                current.append(character)
            } else if ".,".contains(character), current.last?.isNumber == true, next.isNumber {
                current.append(character)
            } else if "'’".contains(character), !atApostrophes {
                continue
            } else {
                close()
                if ".!?:\n".contains(character) { starts = true }
            }
        }
        close()
        return words
    }

    /// "1.200", "1,200" and "1200" are one number; so are "7.5" and "7,5".
    private static func digits(_ text: String) -> String {
        let parts = text.split { $0 == "." || $0 == "," }
        let isGrouped = parts.count > 1 && parts[0].count < 4 && parts.dropFirst().allSatisfy { $0.count == 3 }
        return parts.joined(separator: isGrouped ? "" : ".")
    }

    private static func plain(_ text: String) -> String {
        text.lowercased().filter { $0 != "'" && $0 != "’" }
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
