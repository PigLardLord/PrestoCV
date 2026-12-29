/// The items a line of a PDF sets apart by space alone, closer than the cells of a table (#983).
///
/// `LayoutAnalyzer` cuts a line into cells where a gap is wider than one and a half of its font size. A design with no
/// boxes or separators puts less than that between two skills, about eight tenths of the size, and a little more
/// between the contacts of one line, while the words of an item stand at most half the size apart. Joined, the skills
/// of a line are one long text that no list takes, and the number of a street ends the phone number before it.
///
/// Such a gap may as well be a word space: a monospaced font, letterspacing or justified text leaves as much between
/// two words of one skill. So a line is cut only when it shows both widths itself: a space as wide as the document
/// has them outside its lists, and gaps clearly wider than it, with nothing in between. A line whose gaps are all alike
/// shows nothing, unless a list of the document has a line cut at gaps as wide. Without that, the line is read whole.
///
/// Only two kinds of line are looked at, in reading order: one under a heading that names a list of short items, and
/// one of the head, beside a contact that is whole on its own.
struct NarrowGaps {
    typealias Line = LayoutAnalyzer.PageLine
    typealias Cell = LayoutAnalyzer.Cell

    /// What a line belongs to: the head, until a heading comes, or the section of the last heading.
    private enum Place {
        case head
        /// A list of short items.
        case list
        case elsewhere
    }

    /// The least gap between two items, in font sizes: the bundled designs leave 0.73 and more.
    private static let leastItemGap = 0.62
    /// How many times the document's word space a word space of an item measures at most, and a gap between two
    /// items at least. The ink of the letters moves a space by half of it.
    private static let widestSpace = 1.6
    private static let narrowestItemGap = 2.0
    /// How much wider the gaps between items are than the widest word space of their line.
    private static let clearlyWider = 1.4
    /// How far a gap may be from those another line of a list was cut at, in font sizes.
    private static let sameGap = 0.1
    /// The word spaces that tell how wide they usually are.
    private static let enoughSpaces = 8

    private static let listKinds: Set<SectionKind> = [.skills, .interests]

    /// The usual word space of the document, outside its lists and its head, in font sizes.
    private let wordSpace: Double

    /// The lines, in reading order, with the cells of a list or of the head cut at the gaps between their items.
    /// - Throws: `LimitReached` past the budget of `work`; `CancellationError` once the task is cancelled.
    static func cut(_ lines: [Line], work: inout AnalysisWork) throws -> [Line] {
        try work.count(lines.reduce(lines.count) { $0 + 3 * $1.cells.reduce(0) { $0 + $1.words.count } })
        let places = places(of: lines)
        var spaces: [Double] = []
        for (line, place) in zip(lines, places) where place == .elsewhere && !line.isRecognized {
            for cell in line.cells { spaces += gaps(of: cell) }
        }
        guard spaces.count >= enoughSpaces else { return lines }
        try work.count(AnalysisWork.sortSteps(spaces.count))
        spaces.sort()
        let gaps = NarrowGaps(wordSpace: spaces[spaces.count / 2])
        // The narrowest and the widest gap between items, in the lines of the lists that show both widths
        var known: ClosedRange<Double>?
        for (line, place) in zip(lines, places) where place == .list && mayBeCut(line) {
            for cell in line.cells {
                guard let found = gaps.itemGaps(of: cell) else { continue }
                let before = known ?? found
                known = min(before.lowerBound, found.lowerBound)...max(before.upperBound, found.upperBound)
            }
        }
        return zip(lines, places).map { line, place in
            switch place {
            case .elsewhere: return line
            case .head:
                guard !line.isRecognized else { return line }
                return gaps.cut(line, atGapsLike: nil, joining: joiningAllButContacts)
            case .list:
                guard mayBeCut(line) else { return line }
                return gaps.cut(line, atGapsLike: known, joining: joiningDetails)
            }
        }
    }

    private static func places(of lines: [Line]) -> [Place] {
        var place = Place.head
        return lines.map { line in
            if let first = line.cells.first, first.words.count <= SectionVocabulary.maximumWords,
               let match = SectionVocabulary.kind(ofHeading: first.text) {
                place = listKinds.contains(match.kind) ? .list : .elsewhere
                // The heading's own line is no line of its list
                return .elsewhere
            }
            // A heading the vocabulary does not know ends a list as well
            if place == .list, line.isBold, line.cells.count == 1, HeadingLook.isCapitals(line.text) {
                place = .elsewhere
            }
            return place
        }
    }

