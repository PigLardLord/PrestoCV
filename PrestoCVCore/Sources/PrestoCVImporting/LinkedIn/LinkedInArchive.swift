import Foundation
import PrestoCVDomain

/// LinkedIn's data archive, its files already read (#166): the canonical text holds the cells of the columns
/// `LinkedInColumns` names, a line each, a row after the other, and every value quotes its cells. A cell that fits no
/// field, such as one past the header's columns, stays visible as text not imported.
struct LinkedInArchive {
    typealias Cells = [LinkedInColumns.Field: [Piece]]

    let document: SourceDocument
    /// The rows of each file the import reads, as the lines of their cells by field: those of a file that has its
    /// required columns, and the blocks of the file's lines.
    private let rows: [String: [Cells]]
    private let sections: [Section]

    /// - Parameter files: the archive's files by name, such as "Positions.csv"; a file the import does not read is
    ///   ignored, and a missing one is no error.
    /// - Throws: what `CSVReader` throws for a file; `ImportError.empty` when no cell it reads holds text.
    init(_ files: [String: Data], limits: CSVLimits) throws {
        var text = CanonicalText(maximumLines: limits.maximumLines)
        var rows: [String: [Cells]] = [:]
        var sections: [Section] = []
        for file in LinkedInColumns.files {
            guard let data = files[file.name] else { continue }
            let first = text.blocks.count
            rows[file.name] = try Self.cells(of: file, in: data, limits: limits, into: &text)
            sections.append(Section(kind: Self.kind(of: file), heading: nil, blocks: Array(text.blocks[first...]), languages: []))
        }
        guard !text.blocks.isEmpty else { throw ImportError.empty }
        document = SourceDocument(format: .linkedInArchive, text: String(text.scalars), blocks: text.blocks)
        self.rows = rows
        self.sections = sections
    }

    private static func kind(of file: LinkedInColumns.File) -> SectionKind {
        switch file.name {
        case LinkedInColumns.profile.name: .header
        case LinkedInColumns.education.name: .education
        case LinkedInColumns.skills.name: .skills
        case LinkedInColumns.languages.name: .languages
        case LinkedInColumns.certifications.name: .certifications
        default: .experience
        }
    }

