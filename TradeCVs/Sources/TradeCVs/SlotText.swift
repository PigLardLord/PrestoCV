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
