/// The page analysis of a PDF, in the core so that it is tested on Linux (ADR 0027): the words a reader saw become
/// lines and cells; headers and footers repeated on every page and page numbers are left out; a sidebar is told from
/// a table by what its left column holds; and the lines are put in reading order, the main column first.
///
/// A PDF's geometry is untrusted input (R8). Its words, lines and cells are bounded before the passes over them, every
/// pass is a sweep over sorted values, and each counts its steps in an `AnalysisWork`, which stops the analysis past
/// its budget or once its task is cancelled.
enum LayoutAnalyzer {

    struct Analysis {
        var lines: [RawLine]
        var leftOut: [LeftOutText]
    }

    /// - Throws: `LimitReached` over the limits of words, lines, cells or steps; `CancellationError`.
    static func analyze(_ pages: [ExtractedPage], limits: ImportLimits, work: inout AnalysisWork) throws -> Analysis {
        let wordCount = pages.reduce(0) { $0 + $1.words.count }
        guard wordCount <= limits.maximumWords else { throw LimitReached(.words) }
        try work.count(wordCount)
        var leftOut: [LeftOutText] = []
        var pageLines: [[PageLine]] = []
        var lineCount = 0
        var cellCount = 0
        try work.count(AnalysisWork.sortSteps(wordCount))
        let bodySize = median(pages.flatMap { $0.words.map(\.fontSize) }) ?? 10
        var pageGroups: [[[ExtractedWord]]] = []
        for page in pages {
            let groups = try lineWords(of: page, work: &work)
            lineCount += groups.count
            guard lineCount <= limits.maximumLines else { throw LimitReached(.lines) }
            pageGroups.append(groups)
        }
        let headings = try HeadingRails(lines: pageGroups, of: pages, bodySize: bodySize, work: &work)
        // The rails read the lines of a text layer, the recognized headings the lines a recognizer read: never both
        let recognized = try RecognizedHeadings(lines: pageGroups, of: pages, work: &work)
        for (index, groups) in pageGroups.enumerated() {
            let ends = zip(headings.headingEnds[index], recognized.headingEnds[index]).map { $0 ?? $1 }
            let found = lines(of: groups, headingEnds: ends, number: index + 1)
            cellCount += found.reduce(0) { $0 + $1.cells.count }
            guard cellCount <= limits.maximumCells else { throw LimitReached(.cells) }
            pageLines.append(found)
        }
        try work.count(2 * lineCount)
        removeRepeated(&pageLines, pages: pages, leftOut: &leftOut)

        let split = try columns(of: pageLines.flatMap { $0 }, width: pages.first?.width ?? 595, work: &work)

        try work.count(lineCount + cellCount)
        var ordered: [ReadLine] = []
        for (pageIndex, lines) in pageLines.enumerated() {
            for line in lines {
                guard let split else {
                    ordered.append((0, pageIndex, line))
                    continue
                }
                // A row of a table stays a row; a line across a sidebar's gutter splits into one line per column
                // A cell belongs to the column it starts in: a long address may run past the gutter
                let left = line.cells.filter { $0.frame.x < split.gutter }
                let right = line.cells.filter { $0.frame.x >= split.gutter }
                if split.isTable {
                    ordered.append((0, pageIndex, line))
                } else {
                    for (cells, side) in [(left, Side.left), (right, Side.right)] where !cells.isEmpty {
                        ordered.append((split.main == side ? 0 : 1, pageIndex, PageLine(page: line.page, cells: cells)))
                    }
                }
            }
        }
        try work.count(3 * AnalysisWork.sortSteps(ordered.count))
        ordered.sort { ($0.column, $0.page, $0.line.frame.y, $0.line.frame.x) < ($1.column, $1.page, $1.line.frame.y, $1.line.frame.x) }
        ordered = try headingsBeforeTheirRows(ordered, work: &work)

        // The right edge of each column, over all the pages: a line that reaches it may have been wrapped there
        var rightEdges: [Int: Double] = [:]
        for entry in ordered {
            rightEdges[entry.column] = max(rightEdges[entry.column] ?? 0, entry.line.frame.maxX)
        }
        var raw: [RawLine] = []
        var previous: ReadLine?
        try work.count(ordered.count)
        let lines = try ContactRow.cut(ordered.map(\.line), work: &work)
        for (entry, line) in zip(ordered, lines) {
            cellCount += line.cells.count - entry.line.cells.count
            guard cellCount <= limits.maximumCells else { throw LimitReached(.cells) }
            // A line on a scan has no size of its own words: a recognizer's heights are unsure (#678)
            let ownWords = line.isRecognized ? nil : line.ownWords
            var followsGap = false
            var ownTextFollowsGap = false
            if let previous, previous.column == entry.column, previous.page == entry.page {
                followsGap = line.frame.y - previous.line.frame.maxY > max(4, 0.7 * line.fontSize)
                if let ownWords {
                    ownTextFollowsGap = ownWords.frame.y - previous.line.frame.maxY > max(4, 0.7 * ownWords.fontSize)
                }
            } else if previous != nil {
                followsGap = true
                ownTextFollowsGap = true
            }
            var rawLine = RawLine(
                text: line.cells.map(\.text).joined(separator: "\t"), page: line.page, frame: line.frame,
                column: split == nil ? nil : entry.column,
                isEmphasized: !line.isRecognized && (line.isBold || line.fontSize >= bodySize * 1.15), followsGap: followsGap,
                textStart: line.textStart, fontSize: line.fontSize
            )
            rawLine.isRecognized = line.isRecognized
            rawLine.lastCellX = line.cells.last?.frame.x
            rawLine.lastCellBold = line.cells.last?.isBold ?? false
            rawLine.firstCellBold = line.cells.first?.isBold ?? false
            rawLine.firstWordWidth = line.cells.first?.words.first?.frame.width
            rawLine.columnRight = rightEdges[entry.column]
            rawLine.cellLooks = line.cells.map(\.look)
            if let ownWords {
                rawLine.ownText = SourceBlock.OwnText(
                    x: ownWords.frame.x, fontSize: ownWords.fontSize,
                    isEmphasized: ownWords.isBold || ownWords.fontSize >= bodySize * 1.15, followsGap: ownTextFollowsGap
                )
            }
            raw.append(rawLine)
            previous = entry
        }
        return Analysis(lines: raw, leftOut: leftOut)
    }

