/// The items a line of a PDF sets apart by space alone, closer than the cells of a table (#983).
///
/// `LayoutAnalyzer` cuts a line into cells where a gap is wider than one and a half of its font size. A design with no
/// boxes or separators puts less than that between two skills, about eight tenths of the size, and a little more
/// between the contacts of one line, while the words of an item stand at most half the size apart. Joined, the skills
/// of a line are one long text that no list takes, and the number of a street ends the phone number before it.
///
/// Such a gap is no evidence in any other line, which may be justified, so only two kinds of line are cut here, once
/// the lines are in reading order and the columns known: a line under a heading that names a list of short items, and a
/// line of the head beside a contact that is whole on its own. A list's line cut wrongly shows two items, where one
/// joined wrongly hides them.
struct NarrowGaps {
    /// What the line belongs to: the head, until a heading comes, or the section of the last heading.
    private enum Place {
        case head
        case list
        case elsewhere
    }

    /// The least gap between two items, in font sizes: the bundled designs leave 0.73 and more, and no word space of
    /// theirs is over 0.5.
    private static let itemGap = 0.62
    /// How much wider the narrowest gap between items is than the widest word space of its line: the word spaces of a
    /// justified line are all alike.
    private static let clearlyWider = 1.3
    /// How near the right edge of its column a line ends that reaches it.
    private static let edgeTolerance = 1.0

    private static let listKinds: Set<SectionKind> = [.skills, .interests]

    private var place = Place.head
    /// How many lines reach the right edge of each column.
    private let linesAtTheEdge: [Int: Int]
    private let rightEdges: [Int: Double]

    /// - Parameter lines: The column and the box of each line.
    init(lines: [(column: Int, frame: Rect)], rightEdges: [Int: Double]) {
        self.rightEdges = rightEdges
        var reaching: [Int: Int] = [:]
        for line in lines where line.frame.maxX >= (rightEdges[line.column] ?? .infinity) - Self.edgeTolerance {
            reaching[line.column, default: 0] += 1
        }
        linesAtTheEdge = reaching
    }

    /// The line, given the lines before it in reading order, with its cells cut at the gaps between its items.
    /// - Throws: `LimitReached` past the budget of `work`; `CancellationError` once the task is cancelled.
    mutating func cut(
        _ line: LayoutAnalyzer.PageLine, column: Int, work: inout AnalysisWork
    ) throws -> LayoutAnalyzer.PageLine {
        try work.count(line.cells.reduce(1) { $0 + $1.words.count })
        if let first = line.cells.first, first.words.count <= SectionVocabulary.maximumWords,
           let match = SectionVocabulary.kind(ofHeading: first.text) {
            place = Self.listKinds.contains(match.kind) ? .list : .elsewhere
            return line
        }
        // A heading the vocabulary does not know ends a list as well
        if place == .list, line.isBold, line.cells.count == 1, HeadingLook.isCapitals(line.text) { place = .elsewhere }
        guard place != .elsewhere, !line.isRecognized, !isJustified(line, column: column) else { return line }
        let isList = place == .list
        let cells = line.cells.flatMap { cell in
            let items = Self.items(of: cell)
            guard items.count > 1 else { return [cell] }
            return isList ? Self.joiningDetails(items) : Self.joiningAllButContacts(items)
        }
        return cells.count == line.cells.count ? line : LayoutAnalyzer.PageLine(page: line.page, cells: cells)
    }

    /// Whether the line may owe its wide spaces to justified text: it reaches the right edge of its column, as other
    /// lines of the column do.
    private func isJustified(_ line: LayoutAnalyzer.PageLine, column: Int) -> Bool {
        guard let edge = rightEdges[column], line.frame.maxX >= edge - Self.edgeTolerance else { return false }
        return linesAtTheEdge[column, default: 0] > 1
    }

    /// The words of a cell, cut at its gaps between items; whole when its spaces are not of two clearly different
    /// widths.
    private static func items(of cell: LayoutAnalyzer.Cell) -> [[ExtractedWord]] {
        let gaps = zip(cell.words, cell.words.dropFirst()).map { previous, word in
            (word.frame.x - previous.frame.maxX) / max(previous.fontSize, word.fontSize, 1)
        }
        let narrowest = gaps.filter { $0 >= itemGap }.min()
        let widestSpace = gaps.filter { $0 < itemGap }.max() ?? 0
        guard let narrowest, narrowest >= clearlyWider * widestSpace else { return [cell.words] }
        var items = [[cell.words[0]]]
        for (gap, word) in zip(gaps, cell.words.dropFirst()) {
            if gap >= itemGap { items.append([word]) } else { items[items.count - 1].append(word) }
        }
        return items
    }

    /// The items of a list, each with what belongs to it: a mark before it, such as a bullet, or a label in bold
    /// ("**Languages**   Swift, Kotlin"), and what holds no letter or is a level after it, as its rating or its year.
    private static func joiningDetails(_ items: [[ExtractedWord]]) -> [LayoutAnalyzer.Cell] {
        var joined: [[ExtractedWord]] = []
        for item in items {
            let text = text(of: item)
            let isDetail = !text.contains(where: \.isLetter) || SkillLevelWords.isLevel(text)
            let followsAMark = joined.last.map { !Self.text(of: $0).contains { $0.isLetter || $0.isNumber } } ?? false
            let followsALabel = joined.last.map { $0.allSatisfy(\.isBold) && !item.contains(where: \.isBold) } ?? false
            if !joined.isEmpty, isDetail || followsAMark || followsALabel {
                joined[joined.count - 1] += item
            } else {
                joined.append(item)
            }
        }
        return joined.map(LayoutAnalyzer.Cell.init)
    }

    /// The items of a line of the head, cut only after a contact that is whole on its own: "person@example.com", then
    /// "+44 20 7946 0000", then "12 Mill Lane, Bristol". What comes before the first contact stays with it, for it may
    /// be its label ("Portfolio   anna.example.org"), and so do digits after a number, which may be the rest of it.
    private static func joiningAllButContacts(_ items: [[ExtractedWord]]) -> [LayoutAnalyzer.Cell] {
        var joined: [[ExtractedWord]] = []
        for item in items {
            let text = text(of: item)
            let mayGoOn = !text.contains(where: \.isLetter) && !text.hasPrefix("+") && !text.hasPrefix("(")
            if let last = joined.last, mayGoOn || !isAContact(Self.text(of: last)) {
                joined[joined.count - 1] += item
            } else {
                joined.append(item)
            }
        }
        return joined.map(LayoutAnalyzer.Cell.init)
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
