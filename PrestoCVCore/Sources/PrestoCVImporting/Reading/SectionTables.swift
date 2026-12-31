/// The tables of an experience or education section, told from the lines between them (ADR 0027). A Markdown table's
/// header row is markup, never data, and each table is read by its own header. Where the header names the columns, each
/// cell of a row with as many cells becomes a labelled line, the first one opening an entry. Any other row, and the
/// rows of a table with no known column name, are read by their dates like the rest of the section and are flagged.
struct SectionTables {
    typealias Line = EntryReader.Line

    /// A part of a section, read on its own: the rows of one table whose header names the columns, or everything else.
    enum Part {
        case columns([Line])
        /// The lines read by their dates; `true` where they are rows of a table the header does not explain.
        case ordinary([Line], Bool)

        /// The part by the blocks of its lines, to tell two cuts of a section apart.
        var blocks: [Int] {
            switch self {
            case .columns(let rows): [-1] + rows.map(\.block.index)
            case .ordinary(let held, let isDoubtful): [isDoubtful ? -3 : -2] + held.map(\.block.index)
            }
        }

        /// The part with one more line of description: a mapped part gets it as a line with no label, which the
        /// labelled reading keeps as a detail of the entry open above.
        fileprivate func appending(_ line: Line) -> Part {
            switch self {
            case .columns(let rows): return .columns(rows + [line])
            case .ordinary(let held, let isDoubtful): return .ordinary(held + [line], isDoubtful)
            }
        }
    }

    /// What tells how many of the undated lines under a row head the dated entry after them.
    enum HeadingEvidence {
        /// The lines above the date alone.
        case linesAbove
        /// The whole entry, the lines under its date too (#545).
        case wholeEntry
    }

    /// The section's lines.
    private let lines: [Line]
    /// The segments of a line read alone, each with the part of an entry its words name.
    private let segments: (Line) -> [EntryReader.Segment]

    init(lines: [Line], segments: @escaping (Line) -> [EntryReader.Segment]) {
        self.lines = lines
        self.segments = segments
    }

    /// Cuts the section into its tables and the lines between them, and leaves the header rows out.
    func parts(headingsBy evidence: HeadingEvidence, findings: inout Findings) -> [Part] {
        let headings = evidence == .wholeEntry ? headingsOfWholeEntries() : [:]
        var parts: [Part] = []
        var open: Table?
        for (place, line) in lines.enumerated() {
            if line.block.kind == .tableHeader {
                findings.leaveOut(line.block, .markup)
                open = Table(header: line)
            } else if open?.holds(line) == true {
                open?.read(line, into: &parts)
            } else if let table = open, continues(table, at: place, after: parts.last, headings: headings) {
                // A line with no date right under a row is that job's description, not an entry of its own
                open?.goOn(with: line)
                parts[parts.count - 1] = parts[parts.count - 1].appending(line)
            } else {
                open = nil
                Self.add(line, isDoubtful: false, to: &parts)
            }
        }
        return parts
    }

    /// Adds a line read by its dates to the part before it, or opens a part where that one is of another kind.
    private static func add(_ line: Line, isDoubtful: Bool, to parts: inout [Part]) {
        if case .ordinary(let held, let flag)? = parts.last, flag == isDoubtful {
            parts[parts.count - 1] = .ordinary(held + [line], flag)
        } else {
            parts.append(.ordinary([line], isDoubtful))
        }
    }

    // MARK: The rows of a table

    /// The table being read, from its header on.
    private struct Table {
        private let header: Header
        /// The block of the table's last line: its header, a row, or a line of description under a row.
        private var lastBlock: Int
        /// Whether the part being read holds rows of this table, mapped by its header.
        private(set) var hasMappedRows = false
        private var lastRowWasMapped = true
        private var headerIsDistrusted = false
        /// A short row after a gap that the header cannot place may be the heading of a new table, whatever its words:
        /// the rows after it stay mapped by the header (an omitted cell is the likelier reading) but are flagged until
        /// the next header, so a value may land in a wrong field only where the person is asked to check it.
        private var isAfterUnplacedShortRow = false

        init(header line: Line) {
            header = Header(line)
            lastBlock = line.block.index
        }

        /// Whether a line is the table's next row. A row is written between the table's bars and follows the one
        /// before; a blank line between two rows keeps the table when the row is about the header's size (one cell more
        /// or fewer), and that size is flagged. A much shorter or longer bar line after a gap is a heading or prose,
        /// and ends the table. Cells set apart by tabs or a wide gap are a line of their own.
        func holds(_ line: Line) -> Bool {
            guard line.block.isTableRow, line.block.index == lastBlock + 1 else { return false }
            let (cells, columns) = (line.cells.count, header.names.count)
            let hasARowsSize = line.block.followsGap ? cells > 1 && abs(cells - columns) <= 1
                : cells > 1 || cells == columns
            let mayEndTheTable = line.block.followsGap || !lastRowWasMapped
            return hasARowsSize && !(mayEndTheTable && header.isContradicted(by: line))
        }