    // MARK: Reading order

    /// A line of a page in the reading order: the column it is read in, and its page.
    private typealias ReadLine = (column: Int, page: Int, line: PageLine)

    /// The lines in reading order, each section's heading before the line it stands beside (#755).
    ///
    /// Lines are read by their tops. A text recognizer grows a line's box around its text and keeps its middle, and the
    /// heights it gives are uneven: beside a heading, the box of a taller text starts above the heading's, and by their
    /// tops the heading would follow the first line of its section, which would fall into the section before. So a line
    /// that is a heading of the vocabulary, in a heading's shape, goes before the line read just before it, in its
    /// column and on its page, when the two stand in one row: the heading's middle lies left of where that line starts,
    /// and at most half the smaller of their heights below that line's middle. A heading above its section lies lower
    /// than the last line of the section before; a heading's word under a line indented further lies across its start.
    /// Only those two lines change places: any other two keep the order of their tops, so lines one under the other in
    /// a column keep theirs, and a line that is no heading stays where its top puts it.
    ///
    /// - Parameter ordered: The lines by column, page, top and left.
    private static func headingsBeforeTheirRows(_ ordered: [ReadLine], work: inout AnalysisWork) throws -> [ReadLine] {
        try work.count(ordered.count)
        var read: [ReadLine] = []
        read.reserveCapacity(ordered.count)
        var index = 0
        while index < ordered.count {
            if index + 1 < ordered.count, try isHeading(ordered[index + 1], inTheRowOf: ordered[index], work: &work) {
                read += [ordered[index + 1], ordered[index]]
                index += 2
            } else {
                read.append(ordered[index])
                index += 1
            }
        }
        return read
    }

    /// Whether `heading` is a section's heading that stands in one row with `line`, left of it.
    private static func isHeading(
        _ heading: ReadLine, inTheRowOf line: ReadLine, work: inout AnalysisWork
    ) throws -> Bool {
        let box = heading.line.frame
        let beside = line.line.frame
        guard heading.column == line.column, heading.page == line.page, box.x + box.width / 2 < beside.x,
              box.midY - beside.midY <= min(box.height, beside.height) / 2 else { return false }
        try work.count(heading.line.cells.reduce(0) { $0 + $1.words.count })
        return SectionVocabulary.kind(ofShapedHeading: heading.line.text) != nil
    }

    // MARK: Lines and cells

