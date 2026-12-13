public import PrestoCVImporting

/// What the scans of the synthetic corpus must give (#167), for the two tests that read them: the Linux table, from the
/// layouts recorded on a Mac, and the Vision adapter's contract test, from the PDFs. Both take the outcomes and the check
/// of a scan that must be read from here, so that they cannot drift apart.
public enum ScanCorpus {
    /// What `scans/index.json` says a scan must give: `cv`, the fields of the fixture it was drawn from; `read`, an import
    /// without failure whose fields are not compared, as the words of a degraded scan can come out wrong (#677); `noText`,
    /// nothing to read.
    public static let outcomes: Set<String> = ["cv", "read", "noText"]

    /// What is wrong with the import of a scan that must be read, given the pages the recognizer read on it: no text read,
    /// no name, a value refused by the final gate, or a value that is not in the words the recognizer read. Empty when the
    /// scan was read into a CV with nothing invented. The final gate drops what its spans do not ground, so an empty CV
    /// passes it: this reads the CV that came out.
    ///
    /// Each span a value quotes must stand whole, between whole words, in the words the recognizer read: in its order,
    /// or with its lines in their places on the page, top to bottom and left to right, as its order of lines is not the
    /// reading order (it read the last line of it-marco's summary before its first). A value quoted from the text must
    /// be its spans' text, and a value a rule read, such as a period, must have its years in those words. A value of
    /// several spans, a Europass label and its value, is found span by span. A word the CV wraps after a hyphen, as a
    /// web address, is found when the recognizer read its first part at the end of a line and the rest at the start of
    /// the next (#686): the import joins the two at the hyphen, as fr-camille-linkedin's link once a tall line no
    /// longer mixes its two lines (#687).
    public static func problems(ofReading result: ImportResult, recognized pages: [ExtractedPage]) -> [String] {
        let words = normalised(pages.flatMap(\.words).map(\.text).joined(separator: " "))
        let placed = normalised(linesInPlace(pages).joined(separator: " "))
        let wrapped = normalised(wordsWrappedAtHyphens(pages))
        var problems: [String] = []
        if words.isEmpty || result.document.text.isEmpty { problems.append("no text was read") }
        if result.cv.person.name == nil { problems.append("no name was read") }
        if !result.ungrounded.isEmpty { problems.append("values the final gate refused: \(result.ungrounded)") }
        for field in result.cv.fields where !field.spans.isEmpty {
            let quoted = field.spans.map { result.document.text(of: $0) }
            let isRead = { (quote: String) in
                [words, placed, wrapped].contains { contains($0, whole: normalised(quote)) }
            }
            if let missing = quoted.first(where: { !isRead($0) }) {
                problems.append("\(field.path): its text \"\(missing)\" is not, whole, in what the recognizer read")
            } else if field.reading == nil, normalised(field.value) != normalised(quoted.joined(separator: " ")) {
                problems.append("\(field.path): \"\(field.value)\" is not the text it quotes, \(quoted)")
            } else if field.reading != nil, let year = years(in: field.value).first(where: { !words.contains($0) }) {
                problems.append("\(field.path): the year \(year) of \"\(field.value)\" is not in what the recognizer read")
            }
        }
        return problems
    }

    /// The lines the recognizer read, each its words in its order, the lines of each page by their top and then their left.
    private static func linesInPlace(_ pages: [ExtractedPage]) -> [String] {
        pages.flatMap { page in
            let lines = Dictionary(grouping: page.words.indices) { page.words[$0].recognizedLine ?? -1 - $0 }
            return lines.values
                .map { indices in (words: indices.map { page.words[$0] }, first: indices.min() ?? 0) }
                .sorted { a, b in
                    let (top, otherTop) = (a.words.map(\.frame.y).min() ?? 0, b.words.map(\.frame.y).min() ?? 0)
                    if top != otherTop { return top < otherTop }
                    let (left, otherLeft) = (a.words.map(\.frame.x).min() ?? 0, b.words.map(\.frame.x).min() ?? 0)
                    return left != otherLeft ? left < otherLeft : a.first < b.first
                }
                .map { $0.words.map(\.text).joined(separator: " ") }
        }
    }

    /// The words the recognizer read, in its order, a word that ends in a hyphen run into the next with no space when the
    /// next line continues it: the word is longer than the hyphen, and the next line starts under it, no further left
    /// than its line and no further right than its end, as a wrapped line does. "2019 -" and "2021", or "Sales-" and a
    /// "Manager" that opens a line of another column, stay apart.
    private static func wordsWrappedAtHyphens(_ pages: [ExtractedPage]) -> String {
        pages.map { page in
            let lineStarts = Dictionary(
                page.words.compactMap { word in word.recognizedLine.map { ($0, word.frame.x) } }, uniquingKeysWith: min
            )
            return zip(page.words, page.words.dropFirst()).reduce(page.words.first?.text ?? "") { text, pair in
                let (word, next) = pair
                let left = word.recognizedLine.flatMap { lineStarts[$0] } ?? word.frame.x
                let wraps = word.recognizedLine != next.recognizedLine && word.text.count > 1 && word.text.hasSuffix("-")
                    && next.frame.y > word.frame.y
                    && (left - word.frame.height / 2...word.frame.maxX).contains(next.frame.x)
                return text + (wraps ? "" : " ") + next.text
            }
        }.joined(separator: " ")
    }

    /// Whether `piece` stands in `text` with no letter or digit right before or after it: "di" is not in "Edificio", and
    /// "2016" is in "2016(1".
    private static func contains(_ text: String, whole piece: String) -> Bool {
        guard !piece.isEmpty else { return false }
        func isWordCharacter(_ character: Character?) -> Bool { character.map { $0.isLetter || $0.isNumber } ?? false }
        var start = text.startIndex
        while start < text.endIndex {
            if text[start...].hasPrefix(piece) {
                let end = text.index(start, offsetBy: piece.count)
                let before = start == text.startIndex ? nil : text[text.index(before: start)]
                if !isWordCharacter(before) && !isWordCharacter(end == text.endIndex ? nil : text[end]) { return true }
            }
            start = text.index(after: start)
        }
        return false
    }

    /// The text with each run of spaces, line breaks and commas as one space, and none at its ends: the readers join a
    /// value's spans by a space, a line break or a comma and a space, and a word read with its comma ("S.r.l.,") stands
    /// in a value without it. Letters keep their case, as the import keeps the recognizer's.
    private static func normalised(_ text: String) -> String {
        text.split { $0.isWhitespace || $0 == "," }.joined(separator: " ")
    }

    /// The runs of four digits in a value a rule read: the years of a period or of a certification.
    private static func years(in value: String) -> [String] {
        var years: [String] = []
        var digits = ""
        for character in value + " " {
            if character.isASCII && character.isNumber {
                digits.append(character)
            } else {
                if digits.count == 4 { years.append(digits) }
                digits = ""
            }
        }
        return years
    }
}
