/// The lines of one part of a PDF (the header or a column), read for the texts of the document in their order (#469).
///
/// The lines are read from top to bottom, page after page, and those side by side from the left. What stands beside a text
/// that wraps then comes in its middle: "Safety", "2008", "course". So a text that ends with its line, or before a space,
/// may go on where the next line under that one begins. Only the words of the PDF count, each once, so a text the PDF lacks
/// is never found.
struct PlacedTexts {
    /// A letter that no text has taken yet, with the line it stands on.
    private struct Letter { let scalar: Unicode.Scalar, line: Int, startsWord: Bool; var endsWord: Bool }
    private let lines: [PDFTextLine]
    private var letters: [Letter] = []
    /// Where the text found last starts, and the lines it stands on.
    private var place = 0, last: [Int] = []

    /// The share of the lower line's height that two lines in one row share at least: glyph boxes of two lines set close
    /// overlap a little.
    static let rowShare = 0.5

    init(in lines: [PDFTextLine]) {
        self.lines = Self.rows(of: lines).flatMap { $0.sorted { $0.box.x < $1.box.x } }
        for (index, line) in self.lines.enumerated() {
            for word in DocumentCompleteness.folded(line.text).split(whereSeparator: \.isWhitespace) {
                let scalars = word.unicodeScalars
                for (offset, scalar) in scalars.enumerated() {
                    letters.append(Letter(scalar: scalar, line: index, startsWord: offset == 0, endsWord: false))
                }
                letters[letters.count - 1].endsWord = true
            }
        }
    }

    /// The lines from top to bottom, page after page, those side by side (a title and its dates) in one row.
    static func rows(of lines: [PDFTextLine]) -> [[PDFTextLine]] {
        lines.sorted { ($0.pageIndex, -$0.box.maxY) < ($1.pageIndex, -$1.box.maxY) }.reduce(into: []) { rows, line in
            if let first = rows.last?.first, first.pageIndex == line.pageIndex, sharesRow(first.box, line.box) {
                rows[rows.count - 1].append(line)
            } else {
                rows.append([line])
            }
        }
    }

    /// Whether two boxes share more than `rowShare` of the lower one's height.
    static func sharesRow(_ a: PDFBox, _ b: PDFBox) -> Bool {
        min(a.maxY, b.maxY) - max(a.y, b.y) > rowShare * min(a.height, b.height)
    }

    /// The texts that do not stand after the one before them.
    static func misplaced(_ texts: [String], in lines: [PDFTextLine]) -> [String] {
        var placed = PlacedTexts(in: lines)
        return texts.filter { !placed.take(Array(DocumentCompleteness.normalize($0).unicodeScalars)) }
    }

    /// Takes the letters of `text` from the first place it stands at after the last one, or else from one beside that, on
    /// its right: a text centred beside a taller one starts lower. False where it stands at neither.
    private mutating func take(_ text: [Unicode.Scalar]) -> Bool {
        guard !text.isEmpty else { return true }
        for start in letters.indices.dropFirst(place) {
            if let found = letters(of: text, from: start) { take(found); return true }
        }
        for start in letters.indices.prefix(place) where isRightOfLast(letters[start].line) {
            if let found = letters(of: text, from: start), stands(beside: found) { take(found); return true }
        }
        return false
    }

    private mutating func take(_ found: [Range<Int>]) {
        place = found[0].lowerBound
        last = Array(Set(found.flatMap { letters[$0].map(\.line) }))
        for range in found.sorted(by: { $0.lowerBound > $1.lowerBound }) { letters.removeSubrange(range) }
    }

    /// The letters of `text` from `start`: one after the other as the lines are read, or line under line.
    private func letters(of text: [Unicode.Scalar], from start: Int) -> [Range<Int>]? {
        guard letters[start].scalar == text[0] else { return nil }
        if letters[start...].lazy.map(\.scalar).starts(with: text) { return [start..<start + text.count] }
        var found: [Range<Int>] = [], rest = text[...], next = start
        while letters[next].startsWord {
            let line = letters[next].line
            let length = zip(rest, letters[next...]).prefix { $0 == $1.scalar && $1.line == line }.count
            guard length > 0, letters[next + length - 1].endsWord else { return nil }
            found.append(next..<next + length)
            rest = rest.dropFirst(length)
            if rest.isEmpty { return found }
            guard let under = firstLetter(under: line, after: next + length) else { return nil }
            next = under
        }
        return nil
    }

    /// The first letter left on the next line that lies under `line`.
    private func firstLetter(under line: Int, after index: Int) -> Int? {
        let box = lines[line].box
        return letters[index...].firstIndex {
            let other = lines[$0.line]
            return $0.line != line && min(box.maxX, other.box.maxX) > max(box.x, other.box.x)
        }
    }

    private func isRightOfLast(_ line: Int) -> Bool {
        last.allSatisfy { lines[line].pageIndex == lines[$0].pageIndex && lines[line].box.x >= lines[$0].box.maxX }
    }

    /// Whether the height that `found` takes reaches a line of the text found last.
    private func stands(beside found: [Range<Int>]) -> Bool {
        let boxes = found.flatMap { letters[$0].map { lines[$0.line].box } }
        guard let bottom = boxes.map(\.y).min(), let top = boxes.map(\.maxY).max() else { return false }
        return last.contains { lines[$0].box.y < top && lines[$0].box.maxY > bottom }
    }
}