    struct Cell {
        let words: [ExtractedWord]
        let frame: Rect

        /// - Parameter words: At least one word.
        init(words: [ExtractedWord]) {
            self.words = words
            frame = words.dropFirst().reduce(words[0].frame) { $0.union($1.frame) }
        }

        var text: String { words.map(\.text).joined(separator: " ") }
        var fontSize: Double { words.map(\.fontSize).max() ?? 0 }
        /// Where the cell's main text starts and its size. The main size is the one that holds most of the cell's letters
        /// and digits, and the text starts at the first word in that size that holds one: so a small marker beside the
        /// name, an icon font's glyph or a bullet before it changes neither. Nil when no word holds a letter or a digit, or
        /// when two sizes hold as many: the cell then tells neither where its text stands nor how large it is.
        var look: SourceBlock.CellLook? {
            let text = words.map { word in (word: word, letters: word.text.count { $0.isLetter || $0.isNumber }) }
                .filter { $0.letters > 0 }
            var letters: [Double: Int] = [:]
            for entry in text { letters[entry.word.fontSize, default: 0] += entry.letters }
            let ranked = letters.sorted { $0.value > $1.value }
            guard let main = ranked.first, ranked.dropFirst().first?.value != main.value,
                  let start = text.first(where: { $0.word.fontSize == main.key }) else { return nil }
            return SourceBlock.CellLook(x: start.word.frame.x, fontSize: main.key)
        }
        var isBold: Bool { words.allSatisfy(\.isBold) }
    }

    /// The words of a line that hold a letter: their box, their largest size, and whether all of them are bold.
    struct OwnWords {
        /// How much larger than them a word with no letter must be drawn to make the line's size: the difference in size two
        /// headings drawn alike may show.
        static let sizeTolerance = 0.25

        let frame: Rect
        let fontSize: Double
        let isBold: Bool
    }

    struct PageLine {
        let page: Int
        let cells: [Cell]
        let frame: Rect

        /// - Parameter cells: At least one cell.
        init(page: Int, cells: [Cell]) {
            self.page = page
            self.cells = cells
            frame = cells.dropFirst().reduce(cells[0].frame) { $0.union($1.frame) }
        }

        var text: String { cells.map(\.text).joined(separator: "\t") }
        var fontSize: Double { cells.map(\.fontSize).max() ?? 0 }
        var isBold: Bool { cells.allSatisfy(\.isBold) }

        /// The line's own words, the words that hold a letter, when a word that holds none, a date, a page number, an icon
        /// font's glyph or a bullet, is drawn larger than all of them (#520): that word made the line's size and box, not
        /// its text. Nil when the words with a letter hold the line's size, or when no word holds a letter.
        var ownWords: OwnWords? {
            let words = cells.flatMap(\.words).filter { $0.text.contains(where: \.isLetter) }
            guard let first = words.first else { return nil }
            let size = words.map(\.fontSize).max() ?? first.fontSize
            guard fontSize > size + OwnWords.sizeTolerance else { return nil }
            return OwnWords(
                frame: words.dropFirst().reduce(first.frame) { $0.union($1.frame) }, fontSize: size, isBold: words.allSatisfy(\.isBold)
            )
        }

        /// A text recognizer read the line on a scan: it has no weight, and its size is unsure (#678).
        var isRecognized: Bool { cells.contains { $0.words.contains(where: \.isRecognized) } }

        /// Where the text starts past a list marker: a wrapped line of the item starts there too.
        var textStart: Double? {
            cells.first.map { LayoutAnalyzer.textStart(of: $0.words[...]) }
        }
    }

    static let bulletMarks: Set<String> = ["•", "-", "–", "▪", "◦", "●", "■", "►", "➢", "*", "·", "o", "\u{F0B7}"]

