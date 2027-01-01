import CVDesignCatalog

/// An entry's description in the form the design names (`DescriptionForm`): one paragraph for each of its lines, which are
/// not blank.
struct DescriptionMarkup {
    let lines: [String]
    let form: DescriptionForm

    /// The signs that only start a line of a list, with or without a space after them. A mark is a part of the person's
    /// text, as a number is: the line prints as it was typed in every design, and the drawn bullet is left out.
    private static let bullets: Set<Character> = ["•", "◦", "▪", "‣", "●"]
    /// The signs that start one before a letter: "-5% of waste" starts with a number.
    private static let dashes: Set<Character> = ["-", "–", "*"]
    /// The signs that start one only before a space.
    private static let others: Set<Character> = ["—", "·"]

    /// What the base style adds for the form: a line's second row starts under its words, not under the bullet.
    static func style(for form: DescriptionForm) -> String {
        switch form {
        case .paragraphs: ""
        case .bulleted: ".cv-entry-item{padding-left:10pt}.cv-entry-bullet{display:inline-block;width:10pt;margin-left:-10pt}"
        }
    }

    var html: [HTML] {
        let isList = form == .bulleted && lines.count > 1
        return lines.map { line in
            isList && !Self.hasMark(line)
                ? el(.p, "cv-entry-description cv-entry-item", [], [el(.span, "cv-entry-bullet", [], [.bullet]), .text(line)])
                : el(.p, "cv-entry-description", [], [.text(line)])
        }
    }

    /// Whether the line starts as one of a list: with a sign, or with its number ("1. Filing").
    private static func hasMark(_ line: String) -> Bool {
        let text = line.drop(while: \.isWhitespace)
        guard let first = text.first else { return false }
        if bullets.contains(first) { return true }
        if let next = text.dropFirst().first, dashes.union(others).contains(first) {
            return next.isWhitespace || (dashes.contains(first) && next.isLetter)
        }
        return text.prefixMatch(of: /[0-9]{1,2}\.(?![0-9])/) != nil
    }
}