    /// The cells of the rows of a file, its lines added to the text; no row when the file lacks a required column.
    private static func cells(
        of file: LinkedInColumns.File, in data: Data, limits: CSVLimits, into text: inout CanonicalText
    ) throws -> [Cells] {
        var placed: [Cells] = []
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
            if placeable { placed.append(cells) }
        }
        return placed
    }

    /// The draft, through the final gate; what no value holds is text not imported.
    func reading() throws -> CVReader.Reading {
        var cv = ImportedCV()
        if let cells = rows[LinkedInColumns.profile.name]?.first { cv.person = Self.person(cells) }
        for cells in rows[LinkedInColumns.positions.name] ?? [] where cells.values.contains(where: { !$0.isEmpty }) {
            try Task.checkCancellation()
            var entry = ImportedExperience()
            entry.employer = Self.quote(cells[.employer])
            entry.role = Self.quote(cells[.role])
            entry.location = Self.quote(cells[.location])
            entry.details = Self.lines(cells[.details])
            (entry.period, entry.check) = Self.period(of: cells)
            cv.experience.append(entry)
        }
        for cells in rows[LinkedInColumns.education.name] ?? [] where cells.values.contains(where: { !$0.isEmpty }) {
            try Task.checkCancellation()
            var entry = ImportedEducation()
            entry.school = Self.quote(cells[.school])
            entry.degree = Self.quote(cells[.degree])
            entry.details = Self.lines(cells[.details])
            (entry.period, entry.check) = Self.period(of: cells)
            cv.education.append(entry)
        }
        cv.skills = (rows[LinkedInColumns.skills.name] ?? []).compactMap { Self.quote($0[.name]) }
        for cells in rows[LinkedInColumns.languages.name] ?? [] {
            try Task.checkCancellation()
            if let language = Self.language(cells) { cv.languages.append(language) }
        }
        for cells in rows[LinkedInColumns.certifications.name] ?? [] {
            try Task.checkCancellation()
            if let certification = Self.certification(cells) { cv.certifications.append(certification) }
        }
        let result = ImportResult(document: document, cv: cv, language: nil, unplaced: [], leftOut: [])
        let swept = Remainder.swept(ImportGrounding.enforced(result), sections: sections)
        return CVReader.Reading(result: swept, sections: sections)
    }

    /// The person of the first row of Profile.csv: the name is the first name and the last, the title the headline.
    private static func person(_ cells: Cells) -> ImportedPerson {
        var person = ImportedPerson()
        person.name = quote((cells[.firstName] ?? []) + (cells[.lastName] ?? []))
        person.title = quote(cells[.headline])
        person.location = quote(cells[.location])
        person.summary = quote(cells[.summary])
        return person
    }

    /// A language of a row of Languages.csv: LinkedIn's "Native or bilingual proficiency" is the native level, and
    /// every other level is its own words, to check: LinkedIn's levels are not CEFR's (the owner's decision D2). A row
    /// without a name is no language.
    private static func language(_ cells: Cells) -> ImportedLanguage? {
        guard let name = quote(cells[.name]) else { return nil }
        var language = ImportedLanguage(name: name)
        guard let level = cells[.proficiency], let first = level.first else { return language }
        if level.count == 1, isNativeLevel(first.text) {
            language.level = Sourced(value: .native, spans: [first.span], reading: .languageLevel)
        } else {
            language.levelWords = quote(level, check: .levelNotCEFR)
        }
        return language
    }

    /// Whether a cell is LinkedIn's native level, `Native or bilingual proficiency`, with case and the spaces around and
    /// between its words ignored. Nothing like it is native: "Not native" or "Native proficiency" are not LinkedIn's
    /// words, and going to check is the safe way to fail.
    static func isNativeLevel(_ text: String) -> Bool {
        text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ") == "native or bilingual proficiency"
    }

    /// A certification of a row of Certifications.csv: its name, the authority, the year it started and the address,
    /// when the cell is a web address. A row without a name is none.
    private static func certification(_ cells: Cells) -> ImportedCertification? {
        guard let name = quote(cells[.name]) else { return nil }
        var certification = ImportedCertification(name: name)
        certification.issuer = quote(cells[.issuer])
        certification.year = year(cells[.start])
        if let link = cells[.link], link.count == 1, let address = WebLink(link[0].text) {
            certification.link = Sourced(value: address, spans: [link[0].span])
        }
        return certification
    }

    /// The year of a date cell of one line, "Jan 2021" or "2021"; none for a cell that is no one date of the years the
    /// reader knows.
    private static func year(_ cell: [Piece]?) -> Sourced<Int>? {
        guard let cell, cell.count == 1, let start = date(cell[0].text) else { return nil }
        return Sourced(value: start.year, spans: [cell[0].span], reading: .year)
    }

    private static func lines(_ cell: [Piece]?) -> [Sourced<String>] {
        (cell ?? []).map { $0.trimmed() }.filter { !$0.isEmpty }.map { $0.quote() }
    }

    /// The period of a row's date cells, or the reason to check it when they give none; neither when it has no date.
    private static func period(of cells: Cells) -> (Sourced<ImportedPeriod>?, CheckReason?) {
        let start = cells[.start] ?? [], end = cells[.end] ?? []
        guard !start.isEmpty || !end.isEmpty else { return (nil, nil) }
        let period = period(start, end)
        return (period, period == nil ? .periodUnreadable : nil)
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

    /// The one date a cell is, "Jan 2020" or "2020", of the years the reader knows; none for anything else. A period and
    /// a single date read through it.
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

    private static func quote(_ lines: [Piece]?, check: CheckReason? = nil) -> Sourced<String>? {
        guard let lines, !lines.isEmpty else { return nil }
        let text = lines.map(\.text).joined(separator: " ")
        return Sourced(value: text, spans: lines.map(\.span), reading: nil, check: check)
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