    /// The words of a page grouped into lines by their height on the page, each line's words from left to right. A word
    /// without a box on the page, one not finite or of a negative size, cannot be placed and is no text.
    ///
    /// A word of a text layer joins the last line whose box shares half the smaller height with its own, unless it
    /// stands under a word of that line: beside a name in large letters two rows of contacts may stand, and joined to
    /// one line their words would mix from left to right (#1052). A text
    /// recognizer reads whole lines, and the height it gives one, a scan's only size, may reach into the line above or
    /// below (#687): so the words of a line it read stay together, and that line joins another only where it also
    /// stands beside each line the recognizer read in it (`RecognizedRow`), as two columns, the cells of a table's row
    /// or a heading beside its text do. A line over or under one of them, such as a wrapped line or a date over its
    /// first bullet, starts a line of its own, however tall its box: joined, the words of the two would mix from left
    /// to right unseen, where two lines kept apart show.
    private static func lineWords(of page: ExtractedPage, work: inout AnalysisWork) throws -> [[ExtractedWord]] {
        let words = page.words.filter { !$0.text.allSatisfy(\.isWhitespace) && isPlaceable($0.frame) }
            .sorted { ($0.frame.y, $0.frame.x) < ($1.frame.y, $1.frame.x) }
        try work.count(2 * AnalysisWork.sortSteps(page.words.count))
        // Where each line the recognizer read stands, from all its words: its first word places the whole line
        var spans: [Int: RecognizedRow.Span] = [:]
        for word in words {
            guard let line = word.recognizedLine else { continue }
            spans[line] = spans[line]?.union(word.frame) ?? RecognizedRow.Span(word.frame)
        }
        try work.count(words.count)
        var groups: [[ExtractedWord]] = []
        var frames: [Rect] = []
        var rows: [RecognizedRow] = []
        var groupOfLine: [Int: Int] = [:]
        // The lines a word may still join, oldest first. The words come from the top down: a line that ends above a
        // word ends above every word after it, and is closed.
        var open: [Int] = []
        for word in words {
            try work.count(2 * open.count + 1)
            open.removeAll { frames[$0].maxY < word.frame.y }
            let span = word.recognizedLine.flatMap { spans[$0] }
            var joined: Int?
            if let line = word.recognizedLine, let placed = groupOfLine[line] {
                joined = placed
            } else {
                joined = try lineToJoin(word, span: span, among: open, groups: groups, frames: frames, rows: &rows, work: &work)
            }
            let index: Int
            if let joined {
                index = joined
                groups[index].append(word)
                frames[index] = frames[index].union(word.frame)
            } else {
                index = groups.count
                groups.append([word])
                frames.append(word.frame)
                rows.append(RecognizedRow(span.map { [$0] } ?? []))
                open.append(index)
            }
            if let line = word.recognizedLine { groupOfLine[line] = index }
        }
        return groups.map { $0.sorted { $0.frame.x < $1.frame.x } }
    }

    /// Whether a box of a text layer stands under another: it shares at least half the smaller width with it, and less
    /// than half the smaller height.
    private static func isUnder(_ box: Rect, _ other: Rect) -> Bool {
        let shared = min(box.maxX, other.maxX) - max(box.x, other.x)
        return box.y > other.y && shared > 0 && shared >= 0.5 * min(box.width, other.width) && !overlaps(box, other)
    }

    /// The open line that takes `word`, nil when it starts a line of its own. A line the recognizer read (`span`) joins
    /// the last open line it stands beside (`RecognizedRow`) and takes its place in that row. A word of a text layer
    /// joins the last open line of a text layer whose box shares half the smaller height with its own. The two never
    /// join each other: a page is read by the recognizer or holds its text, and a row of lines has no meaning for words
    /// that carry no line.
    private static func lineToJoin(
        _ word: ExtractedWord, span: RecognizedRow.Span?, among open: [Int], groups: [[ExtractedWord]], frames: [Rect],
        rows: inout [RecognizedRow], work: inout AnalysisWork
    ) throws -> Int? {
        guard let span else {
            return try open.last {
                guard rows[$0].count == 0, overlaps(frames[$0], word.frame) else { return false }
                // Only a line taller than the word has room for it under another word
                guard frames[$0].height >= 1.5 * word.frame.height else { return true }
                try work.count(groups[$0].count)
                return !groups[$0].contains { isUnder(word.frame, $0.frame) }
            }
        }
        for candidate in open.reversed() where rows[candidate].count > 0 && overlaps(frames[candidate], word.frame) {
            try work.count(rows[candidate].searchSteps)
            guard let position = rows[candidate].position(of: span) else { continue }
            try work.count(rows[candidate].count - position)
            rows[candidate].insert(span, at: position)
            return candidate
        }
        return nil
    }

    /// The lines a text recognizer read in one line of a page, from left to right (#687). Each starts and ends left of
    /// the next and reaches into it by at most half the smaller of their heights: the recognizer's box of a line may
    /// take in a point or two of the gap beside it, as a heading's does beside its text, never a word of the next line.
    private struct RecognizedRow {
        /// Where a line the recognizer read stands across the page, and its height.
        struct Span {
            let minX: Double
            let maxX: Double
            let height: Double

