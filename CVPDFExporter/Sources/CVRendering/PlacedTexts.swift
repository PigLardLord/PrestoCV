/// The lines of one part of a PDF (the header or a column), read for the texts of the document in their order (#469).
///
/// The lines are read from top to bottom, page after page, and those side by side from the left. What stands beside a text
/// that wraps then comes in its middle: "Safety", "2008", "course". So a text that ends with its line, or before a space,
/// may go on where the next line under that one begins. Only the words of the PDF count, each once, so a text the PDF lacks
/// is never found.
///
/// Lines and texts are compared as `DocumentCompleteness` compares them (`ReadBackText`), which also counts the signs:
/// here a sign only parts the words on its two sides.
struct PlacedTexts {
    /// A line of the PDF with its words in the form they are compared in.
    struct Line {
        let line: PDFTextLine, words: [ArraySlice<Unicode.Scalar>]
        var box: PDFBox { line.box }

        init(_ line: PDFTextLine, form: (String) -> ReadBackText) {
            self.line = line
            words = Array(form(line.text).words.joined())
        }
    }

    /// A text of the document: what stands between its signs, without spaces.
    struct Expected {
        let text: String, stretches: [[Unicode.Scalar]]

        init(_ text: String, form: (String) -> ReadBackText) {
            self.text = text
            stretches = form(text).words.map { Array($0.joined()) }.filter { !$0.isEmpty }
        }
    }

    /// A letter that no text has taken yet, with the line it stands on.
    private struct Letter { let scalar: Unicode.Scalar, line: Int, startsWord: Bool; var endsWord: Bool }
    private let lines: [Line]
    private var letters: [Letter] = []
    /// Where the text found last starts, and the lines it stands on.
    private var place = 0, last: [Int] = []

    /// The share of the lower line's height that two lines in one row share at least: glyph boxes of two lines set close
    /// overlap a little.
    static let rowShare = 0.5

    private init(in lines: [Line], _ budget: inout WorkBudget) {
        self.lines = Self.rows(of: lines).flatMap { $0.sorted { $0.box.x < $1.box.x } }
        for (index, line) in self.lines.enumerated() {
            for word in line.words {
                for (offset, scalar) in word.enumerated() {
                    letters.append(Letter(scalar: scalar, line: index, startsWord: offset == 0, endsWord: false))
                }
                letters[letters.count - 1].endsWord = true
            }
        }
        budget.spend(letters.count)
    }