    /// Whether a line of a list may owe its items to space alone: it has no separator and no label with a colon.
    private static func mayBeCut(_ line: Line) -> Bool {
        !line.isRecognized && !line.cells.contains { cell in
            cell.words.contains { $0.text.hasSuffix(":") || $0.text.contains(where: { ",;|·".contains($0) }) }
        }
    }

    /// The gaps between the words of a cell, in font sizes.
    private static func gaps(of cell: Cell) -> [Double] {
        zip(cell.words, cell.words.dropFirst()).map { previous, word in
            (word.frame.x - previous.frame.maxX) / max(previous.fontSize, word.fontSize, 1)
        }
    }

    /// The gaps between the items of a cell that shows both widths: word spaces, and gaps clearly wider than them.
    private func itemGaps(of cell: Cell) -> ClosedRange<Double>? {
        let gaps = Self.gaps(of: cell)
        let spaces = gaps.filter { $0 <= Self.widestSpace * wordSpace }
        let wide = gaps.filter { $0 >= max(Self.leastItemGap, Self.narrowestItemGap * wordSpace) }
        guard spaces.count + wide.count == gaps.count, let widestSpace = spaces.max(),
              let narrowest = wide.min(), let widest = wide.max(),
              narrowest >= Self.clearlyWider * widestSpace else { return nil }
        return narrowest...widest
    }

    /// The line with each cell cut at its items' gaps: its own, or, when its gaps are all alike, those `known` of
    /// the document's lists.
    private func cut(
        _ line: Line, atGapsLike known: ClosedRange<Double>?, joining: ([[ExtractedWord]]) -> [Cell]
    ) -> Line {
        let cells = line.cells.flatMap { cell in
            let gaps = Self.gaps(of: cell)
            let alike = known.flatMap { known in
                gaps.allSatisfy { $0 >= known.lowerBound - Self.sameGap && $0 <= known.upperBound + Self.sameGap }
                    ? gaps.min() : nil
            }
            guard let least = itemGaps(of: cell)?.lowerBound ?? alike else { return [cell] }
            var items = [[cell.words[0]]]
            for (gap, word) in zip(gaps, cell.words.dropFirst()) {
                if gap >= least { items.append([word]) } else { items[items.count - 1].append(word) }
            }
            return joining(items)
        }
        return cells.count == line.cells.count ? line : Line(page: line.page, cells: cells)
    }

    /// The items of a list, each with what belongs to it: a mark before it, such as a bullet, or a label in bold
    /// ("**Languages**   Swift, Kotlin"), and what comes after it and starts with no letter, or is a level or a date:
    /// "4/5", "5 years", "advanced", "since 2015".
    private static func joiningDetails(_ items: [[ExtractedWord]]) -> [Cell] {
        var joined: [[ExtractedWord]] = []
        for item in items {
            let text = text(of: item)
            let isDetail = !item[0].text.contains(where: \.isLetter) || text.hasPrefix("(")
                || SkillLevelWords.isLevel(text) || DateReader.isOneDateAlone(text)
            let followsAMark = joined.last.map { !Self.text(of: $0).contains { $0.isLetter || $0.isNumber } } ?? false
            let followsALabel = joined.last.map { $0.allSatisfy(\.isBold) && !item.contains(where: \.isBold) } ?? false
            if !joined.isEmpty, isDetail || followsAMark || followsALabel {
                joined[joined.count - 1] += item
            } else {
                joined.append(item)
            }
        }
        return joined.map(Cell.init)
    }

    /// The items of a line of the head, cut only after a contact that is whole on its own: "person@example.com", then
    /// "+44 20 7946 0000", then "12 Mill Lane, Bristol". What comes before the first contact stays with it, for it may
    /// be its label ("Portfolio   anna.example.org"), and so do digits after a number, which may be the rest of it.
    private static func joiningAllButContacts(_ items: [[ExtractedWord]]) -> [Cell] {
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