            init(_ frame: Rect) {
                minX = frame.x
                maxX = frame.maxX
                height = frame.height
            }

            private init(minX: Double, maxX: Double, height: Double) {
                self.minX = minX
                self.maxX = maxX
                self.height = height
            }

            func union(_ frame: Rect) -> Span {
                Span(minX: min(minX, frame.x), maxX: max(maxX, frame.maxX), height: max(height, frame.height))
            }

            /// The line stands beside `next`, left of it: it starts and ends left of it, and reaches into it by at most
            /// half the smaller of their heights. A line that lies over or under another, inside its span or across one
            /// of its words, stands beside it on neither side.
            func standsBefore(_ next: Span) -> Bool {
                minX < next.minX && maxX < next.maxX && maxX - next.minX <= min(height, next.height) / 2
            }
        }

        /// From left to right, each standing before the next.
        private var spans: [Span]

        init(_ spans: [Span]) {
            self.spans = spans
        }

        var count: Int { spans.count }

        /// The steps of a binary search among the lines.
        var searchSteps: Int { Int.bitWidth - max(spans.count, 1).leadingZeroBitCount }

        /// Where a line goes among these, when it stands beside the line before it and the line after it; nil when it
        /// lies over or under one of them.
        func position(of span: Span) -> Int? {
            var low = 0
            var high = spans.count
            while low < high {
                let middle = (low + high) / 2
                if spans[middle].minX < span.minX { low = middle + 1 } else { high = middle }
            }
            if low > 0, !spans[low - 1].standsBefore(span) { return nil }
            if low < spans.count, !span.standsBefore(spans[low]) { return nil }
            return low
        }

        mutating func insert(_ span: Span, at position: Int) {
            spans.insert(span, at: position)
        }
    }

    /// The lines of a page, each split into cells at its wide gaps.
    ///
    /// A section's heading in a column of its own, right-aligned to the left of its section's first line, stands closer to
    /// that line than two cells of a table do. So a line's first cell also ends where `headingEnds` says a heading drawn
    /// in such a column ends: `HeadingRails` reads them on a text layer (#287), `RecognizedHeadings` on a scan (#678).
    ///
    /// - Parameter groups: The words of each line, from left to right, at least one word in each.
    private static func lines(of groups: [[ExtractedWord]], headingEnds: [Int?], number: Int) -> [PageLine] {
        groups.enumerated().map { index, sorted in
            var cells: [[ExtractedWord]] = [[sorted[0]]]
            for (offset, (previous, word)) in zip(sorted, sorted.dropFirst()).enumerated() {
                if isCellGap(between: previous, and: word) || headingEnds[index] == offset + 1 {
                    cells.append([word])
                } else {
                    cells[cells.count - 1].append(word)
                }
            }
            return PageLine(page: number, cells: cells.map(Cell.init))
        }.sorted { ($0.frame.y, $0.frame.x) < ($1.frame.y, $1.frame.x) }
    }

    /// Whether two words side by side stand in two cells: their gap is wider than one and a half of their font size. A
    /// text recognizer reads the cells of a row as lines of their own, and the height of its line, a scan's only size,
    /// is unsure by a third (#167): between two of its lines, a gap wider than the smaller size, no space, is a cell's.
    static func isCellGap(between previous: ExtractedWord, and word: ExtractedWord) -> Bool {
        let gap = word.frame.x - previous.frame.maxX
        if let line = previous.recognizedLine, let next = word.recognizedLine, line != next {
            return gap > max(8, min(previous.fontSize, word.fontSize))
        }
        return gap > max(8, 1.5 * max(previous.fontSize, word.fontSize))
    }

    /// Where the text of words, left to right, starts: past a list marker if they start with one.
    ///
    /// - Parameter words: At least one word.
    private static func textStart(of words: ArraySlice<ExtractedWord>) -> Double {
        let first = words.startIndex
        if bulletMarks.contains(words[first].text), words.count > 1 { return words[first + 1].frame.x }
        return words[first].frame.x
    }

    private static func isPlaceable(_ frame: Rect) -> Bool {
        [frame.x, frame.y, frame.width, frame.height].allSatisfy(\.isFinite) && frame.width >= 0 && frame.height >= 0
    }

