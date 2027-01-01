import CVDesignCatalog

/// An entry's description in the form the design names (`DescriptionForm`): one paragraph for each of its lines, which are
/// not blank.
struct DescriptionMarkup {
    let lines: [String]
    let form: DescriptionForm

    /// What the base style adds for the form: a line's second row starts under its words, not under the bullet.
    static func style(for form: DescriptionForm) -> String {
        switch form {
        case .paragraphs: ""
        case .bulleted: ".cv-entry-item{padding-left:10pt}.cv-entry-bullet{display:inline-block;width:10pt;margin-left:-10pt}"
        }
    }

    var html: [HTML] {
        let isList = form == .bulleted && lines.count > 1
        let numbered = isList ? Self.numbered(lines) : []
        return lines.enumerated().map { index, line in
            guard isList, !numbered.contains(index), !Self.startsWithSign(line) else {
                return el(.p, "cv-entry-description", [], [.text(line)])
            }
            let bullet = el(.span, "cv-entry-bullet", [], [.bullet])
            return el(.p, "cv-entry-description cv-entry-item", [], [bullet, .text(line)])
        }
    }

    /// Whether the line starts with a sign of a list, which is a part of the person's text: the line prints as it was
    /// typed in every design, and the drawn bullet is left out. The signs are told by their kind, since people paste
    /// many ("✓", "➢", "■"): one parted from the words by a space, or a tick or a dash on a letter ("-Filing").
    private static func startsWithSign(_ line: String) -> Bool {
        let text = line.drop(while: \.isWhitespace), rest = text.dropFirst()
        guard let sign = text.first, let next = rest.first,
              let kind = sign.unicodeScalars.first?.properties.generalCategory else { return false }
        if "•‣◦▪●".contains(sign) { return true }
        if next.isLetter { return "-–*".contains(sign) || kind == .otherSymbol }
        guard next.isWhitespace else { return false }
        return switch kind {
        case .dashPunctuation, .otherSymbol, .finalPunctuation: true
        // "+ 20 % sales" and "> 50 guests" start with an amount
        case .mathSymbol: rest.first { !$0.isWhitespace }?.isNumber == false
        default: "*·".contains(sign)
        }
    }

    /// The lines that start with their number in a list: "1.", "1)", "(1)" or "a)", counted from the first. Any other
    /// number is a word of its line, as in "24. Dezember" and "1. Vorsitzender". Lines without one may stand between.
    private static func numbered(_ lines: [String]) -> Set<Int> {
        var found = Set<Int>(), list: [Int] = []
        func close() {
            if list.count > 1 { found.formUnion(list) }
            list = []
        }
        for (index, line) in lines.enumerated() {
            guard let number = number(of: line) else { continue }
            if number != list.count + 1 { close() }
            if number == list.count + 1 { list.append(index) }
        }
        close()
        return found
    }

    /// The number a line starts with, a letter's being its place in the alphabet.
    private static func number(of line: String) -> Int? {
        let text = line.drop(while: \.isWhitespace)
        guard let mark = text.prefixMatch(of: /\(?(?:([0-9]{1,2})(?:\.?\)|\.)|([a-z])\))(?![0-9])/) else { return nil }
        if let digits = mark.1 { return Int(digits) }
        return mark.2?.unicodeScalars.first.map { Int($0.value) - 96 }
    }
}