    /// The lines from top to bottom, page after page, those side by side (a title and its dates) in one row.
    static func rows(of lines: [Line]) -> [[Line]] {
        lines.sorted { ($0.line.pageIndex, -$0.box.maxY) < ($1.line.pageIndex, -$1.box.maxY) }.reduce(into: []) { rows, line in
            if let first = rows.last?.first, first.line.pageIndex == line.line.pageIndex, sharesRow(first.box, line.box) {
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

    /// The texts that do not stand after the one before them, in one group or in several that stand side by side. A group
    /// starts after the start of the one before it, or beside it on its right. All are misplaced once the budget ran out.
    static func misplaced(_ groups: [[Expected]], in lines: [Line], _ budget: inout WorkBudget) -> [String] {
        var placed = PlacedTexts(in: lines, &budget)
        return groups.flatMap { placed.misplaced($0, areBesideOthers: groups.count > 1, &budget) }
    }

    /// Texts beside others are read among them, so one is first looked for as whole words: a title "Engineer" is not the
    /// start of the address "engineer@example.com" beside it.
    private mutating func misplaced(_ group: [Expected], areBesideOthers: Bool, _ budget: inout WorkBudget) -> [String] {
        var start: Int?, taken: [Int] = []
        let misplaced = group.filter { expected in
            guard !expected.stretches.isEmpty else { return false }
            guard take(expected.stretches, wholeWordsFirst: areBesideOthers, &budget) else { return true }
            start = start ?? place
            taken += last
            return false
        }
        place = start ?? place
        last = taken
        return misplaced.map(\.text)
    }

    // MARK: - One text

    /// Takes the letters of a text. One with a sign between its words may have those after it further down, never before:
    /// a picture can part a line.
    private mutating func take(_ stretches: [[Unicode.Scalar]], wholeWordsFirst: Bool, _ budget: inout WorkBudget) -> Bool {
        if let found = find(Array(stretches.joined()), wholeWordsFirst: wholeWordsFirst, orBeside: true, &budget) {
            take(found, &budget)
            return true
        }
        guard stretches.count > 1 else { return false }
        let before = self
        var start: Int?, taken: [Int] = []
        for stretch in stretches {
            guard let found = find(stretch, wholeWordsFirst: wholeWordsFirst, orBeside: start == nil, &budget) else {
                self = before
                return false
            }
            take(found, &budget)
            start = start ?? place
            taken += last
        }
        place = start ?? place
        last = taken
        return true
    }

    private mutating func take(_ found: [Range<Int>], _ budget: inout WorkBudget) {
        place = found[0].lowerBound
        last = Array(Set(found.flatMap { letters[$0].map(\.line) }))
        budget.spend(letters.count)
        for range in found.sorted(by: { $0.lowerBound > $1.lowerBound }) { letters.removeSubrange(range) }
    }

    /// The first place `text` stands at after the last one, or else one beside that, on its right: a text centred beside a
    /// taller one starts lower.
    private func find(_ text: [Unicode.Scalar], wholeWordsFirst: Bool, orBeside: Bool,
                      _ budget: inout WorkBudget) -> [Range<Int>]? {
        for onlyWholeWords in wholeWordsFirst ? [true, false] : [false] {
            for start in letters.indices.dropFirst(place) {
                if budget.isExhausted { return nil }
                if let found = letters(of: text, from: start, onlyWholeWords, &budget) { return found }
            }
            for start in letters.indices.prefix(orBeside ? place : 0) where isRightOfLast(letters[start].line) {
                if budget.isExhausted { return nil }
                let found = letters(of: text, from: start, onlyWholeWords, &budget)
                if let found, stands(beside: found) { return found }
            }
        }
        return nil
    }

    /// The letters of `text` from `start`: one after the other as the lines are read, or line under line.
    private func letters(of text: [Unicode.Scalar], from start: Int, _ onlyWholeWords: Bool,
                         _ budget: inout WorkBudget) -> [Range<Int>]? {
        budget.spend(1)
        guard letters[start].scalar == text[0], !onlyWholeWords || letters[start].startsWord else { return nil }
        let inARow = lengthInCommon(text[...], from: start)
        budget.spend(inARow)
        if inARow == text.count, !onlyWholeWords || letters[start + inARow - 1].endsWord {
            return [start..<start + inARow]
        }
        var found: [Range<Int>] = [], rest = text[...], next = start
        while letters[next].startsWord {
            let line = letters[next].line
            let length = lengthInCommon(rest, from: next, onLine: line)
            budget.spend(length)
            guard length > 0, letters[next + length - 1].endsWord else { return nil }
            found.append(next..<next + length)
            rest = rest.dropFirst(length)
            if rest.isEmpty { return found }
            guard let under = firstLetter(under: line, after: next + length, &budget) else { return nil }
            next = under
        }
        return nil
    }

    /// How many of the first characters of `text` are the letters from `start`, only on `line` where it is given.
    private func lengthInCommon(_ text: ArraySlice<Unicode.Scalar>, from start: Int, onLine line: Int? = nil) -> Int {
        var length = 0
        for scalar in text {
            guard start + length < letters.count else { break }
            let letter = letters[start + length]
            guard letter.scalar == scalar, line == nil || letter.line == line else { break }
            length += 1
        }
        return length
    }

    /// The first letter left on the next line that lies under `line`.
    private func firstLetter(under line: Int, after index: Int, _ budget: inout WorkBudget) -> Int? {
        let box = lines[line].box
        let under = letters[index...].firstIndex {
            let other = lines[$0.line]
            return $0.line != line && min(box.maxX, other.box.maxX) > max(box.x, other.box.x)
        }
        budget.spend((under ?? letters.count) - index)
        return under
    }

    private func isRightOfLast(_ line: Int) -> Bool {
        last.allSatisfy { lines[line].line.pageIndex == lines[$0].line.pageIndex && lines[line].box.x >= lines[$0].box.maxX }
    }

    /// Whether the height that `found` takes reaches a line of the text found last.
    private func stands(beside found: [Range<Int>]) -> Bool {
        let boxes = found.flatMap { letters[$0].map { lines[$0.line].box } }
        guard let bottom = boxes.map(\.y).min(), let top = boxes.map(\.maxY).max() else { return false }
        return last.contains { lines[$0].box.y < top && lines[$0].box.maxY > bottom }
    }
}
