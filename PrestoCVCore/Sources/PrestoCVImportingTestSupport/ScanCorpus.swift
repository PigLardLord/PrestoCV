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
    /// passes it: this reads the CV that came out. A value quoted from the text must occur in those words, its pieces split
    /// at spaces and commas, as the readers join a value's spans; a value a rule read, such as a period, must have its
    /// quoted text and its years there.
    public static func problems(ofReading result: ImportResult, recognized pages: [ExtractedPage]) -> [String] {
        let read = pages.flatMap(\.words).map(\.text).joined(separator: " ").lowercased()
        let unspaced = String(read.filter { !$0.isWhitespace })
        func isRead(_ text: String) -> Bool {
            let pieces = text.lowercased().split { $0.isWhitespace || $0 == "," }
            return !pieces.isEmpty && pieces.allSatisfy { read.contains($0) || unspaced.contains($0) }
        }
        var problems: [String] = []
        if read.isEmpty || result.document.text.isEmpty { problems.append("no text was read") }
        if result.cv.person.name == nil { problems.append("no name was read") }
        if !result.ungrounded.isEmpty { problems.append("values the final gate refused: \(result.ungrounded)") }
        for field in result.cv.fields where !field.spans.isEmpty {
            let quoted = result.document.text(of: field.spans, joinedBy: " ")
            if !isRead(quoted) {
                problems.append("\(field.path): its text \"\(quoted)\" is not in what the recognizer read")
            } else if field.reading == nil, !isRead(field.value) {
                problems.append("\(field.path): \"\(field.value)\" is not in what the recognizer read")
            } else if field.reading != nil, let year = years(in: field.value).first(where: { !read.contains($0) }) {
                problems.append("\(field.path): the year \(year) of \"\(field.value)\" is not in what the recognizer read")
            }
        }
        return problems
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
