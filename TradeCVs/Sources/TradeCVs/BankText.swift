// MARK: - The text rule of the phrase bank

/// The one rule on the words of a file of the bank (ADR 0048, section 5), so that whoever makes, signs or reads a file
/// refuses the same ones. It names what a text may hold, never what it may not.
enum BankText {
    /// The most characters of a wording or a name.
    static let maximumCharacters = 300
    /// The most characters of an id or a token.
    static let maximumIdentifierCharacters = 64

    /// Why a name or a wording without gaps is refused, or nil when it may be shown.
    static func fault(of text: String) -> String? {
        if text.allSatisfy(\.isWhitespace) { return "the text is blank" }
        if text.count > maximumCharacters { return "the text has more than \(maximumCharacters) characters" }
        if text.first?.isWhitespace == true || text.last?.isWhitespace == true {
            return "the text starts or ends with a space"
        }
        if let scalar = text.unicodeScalars.first(where: { !isAllowed($0) }) {
            return "the character U+\(String(scalar.value, radix: 16, uppercase: true)) is not allowed"
        }
        return holdsAddress(text) ? "the text reads as an address" : nil
    }

    /// Why a wording is refused: its braces cannot be read, a gap is no identifier, or the text breaks the rule when
    /// each gap holds a letter or a digit.
    static func fault(ofWording wording: String) -> String? {
        if wording.count > maximumCharacters { return "the text has more than \(maximumCharacters) characters" }
        guard let pieces = SlotText.pieces(of: wording) else { return "a gap cannot be read" }
        guard SlotText.slots(of: wording).allSatisfy(isIdentifier) else { return "a gap's token is not an identifier" }
        for value in ["a", "1"] {
            let filled = pieces.map { piece in
                switch piece {
                case .text(let text): text
                case .slot: value
                case .counted(_, let one, let other): "\(value) \(one) \(other)"
                }
            }
            if let fault = fault(of: filled.joined()) { return fault }
        }
        return nil
    }

    /// Letters of the Latin script written as one scalar, digits, the space, the no-break spaces of French and the
    /// punctuation of the markets. No combining mark is among them, so an allowed text is always in NFC.
    private static func isAllowed(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar {
        case "a"..."z", "A"..."Z", "0"..."9", " ", "\u{A0}", "\u{202F}": true
        case "\u{D7}", "\u{F7}": false
        case "\u{C0}"..."\u{17F}", "\u{218}"..."\u{21B}", "\u{1E9E}", "\u{AA}", "\u{BA}": true
        default: punctuation.contains(scalar)
        }
    }

    private static let punctuation = Set(".,;:!?¡¿…'’‘‚\"“”„«»‹›()/-–—&+%°·#²³€£".unicodeScalars)

    /// `www.`, `://`, or a dot between two letters or digits, `1.º` too: an address reads `º` as an o. An at sign is no
    /// allowed character.
    private static func holdsAddress(_ text: String) -> Bool {
        let characters = Array(text.lowercased())
        for (index, character) in characters.enumerated() {
            let after = characters[index...]
            if after.starts(with: "://") || after.starts(with: "www.") { return true }
            guard character == ".", index > 0, let next = after.dropFirst().first else { continue }
            if isLetterOrDigit(characters[index - 1]), isLetterOrDigit(next) { return true }
        }
        return false
    }

    /// The degree sign too, which looks like the `º` that an address reads as an o.
    private static func isLetterOrDigit(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "°"
    }

    // MARK: Ids, tokens and sources

    /// An id or a token: lowercase ASCII letters and digits, with single dots or hyphens between them.
    static func isIdentifier(_ value: String) -> Bool {
        guard value.utf8.count <= maximumIdentifierCharacters else { return false }
        return value.split(omittingEmptySubsequences: false) { $0 == "." || $0 == "-" }.allSatisfy { part in
            !part.isEmpty && part.unicodeScalars.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) }
        }
    }

    /// Whether `value` is written as `pattern`, where `0` stands for any digit and `A` for any capital letter.
    static func matches(_ value: String, _ pattern: String) -> Bool {
        let scalars = Array(value.unicodeScalars), expected = Array(pattern.unicodeScalars)
        return scalars.count == expected.count && zip(scalars, expected).allSatisfy { scalar, sign in
            switch sign {
            case "0": ("0"..."9").contains(scalar)
            case "A": ("A"..."Z").contains(scalar)
            default: scalar == sign
            }
        }
    }

    /// Whether `value` is `prefix` followed by a UUID in lowercase.
    static func isUUID(_ value: String, after prefix: String) -> Bool {
        guard value.hasPrefix(prefix) else { return false }
        let parts = value.dropFirst(prefix.count).split(separator: "-", omittingEmptySubsequences: false)
        return parts.map(\.unicodeScalars.count) == [8, 4, 4, 4, 12] && parts.allSatisfy { part in
            part.unicodeScalars.allSatisfy { ("0"..."9").contains($0) || ("a"..."f").contains($0) }
        }
    }
}
