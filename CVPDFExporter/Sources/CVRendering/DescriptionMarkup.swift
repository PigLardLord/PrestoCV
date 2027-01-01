import CVDesignCatalog

/// An entry's description in the form the design names (`DescriptionForm`): one paragraph for each of its lines, which are
/// not blank.
struct DescriptionMarkup {
    let lines: [String]
    let form: DescriptionForm

    /// The signs a person starts a line of a list with. A line that has one keeps it and gets no bullet.
    private static let marks: Set<Character> = ["•", "-", "–", "—", "*", "·"]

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

    /// A mark and a space: "-5% of waste" and "*Nota" start with a word.
    private static func hasMark(_ line: String) -> Bool {
        let text = line.drop(while: \.isWhitespace)
        return text.first.map(marks.contains) == true && text.dropFirst().first?.isWhitespace == true
    }
}