        /// Keeps the table open after a line of description under its last row.
        mutating func goOn(with line: Line) {
            lastBlock = line.block.index
        }

        /// Reads the table's next row: by the header where it explains the row, by its dates otherwise.
        mutating func read(_ row: Line, into parts: inout [Part]) {
            lastBlock = row.block.index
            if header.isReplaced(by: row) { headerIsDistrusted = true }
            let isToCheck = isAfterUnplacedShortRow
            if row.block.followsGap, row.cells.count < header.names.count { isAfterUnplacedShortRow = true }
            lastRowWasMapped = !headerIsDistrusted && header.explains(row)
            guard lastRowWasMapped else { return SectionTables.add(row, isDoubtful: true, to: &parts) }
            let cells = header.labelled(row, isToCheck: isToCheck)
            if case .columns(let held)? = parts.last, hasMappedRows {
                parts[parts.count - 1] = .columns(held + cells)
            } else {
                parts.append(.columns(cells))
                hasMappedRows = true
            }
        }
    }

    // MARK: The header of a table

    /// A table's header row: the part of an entry each column names, nil for a name the vocabulary does not know.
    private struct Header {
        let names: [EntryVocabulary.EntryLabel?]

        init(_ line: Line) {
            names = line.cells.map { EntryVocabulary.entryLabel($0.text) }
        }

        /// Whether the header tells what each cell of the row is.
        func explains(_ row: Line) -> Bool {
            names.contains { $0 != nil } && row.cells.count == names.count && !isContradicted(by: row)
        }

        /// The row's cells that hold text, each a line labelled with its column's name.
        func labelled(_ row: Line, isToCheck: Bool) -> [Line] {
            var cells: [Line] = []
            for (column, cell) in row.cells.enumerated() where !cell.text.isEmpty {
                var line = Line(block: row.block, cells: [cell], isBullet: false, isProse: false)
                line.label = names[column]
                line.labelValue = [cell]
                line.opensRow = cells.isEmpty
                line.isToCheck = isToCheck
                cells.append(line)
            }
            return cells
        }

        /// Whether a row's own content contradicts the header: the header has a period column, and a cell that is a
        /// period on its own stands in another column than the header's, or than where one omitted or extra cell puts
        /// it. Such a row is never mapped by the header; read by its dates, it is the safe way to fail, whatever the
        /// row's size. Right under a mapped row it is only flagged; after a gap or an unmapped row it ends the table.
        func isContradicted(by row: Line) -> Bool {
            guard let periodColumn = names.firstIndex(of: .period) else { return false }
            // A row one cell shorter or longer than the header is flagged anyway; its period cell is where one omitted
            // (or one extra) cell before it puts it, so that is no contradiction.
            let shift = row.cells.count - names.count
            let explained = abs(shift) == 1 ? periodColumn + shift : periodColumn
            return row.cells.enumerated().contains { column, cell in
                column != periodColumn && column != explained && Self.isPeriodAlone(cell)
            }
        }

        /// Whether a bar line after a blank line, one cell short of the header, names a column of its own (`Selected
        /// work | 2018 – 2020 | Summary`): it is the heading of a new section, not an employer-less row, so the header
        /// is no longer trusted and the rows after it are read without it, flagged. A short row with no such cell stays
        /// a flagged row of the table.
        func isReplaced(by row: Line) -> Bool {
            guard row.block.followsGap, row.cells.count < names.count else { return false }
            return row.cells.contains {
                EntryVocabulary.entryLabel($0.text) != nil
                    || Self.headingWords.contains(SectionVocabulary.key($0.text))
            }
        }

        /// Words a column or section heading uses for its text column, which the entry labels do not name. A row of
        /// data and a heading cannot otherwise be told apart by their cells, so a short row with none of these stays a
        /// row.
        private static let headingWords: Set<String> = [
            "summary", "notes", "note", "details", "description", "highlights", "overview",
            "riepilogo", "sintesi", "dettagli", "descrizione",
            "zusammenfassung", "notizen", "beschreibung",
            "resumen", "notas", "detalles", "descripcion", "resume", "resumo", "detalhes", "descricao",
        ]

        private static func isPeriodAlone(_ cell: Piece) -> Bool {
            let text = cell.text.trimmingCharacters(in: .whitespaces)
            guard let match = DateReader.periods(in: text).first else { return false }
            return text[match.range].trimmingCharacters(in: .whitespaces) == text
        }
    }

    // MARK: The lines under a row

