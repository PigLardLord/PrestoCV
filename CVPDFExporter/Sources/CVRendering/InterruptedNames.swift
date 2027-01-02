/// The text read back from a PDF, with the names that a reader cut in two put together again (#469).
///
/// A name that wraps beside its date is read back line by line: "Safety", "2008", "course". The date moves behind the rest
/// of the name, and nothing else changes: words only move, pictures with them, so nothing the PDF lacks is found. The cut
/// must be between two words of the name, and what stands in it must be one other text of the document, up to the end of
/// its line.
struct InterruptedNames {
    /// A word as the PDF has it, and the number of the word it is compared as.
    private struct Word { let text: Substring, number: Int; var endsLine: Bool }
    private var words: [Word] = []
    private var numbers: [[Unicode.Scalar]: Int] = [:]
    private var dates: Set<[Int]> = []

    /// The most words of a date: "03/2019 – Present".
    private static let dateWords = 3

    /// `form` is the one `texts` are in.
    init(in pdfText: String, of texts: [ReadBackText], form: (String) -> ReadBackText) {
        for line in pdfText.split(whereSeparator: \.isNewline) {
            for word in line.split(whereSeparator: \.isWhitespace) {
                let number = number(of: form(String(word)).words.joined().joined())
                words.append(Word(text: word, number: number, endsLine: false))
            }
            if !words.isEmpty { words[words.count - 1].endsLine = true }
        }
        for text in texts {
            let words = Array(text.words.joined())
            if (1...Self.dateWords).contains(words.count) { dates.insert(words.map { number(of: $0) }) }
        }
    }

    /// The text, with each of `names` whole wherever one date interrupts it. Nil where none was put together, or where the
    /// budget ran out. A sign cuts a name: a reader may give the words on its two sides apart.
    mutating func rejoined(_ names: [ReadBackText], _ budget: inout WorkBudget) -> String? {
        var hasMoved = false
        for name in names.flatMap(\.words) where name.count > 1 {
            let name = name.map { number(of: $0) }
            for start in words.indices {
                if rejoin(name, at: start, &budget) { hasMoved = true }
                if budget.isExhausted { return nil }
            }
        }
        return hasMoved ? words.map { $0.text + ($0.endsLine ? "\n" : " ") }.joined() : nil
    }

    private mutating func rejoin(_ name: [Int], at start: Int, _ budget: inout WorkBudget) -> Bool {
        let whole = zip(name, words[start...]).prefix { $0 == $1.number }.count
        budget.spend(1 + whole)
        for cut in stride(from: min(whole, name.count - 1), to: 0, by: -1) {
            for length in 1...Self.dateWords {
                let date = start + cut, rest = date + length, end = start + name.count + length
                guard end <= words.count, words[rest - 1].endsLine,
                      dates.contains(words[date..<rest].map(\.number)) else { continue }
                budget.spend(end - date)
                guard words[rest..<end].map(\.number) == Array(name[cut...]) else { continue }
                let moved = words[date..<rest]
                words.replaceSubrange(date..<end, with: words[rest..<end] + moved)
                words[end - length - 1].endsLine = true
                return true
            }
        }
        return false
    }

    /// One number for each word, the same for two that are compared as one.
    private mutating func number(of word: some Sequence<Unicode.Scalar>) -> Int {
        let word = Array(word), known = numbers[word] ?? numbers.count
        numbers[word] = known
        return known
    }
}
