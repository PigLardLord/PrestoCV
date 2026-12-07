import Foundation

/// LinkedIn's data archive, its files already read (#166): the canonical text holds the cells of the columns
/// `LinkedInColumns` names, a line each, a row after the other, and every value quotes its cells. A cell that fits no
/// field, such as one past the header's columns, stays visible as text not imported.
struct LinkedInArchive {
    typealias Cells = [LinkedInColumns.Field: [Piece]]

    let document: SourceDocument
    /// The lines of each row's cells by field, for the rows of a file that has its required columns.
    private let positions: [Cells]

    /// - Parameter files: the archive's files by name, such as "Positions.csv"; a file the import does not read is
    ///   ignored, and a missing one is no error.
    /// - Throws: what `CSVReader` throws for a file; `ImportError.empty` when no cell it reads holds text.
    init(_ files: [String: Data], limits: CSVLimits) throws {
        var text = CanonicalText(maximumLines: limits.maximumLines)
        var positions: [Cells] = []
        let file = LinkedInColumns.positions
        if let data = files[file.name] {
            let rows = try CSVReader.rows(of: data, limits: limits)
            let fields = LinkedInColumns.fields(of: rows.first ?? [], in: file)
            let placeable = file.required.isSubset(of: fields.compactMap { $0 })
            for row in rows.dropFirst() {
                var cells: Cells = [:]
                // A cell past the header's columns is read, to be shown as text not imported; one of a column the
                // table does not name is never read
                for (column, cell) in row.enumerated() where column >= fields.count || fields[column] != nil {
                    let lines = try text.append(cell)
                    if column < fields.count, let field = fields[column] { cells[field] = lines }
                }
                if placeable { positions.append(cells) }
            }
        }
        guard !text.blocks.isEmpty else { throw ImportError.empty }
        document = SourceDocument(format: .linkedInArchive, text: String(text.scalars), blocks: text.blocks)
        self.positions = positions
    }

    /// The positions, through the final gate; what no value holds is text not imported.
    func reading() throws -> CVReader.Reading {
        var cv = ImportedCV()
        for cells in positions where cells.values.contains(where: { !$0.isEmpty }) {
            try Task.checkCancellation()
            var entry = ImportedExperience()
            entry.employer = Self.quote(cells[.employer])
            entry.role = Self.quote(cells[.role])
            entry.location = Self.quote(cells[.location])
            entry.details = (cells[.details] ?? []).map { $0.trimmed() }.filter { !$0.isEmpty }.map { $0.quote() }
            let start = cells[.start] ?? [], end = cells[.end] ?? []
            if !start.isEmpty || !end.isEmpty {
                entry.period = Self.period(start, end)
                if entry.period == nil { entry.check = .periodUnreadable }
            }
            cv.experience.append(entry)
        }
        let section = Section(kind: .experience, heading: nil, blocks: document.blocks, languages: [])
        let result = ImportResult(document: document, cv: cv, language: nil, unplaced: [], leftOut: [])
        let swept = Remainder.swept(ImportGrounding.enforced(result), sections: [section])
        return CVReader.Reading(result: swept, sections: [section])
    }

    /// The period of two date cells, "Jan 2020" or "2020" each. An empty end is the job the person holds now, as
    /// LinkedIn leaves it empty (the owner's decision of 2026-12-07). None when a cell is not one date the reader
    /// knows, or the end comes before the start (R6: the CV's rule).
    static func period(started: String, finished: String) -> ImportedPeriod? {
        let end: ImportedPeriod.End? = finished.isEmpty ? .current : date(finished).map { .date($0) }
        guard let start = date(started), let end else { return nil }
        let period = ImportedPeriod(start: start, end: end)
        return EntryReader.isReadable(period) ? period : nil
    }

    private static func date(_ cell: String) -> YearMonth? {
        let matches = DateReader.periods(in: cell)
        guard matches.count == 1, matches[0].period.end == nil, cell[matches[0].range] == cell[...] else { return nil }
        return matches[0].period.start
    }

    /// A date is one line: a cell of more gives no period.
    private static func period(_ start: [Piece], _ end: [Piece]) -> Sourced<ImportedPeriod>? {
        guard start.count == 1, end.count <= 1 else { return nil }
        guard let period = period(started: start[0].text, finished: end.first?.text ?? "") else { return nil }
        return Sourced(value: period, spans: (start + end).map(\.span), reading: .period, check: nil)
    }

    private static func quote(_ lines: [Piece]?) -> Sourced<String>? {
        guard let lines, !lines.isEmpty else { return nil }
        let text = lines.map(\.text).joined(separator: " ")
        return Sourced(value: text, spans: lines.map(\.span), reading: nil, check: nil)
    }

    /// The canonical text as it grows: each line of a cell, without the white space around it, is a block.
    private struct CanonicalText {
        private(set) var scalars = String.UnicodeScalarView()
        private(set) var blocks: [SourceBlock] = []
        private var count = 0
        private let maximumLines: Int

        init(maximumLines: Int) {
            self.maximumLines = maximumLines
        }

        /// - Throws: `LimitReached(.lines)` when the text would pass its bound of lines (R8): a block, its piece and
        ///   its scalars are made for each, so the memory follows the lines, not the bytes of the file.
        mutating func append(_ cell: String) throws -> [Piece] {
            try cell.split(separator: "\n").map { $0.trimmingSpaces() }.filter { !$0.isEmpty }.map { line in
                guard blocks.count < maximumLines else { throw LimitReached(.lines) }
                if !blocks.isEmpty {
                    scalars.append("\n")
                    count += 1
                }
                let start = count
                scalars.append(contentsOf: line.unicodeScalars)
                count += line.unicodeScalars.count
                let span = SourceSpan(start, count)
                blocks.append(SourceBlock(
                    index: blocks.count, span: span, cells: [span], kind: .line, isEmphasized: false, followsGap: false,
                    page: nil, frame: nil, column: nil, fontSize: nil, firstCellLook: nil
                ))
                return Piece(text: String(line), span: span)
            }
        }
    }
}
