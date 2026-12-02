// MARK: - Slots in a wording

/// A wording read as plain text and `{slot}` names, scanned over characters so that the target needs no full Foundation.
enum SlotText {
    enum Piece: Equatable {
        case text(String)
        case slot(String)
    }

    /// The pieces of a wording, or nil when a brace is left open or a slot is empty or nested.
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
            case ("}", .some(let name)):
                guard !name.isEmpty else { return nil }
                pieces.append(.slot(name))
                slot = nil
            case ("{", .some), ("}", nil):
                return nil
            case (_, .some(let name)):
                slot = name + String(character)
            case (_, nil):
                text.append(character)
            }
        }
        guard slot == nil else { return nil }
        if !text.isEmpty { pieces.append(.text(text)) }
        return pieces
    }

    /// The names of the slots of a wording, in order; empty when the wording cannot be read.
    static func slots(of wording: String) -> [String] {
        (pieces(of: wording) ?? []).compactMap { piece in
            if case .slot(let name) = piece { name } else { nil }
        }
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