    /// Two boxes on the same line: they share at least half the height of the smaller.
    private static func overlaps(_ a: Rect, _ b: Rect) -> Bool {
        let shared = min(a.maxY, b.maxY) - max(a.y, b.y)
        return shared >= 0.5 * min(a.height, b.height)
    }

    // MARK: Headers, footers and page numbers

    /// Lines at the top or the bottom of the pages that repeat on two pages or more, digits aside, and page numbers.
    private static func removeRepeated(_ pageLines: inout [[PageLine]], pages: [ExtractedPage], leftOut: inout [LeftOutText]) {
        func isMargin(_ line: PageLine, of page: ExtractedPage) -> Bool {
            line.frame.y < page.height * 0.08 || line.frame.maxY > page.height * 0.92
        }
        func key(_ line: PageLine) -> String {
            String(line.text.folded.map { $0.isNumber ? "#" : $0 })
        }
        var pagesOfKey: [String: Set<Int>] = [:]
        for (index, lines) in pageLines.enumerated() {
            for line in lines where isMargin(line, of: pages[index]) { pagesOfKey[key(line), default: []].insert(index) }
        }
        for index in pageLines.indices {
            pageLines[index] = pageLines[index].filter { line in
                guard isMargin(line, of: pages[index]) else { return true }
                if NoiseReader.isPageNumber(line.text) {
                    leftOut.append(LeftOutText(text: line.text, span: nil, reason: .pageNumber))
                    return false
                }
                if pages.count > 1, (pagesOfKey[key(line)]?.count ?? 0) >= 2 {
                    leftOut.append(LeftOutText(text: line.text, span: nil, reason: .repeatedOnPages))
                    return false
                }
                return true
            }
        }
    }

    // MARK: Columns

    enum Side { case left, right }

    struct ColumnSplit {
        let gutter: Double
        /// The left column holds mostly dates: the page is a table, read row by row.
        let isTable: Bool
        let main: Side
    }

    /// An empty corridor that runs down the pages with text on both sides: a sidebar, or the date column of a table.
    ///
    /// Every cell's right edge is a candidate gutter. The cells' starts and ends are sorted once, and each candidate
    /// counts the cells on its left, on its right and across it with binary searches in them.
    private static func columns(of lines: [PageLine], width: Double, work: inout AnalysisWork) throws -> ColumnSplit? {
        let cells = lines.flatMap(\.cells)
        guard cells.count >= 6 else { return nil }
        try work.count(4 * AnalysisWork.sortSteps(cells.count))
        let ends = cells.map(\.frame.maxX).sorted()
        let starts = cells.map(\.frame.x).sorted()
        // A cell is wholly left of a gutter once the gutter is past its start and not before its end
        let wholly = cells.map { Passing(at: max($0.frame.x, $0.frame.maxX), strictly: $0.frame.x >= $0.frame.maxX) }.sorted()
        let candidates = Set(ends.map { ($0 * 2).rounded() / 2 }).filter { $0 > width * 0.12 && $0 < width * 0.8 }.sorted()
        var best: (gutter: Double, corridor: Double)?
        for edge in candidates {
            try work.count(3 * (Int.bitWidth - cells.count.leadingZeroBitCount))
            let gutter = edge + 0.5
            let leftCount = firstIndex(in: ends) { $0 > gutter }
            let startsBefore = firstIndex(in: starts) { $0 >= gutter }
            let rightCount = cells.count - startsBefore
            let crossing = startsBefore - firstIndex(in: wholly) { !$0.isPassed(by: gutter) }
            guard Double(crossing) <= Double(cells.count) * 0.03, leftCount * 7 >= cells.count, rightCount * 7 >= cells.count,
                  leftCount > 0, startsBefore < starts.count else { continue }
            let corridor = starts[startsBefore] - ends[leftCount - 1]
            if corridor >= 12, corridor > (best?.corridor ?? 0) { best = (ends[leftCount - 1] + corridor / 2, corridor) }
        }
        guard let gutter = best?.gutter else { return nil }
        try work.count(3 * cells.count)
        let left = cells.filter { $0.frame.maxX <= gutter }
        let right = cells.filter { $0.frame.x >= gutter }
        // A table's left column holds dates and labels; a sidebar's holds a flow of its own. Headings count for neither.
        let content = left.filter { SectionVocabulary.kind(ofHeading: $0.text) == nil }
        let labels = content.filter { isLabelOrDate($0.text) }.count
        if !content.isEmpty, Double(labels) >= Double(content.count) * 0.5 {
            return ColumnSplit(gutter: gutter, isTable: true, main: .left)
        }
        // A right column of dates beside the entries of a section that dates them is the date column of a table, as on
        // a page with a line across it (#520): read as a sidebar, its years would leave their entries
        if try isDateColumn(of: lines, gutter: gutter, work: &work) {
            return ColumnSplit(gutter: gutter, isTable: true, main: .left)
        }
        let largestLeft = left.map(\.fontSize).max() ?? 0
        let largestRight = right.map(\.fontSize).max() ?? 0
        let main: Side
        if largestLeft != largestRight {
            main = largestLeft > largestRight ? .left : .right
        } else {
            main = gutter > width / 2 ? .left : .right
        }
        return ColumnSplit(gutter: gutter, isTable: false, main: main)
    }

