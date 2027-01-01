/// The text read back from a PDF, with the names that a reader cut in two put together again (#469).
///
/// A name that wraps beside its date is read back line by line: "Safety", "2008", "course". The date moves behind the rest
/// of the name, and nothing else changes: words only move, so nothing the PDF lacks is found. The cut must be between two
/// words of the name, and what stands in it must be one other text of the document, up to the end of its line.
struct InterruptedNames {
    private struct Word { let text: String; var endsLine: Bool }
    private var words: [Word]
    private let dates: Set<[String]>

    /// The most words of a date: "03/2019 – Present".
    private static let dateWords = 3

    init(in pdfText: String, of textNodes: [String]) {
        words = pdfText.split(whereSeparator: \.isNewline).flatMap { line in
            let texts = Self.words(String(line))
            return texts.enumerated().map { Word(text: $0.element, endsLine: $0.offset == texts.count - 1) }
        }
        dates = Set(textNodes.map(Self.words).filter { (1...Self.dateWords).contains($0.count) })
    }

    /// The text, with each of `names` whole wherever one date interrupts it.
    func rejoined(_ names: [String]) -> String {
        var copy = self
        for name in names.map(Self.words) where name.count > 1 {
            for start in copy.words.indices { copy.rejoin(name, at: start) }
        }
        return copy.words.map { $0.text + ($0.endsLine ? "\n" : " ") }.joined()
    }

    private mutating func rejoin(_ name: [String], at start: Int) {
        let whole = zip(name, words[start...]).prefix { $0 == $1.text }.count
        for cut in stride(from: min(whole, name.count - 1), to: 0, by: -1) {
            for length in 1...Self.dateWords {
                let date = start + cut, rest = date + length, end = start + name.count + length
                guard end <= words.count, words[rest - 1].endsLine, dates.contains(words[date..<rest].map(\.text)),
                      words[rest..<end].map(\.text) == Array(name[cut...]) else { continue }
                let moved = words[date..<rest]
                words.replaceSubrange(date..<end, with: words[rest..<end] + moved)
                words[end - length - 1].endsLine = true
                return
            }
        }
    }

    private static func words(_ text: String) -> [String] {
        DocumentCompleteness.folded(text).split(whereSeparator: \.isWhitespace).map(String.init)
    }
}