    /// Whether a line with no date, right under a row of the table being read, goes on with that row's entry.
    /// The undated lines just before the next dated line that its heading takes (`headsADatedEntry`) are that entry's
    /// when the ordinary reader can take them so (no bullet, no prose, no gap, no table row): none of them is a detail,
    /// they name its employer and role. The lines before those are still the row's.
    private func continues(_ table: Table, at place: Int, after last: Part?, headings: [Int: Int]) -> Bool {
        let line = lines[place]
        guard !line.block.followsGap, line.period == nil, line.label == nil, !line.isDurationOnly else { return false }
        switch last {
        case .columns?:
            return !headsADatedEntry(from: place, headings: headings) && table.hasMappedRows
        case .ordinary(_, let isDoubtful)?:
            // Only a mapped row keeps a line under it as its detail: the rows the header does not explain are read by
            // their dates, where a line under a row's date is a part of its heading
            return !headsADatedEntry(from: place, headings: [:]) && isDoubtful
        case nil:
            return false
        }
    }

    /// Whether the line at `start`, with the undated lines after it, is the heading of the dated line that ends the run
    /// with no gap between: one of the lines right above the date that its heading takes (`headings`, by default what
    /// the lines above a date hold: see `usualHeading`). A line further up stays the row's when it reads as a
    /// description; one that may name a part of a heading stays the next entry's, for the person
    /// to check.
    private func headsADatedEntry(from start: Int, headings: [Int: Int]) -> Bool {
        guard let date = nextDate(from: start), let usual = usualHeading(of: lines[date]) else {
            return false
        }
        let above = date - start
        return above <= (headings[date] ?? usual) || above <= usual && mayNameAPart(lines[start])
    }

    /// The dated line that ends the run of undated lines from `start`, with no gap, table row, bullet, prose, label or
    /// duration in it, and at most two lines above the date: no heading takes more.
    private func nextDate(from start: Int) -> Int? {
        for place in start..<min(lines.count, start + 3) {
            let line = lines[place]
            if line.block.followsGap || line.block.isTableRow || line.isBullet || line.isProse { return nil }
            if line.period != nil { return place > start ? place : nil }
            if line.label != nil || line.isDurationOnly { return nil }
        }
        return nil
    }

    /// The lines above a dated line that its heading takes, by those lines alone: the employer and the role above a
    /// date alone, the employer above a dated line that holds the role. Nil for an undated line.
    private func usualHeading(of line: Line) -> Int? {
        guard let period = line.period else { return nil }
        return line.cells.count == 1 && line.cells[0].trimmed().text == period.piece.text ? 2 : 1
    }

    /// The lines right above each dated line, by its place, that its heading takes, where a table row may hold the
    /// lines above it (#545). A heading names the entry's two main parts, the role and the employer (the degree and the
    /// school): no more lines above a date than the usual ones, and none for a part the dated line itself or the lines
    /// right under it name, as a role written under its dates. A line under a date names its parts when it is no
    /// description, no place and no bullet, and is not the next date's heading.
    private func headingsOfWholeEntries() -> [Int: Int] {
        guard lines.contains(where: { $0.block.kind == .tableHeader }) else { return [:] }
        var sizes: [Int: Int] = [:]
        for date in lines.indices.reversed() {
            guard let usual = usualHeading(of: lines[date]) else { continue }
            var named = usual == 2 ? 0 : partsNamed(by: lines[date])
            var below = date + 1
            while below < lines.count, isOwnLine(at: below, sizes: sizes) {
                let parts = partsNamed(by: lines[below])
                guard parts > 0 else { break }
                named += parts
                below += 1
            }
            sizes[date] = min(usual, max(0, 2 - named))
        }
        return sizes
    }

    /// Whether the line under a date may be that date's own: undated, after no gap, no table row, bullet, prose, label
    /// or duration, and not one of the lines the next date's heading takes.
    private func isOwnLine(at place: Int, sizes: [Int: Int]) -> Bool {
        let line = lines[place]
        guard line.period == nil, line.label == nil, !line.isDurationOnly, !line.block.followsGap,
              !line.block.isTableRow, !line.isBody else { return false }
        guard let next = nextDate(from: place) else { return true }
        return next - place > sizes[next] ?? 0
    }

    /// How many main parts of a heading a line names: a role or an employer (a degree or a school) by their words, or a
    /// name no list knows, its words capitalised ("Planner", "Harbor Systems"). A place names none, nor do words in
    /// lower case no list knows, as a description is written ("Supported pupils").
    private func partsNamed(by line: Line) -> Int {
        segments(line).filter { segment in
            switch segment.part {
            case .primary, .secondary: true
            case .unknown: isCapitalised(segment.piece)
            case .location, .address: false
            }
        }.count
    }

    /// Whether a line may name a part of a heading: a main part, a place or an address, or words all capitalised.
    private func mayNameAPart(_ line: Line) -> Bool {
        segments(line).contains { segment in
            segment.part != .unknown || isCapitalised(segment.piece)
        }
    }

    /// Whether every word of a piece opens with a capital, as a name is written.
    private func isCapitalised(_ piece: Piece) -> Bool {
        let words = piece.words
        return !words.isEmpty && words.allSatisfy { $0.first?.isUppercase == true }
    }
}
