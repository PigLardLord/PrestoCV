// MARK: - Slots in a wording

/// A wording read as plain text, `{slot}` names and `{slot|one|other}` number slots, scanned over characters so that
/// the target needs no full Foundation.
enum SlotText {
    enum Piece: Equatable {
        case text(String)
        case slot(String)
        /// A slot whose answer is a number, followed by its noun: `one` after the number one, `other` after any other.
        case counted(String, one: String, other: String)
    }

    /// The pieces of a wording, or nil when a brace is left open, a slot is empty or nested, or a number slot is not
    /// written `{slot|one|other}` with one word of letters for each noun.
    static func pieces(of wording: String) -> [Piece]? {
        var pieces: [Piece] = []
        var text = ""
        var slot: String?
        for character in wording {
            switch (character, slot) {
            case ("{", nil):
                if !text.isEmpty { pieces.append(.text(text)) }
                text = ""
                slot = ""
            case ("}", .some(let inside)):
                guard let piece = slotPiece(inside) else { return nil }
                pieces.append(piece)
                slot = nil
            case ("{", .some), ("}", nil):
                return nil
            case (_, .some(let inside)):
                slot = inside + String(character)
            case (_, nil):
                text.append(character)
            }
        }
        guard slot == nil else { return nil }
        if !text.isEmpty { pieces.append(.text(text)) }
        return pieces
    }

    /// What is written between two braces: a slot name, or a name and two nouns split by `|`.
    private static func slotPiece(_ inside: String) -> Piece? {
        let parts = inside.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        switch parts.count {
        case 1:
            return parts[0].isEmpty ? nil : .slot(parts[0])
        case 3:
            let nouns = parts.dropFirst()
            guard !parts[0].isEmpty, nouns.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isLetter) }) else { return nil }
            return .counted(parts[0], one: parts[1], other: parts[2])
        default:
            return nil
        }
    }

    /// The names of the slots of a wording, number slots included, in order; empty when the wording cannot be read.
    static func slots(of wording: String) -> [String] {
        (pieces(of: wording) ?? []).compactMap { piece in
            switch piece {
            case .slot(let name), .counted(let name, _, _): name
            case .text: nil
            }
        }
    }

    /// The names of the number slots of a wording, in order; empty when the wording cannot be read.
    static func countedSlots(of wording: String) -> [String] {
        (pieces(of: wording) ?? []).compactMap { if case .counted(let name, _, _) = $0 { name } else { nil } }
    }

    /// The whole number an answer is, written with or without spaces around it; nil for any other answer.
    static func number(_ answer: String) -> Int? {
        Int(String(answer.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed()))
    }

    /// The noun after a number answer: `one` when the answer is the number one, written with or without spaces around
    /// it, `other` for any other answer.
    static func noun(after answer: String, one: String, other: String) -> String {
        number(answer) == 1 ? one : other
    }
}

// MARK: - Words in a text

extension SlotText {
    /// What a text outside the slots is made of, for the checks that read it word by word.
    enum Token: Equatable {
        /// A run of letters.
        case word(String)
        /// A digit from 0 to 9. Other numeric characters, such as the superscript of a unit, are not facts.
        case number(Character)
        /// A full stop, an exclamation mark, a question mark or a line break: the next word starts a sentence.
        case sentenceEnd
    }

    /// The tokens of a text, in order: words, numbers and sentence ends. Any other character only ends a word.
    static func tokens(of text: String) -> [Token] {
        var tokens: [Token] = []
        var word = ""
        for character in text + " " {
            if character.isLetter {
                word.append(character)
                continue
            }
            if !word.isEmpty {
                tokens.append(.word(word))
                word = ""
            }
            if character.isASCII, character.isNumber {
                tokens.append(.number(character))
            } else if character == "." || character == "!" || character == "?" || character.isNewline {
                tokens.append(.sentenceEnd)
            }
        }
        return tokens
    }
}
