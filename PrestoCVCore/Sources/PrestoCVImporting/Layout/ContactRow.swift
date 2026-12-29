/// The contacts a PDF puts in one line of the head, set apart by space alone, closer than the cells of a table (#983).
///
/// `LayoutAnalyzer` cuts a line into cells where a gap is wider than one and a half of its font size. A design with no
/// boxes or separators may put less than that between two contacts of a line, and the number of a street then ends the
/// phone number before it.
///
/// Such a gap may as well be a word space: a monospaced font, letterspacing or justified text leaves as much between
/// two words. So a line is cut only when it shows both widths itself: a space as wide as the document has them below
/// its head, and gaps clearly wider than it, with nothing in between. It is cut only after a contact that is whole on
/// its own. Without that, the line is read whole. Nothing below the head is cut: there a gap as wide sets apart a
/// skill from its level as well as from the next skill, and the width does not tell which.
enum ContactRow {
    typealias Line = LayoutAnalyzer.PageLine
    typealias Cell = LayoutAnalyzer.Cell

    /// The least gap between two contacts, in font sizes.
    private static let leastGap = 0.62
    /// How many times the document's word space a word space of the line measures at most, and a gap between two
    /// contacts at least. The ink of the letters moves a space by half of it.
    private static let widestSpace = 1.6
    private static let narrowestGap = 2.0
    /// How much wider the gaps between contacts are than the widest word space of their line.
    private static let clearlyWider = 1.4
    /// The word spaces that tell how wide they usually are.
    private static let enoughSpaces = 8

    /// The lines, in reading order, with the cells of the head cut after each contact.
    /// - Throws: `LimitReached` past the budget of `work`; `CancellationError` once the task is cancelled.
    static func cut(_ lines: [Line], work: inout AnalysisWork) throws -> [Line] {
        try work.count(lines.reduce(lines.count) { $0 + 2 * $1.cells.reduce(0) { $0 + $1.words.count } })
        let head = lines.firstIndex(where: isHeading) ?? lines.count
        var spaces: [Double] = []
        for line in lines[head...] where !line.isRecognized {
            for cell in line.cells { spaces += gaps(of: cell) }
        }
        guard spaces.count >= enoughSpaces else { return lines }
        try work.count(AnalysisWork.sortSteps(spaces.count))
        spaces.sort()
        let wordSpace = spaces[spaces.count / 2]
        return lines[..<head].map { $0.isRecognized ? $0 : cut($0, wordSpace: wordSpace) } + lines[head...]
    }

    /// Whether a line is a heading the vocabulary knows: the first one ends the head.
    private static func isHeading(_ line: Line) -> Bool {
        guard let first = line.cells.first, first.words.count <= SectionVocabulary.maximumWords else { return false }
        return SectionVocabulary.kind(ofHeading: first.text) != nil
    }

    private static func cut(_ line: Line, wordSpace: Double) -> Line {
        let cells = line.cells.flatMap { cell in
            let gaps = gaps(of: cell)
            guard let least = leastWideGap(of: gaps, wordSpace: wordSpace) else { return [cell] }
            var pieces = [[cell.words[0]]]
            for (gap, word) in zip(gaps, cell.words.dropFirst()) {
                if gap >= least { pieces.append([word]) } else { pieces[pieces.count - 1].append(word) }
            }
            return joiningAllButContacts(pieces)
        }
        return cells.count == line.cells.count ? line : Line(page: line.page, cells: cells)
    }

    /// The gaps between the words of a cell, in font sizes.
    private static func gaps(of cell: Cell) -> [Double] {
        zip(cell.words, cell.words.dropFirst()).map { previous, word in
            (word.frame.x - previous.frame.maxX) / max(previous.fontSize, word.fontSize, 1)
        }
    }

    /// The narrowest of the wide gaps, when the gaps show both widths: word spaces, and gaps clearly wider than them.
    private static func leastWideGap(of gaps: [Double], wordSpace: Double) -> Double? {
        let spaces = gaps.filter { $0 <= widestSpace * wordSpace }
        let wide = gaps.filter { $0 >= max(leastGap, narrowestGap * wordSpace) }
        guard spaces.count + wide.count == gaps.count, let widest = spaces.max(), let least = wide.min(),
              least >= clearlyWider * widest else { return nil }
        return least
    }

    /// The pieces of a line, cut only after a contact that is whole on its own: "person@example.com", then
    /// "+44 20 7946 0000", then "12 Mill Lane, Bristol". What comes before the first contact stays with it, for it may
    /// be its label ("My portfolio   anna.example.org"), and so do digits after a number, which may be the rest of it.
    private static func joiningAllButContacts(_ pieces: [[ExtractedWord]]) -> [Cell] {
        var joined: [[ExtractedWord]] = []
        for piece in pieces {
            let text = text(of: piece)
            let mayGoOn = !text.contains(where: \.isLetter) && !text.hasPrefix("+") && !text.hasPrefix("(")
            if let last = joined.last, mayGoOn || !isAContact(Self.text(of: last)) {
                joined[joined.count - 1] += piece
            } else {
                joined.append(piece)
            }
        }
        return joined.map(Cell.init)
    }

    /// Whether a text is one contact or more, and nothing else.
    private static func isAContact(_ text: String) -> Bool {
        let contacts = ContactReader.read(Piece(text: text, span: SourceSpan(0, text.unicodeScalars.count)))
        return !contacts.isEmpty && contacts.rest.isEmpty && contacts.unknownLabels.isEmpty
    }

    private static func text(of words: [ExtractedWord]) -> String {
        words.map(\.text).joined(separator: " ")
    }
}