    /// The sections whose entries the import reads with their dates. A skill, a language or an interest takes none: a
    /// date beside it would be read as one. A heading of alternatives ("Skills & Certifications") names none of them.
    private static let datedSections: Set<SectionKind> = [.experience, .education, .certifications]

    /// Whether the cells right of the gutter are the date column of a table (#520), by an allow rule: every line with a
    /// cell there holds there only dates alone (`DateReader.isOneDateAlone`), beside a cell on the left, and is no
    /// heading; it stands in the head, above every heading, or under a last heading that names a section whose entries
    /// the import reads with their dates. The head may hold other text there, as contacts beside the name (#1052), when
    /// at least one date stands so under a heading: a sidebar holds more than that below the head. Anything else keeps the sidebar's reading: a certification with its year, a
    /// skill with its years, a role with its period, or years beside skills.
    private static func isDateColumn(of lines: [PageLine], gutter: Double, work: inout AnalysisWork) throws -> Bool {
        try work.count(lines.reduce(lines.count) { $0 + $1.cells.count })
        var section: SectionKind?
        var headHoldsText = false
        var datesAnEntry = false
        for line in lines {
            let headings = line.cells.compactMap { SectionVocabulary.kind(ofHeading: $0.text)?.kind }
            section = headings.first ?? section
            let right = line.cells.filter { $0.frame.x >= gutter }
            guard !right.isEmpty else { continue }
            let isInADatedPart = section.map(datedSections.contains) ?? true
            guard headings.isEmpty, isInADatedPart else { return false }
            let isDates = line.cells.contains { $0.frame.maxX <= gutter } && right.allSatisfy { DateReader.isOneDateAlone($0.text) }
            guard isDates || section == nil else { return false }
            if section == nil { headHoldsText = headHoldsText || !isDates } else { datesAnEntry = true }
        }
        return datesAnEntry || !headHoldsText
    }

    /// A date, or the label of a row: a personal detail, a Europass row, a language, a document's title, a bullet row.
    private static func isLabelOrDate(_ text: String) -> Bool {
        if !DateReader.periods(in: text).isEmpty || text.hasSuffix(":") || text.hasPrefix("•") { return true }
        if EntryVocabulary.personalLabel(text) != nil || EntryVocabulary.entryLabel(text) != nil || EntryVocabulary.isDocumentTitle(text) {
            return true
        }
        let piece = Piece(text: text, span: SourceSpan(0, text.unicodeScalars.count))
        return SectionVocabulary.isLanguageLabel(text) || (LanguageReader.languageName(in: piece) != nil && text.words.count <= 2)
    }

    /// Where a gutter passes a cell wholly: at the point, or only past it.
    private struct Passing: Comparable {
        let at: Double
        let strictly: Bool

        func isPassed(by gutter: Double) -> Bool {
            strictly ? at < gutter : at <= gutter
        }

        static func < (a: Passing, b: Passing) -> Bool {
            (a.at, a.strictly ? 1 : 0) < (b.at, b.strictly ? 1 : 0)
        }
    }

    /// The first index of a sorted array where `isPast` holds, or its count: `isPast` must hold from some index on.
    static func firstIndex<Value>(in sorted: [Value], where isPast: (Value) -> Bool) -> Int {
        var low = 0
        var high = sorted.count
        while low < high {
            let middle = (low + high) / 2
            if isPast(sorted[middle]) { high = middle } else { low = middle + 1 }
        }
        return low
    }

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        return sorted[sorted.count / 2]
    }
}
