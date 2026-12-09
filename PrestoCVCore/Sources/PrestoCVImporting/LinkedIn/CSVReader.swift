import Foundation

/// The bounds of one CSV file of an archive (R8): its bytes, checked before it is read, then its rows, its header
/// included, the columns of a row and the characters of a cell, checked as it is read, and the lines its cells make,
/// checked as the archive builds its text.
struct CSVLimits: Hashable, Sendable {
    let maximumBytes: Int
    let maximumRows: Int
    let maximumColumns: Int
    let maximumCellCharacters: Int
    /// The lines of text the file's cells make, a cell of several lines counting each: the canonical text and its
    /// blocks grow with them, not with the bytes.
    let maximumLines: Int

    /// A career holds tens of positions of a few columns, and a description a few thousand characters: the bounds are
    /// well above them.
    static let standard = CSVLimits(
        maximumBytes: 2_000_000, maximumRows: 5_000, maximumColumns: 100, maximumCellCharacters: 10_000,
        maximumLines: 10_000
    )
}

/// Reads the rows of a CSV file as RFC 4180 writes them, and tolerates what it does not: a UTF-8 byte order mark is
/// skipped, a line ends at LF, CRLF or CR, a quote opens only at the start of a cell, where a doubled quote is a quote
/// and commas and line breaks are text. A blank row is skipped. Nothing is evaluated: a cell like a formula is text.
enum CSVReader {

    /// - Throws: `LimitReached` at a bound of `limits`; `ImportError.unreadable` for bytes that are not UTF-8 or a
    ///   quote that never closes, so that no part of such a file is read.
    static func rows(of data: Data, limits: CSVLimits) throws -> [[String]] {
        guard data.count <= limits.maximumBytes else { throw LimitReached(.bytes) }
        guard let text = String(validating: data, as: UTF8.self) else { throw ImportError.unreadable }
        var scalars = text.unicodeScalars[...]
        if scalars.first == "\u{FEFF}" { scalars = scalars.dropFirst() }
        var rows = Rows(limits: limits)
        var quoted = false
        while let scalar = scalars.popFirst() {
            if quoted, scalar == "\"" {
                if scalars.first == "\"" { try rows.add(scalars.removeFirst()) } else { quoted = false }
            } else if scalar == "\r" || scalar == "\n" {
                if scalar == "\r", scalars.first == "\n" { scalars.removeFirst() }
                if quoted { try rows.add("\n") } else { try rows.endRow() }
            } else if quoted {
                try rows.add(scalar)
            } else if scalar == "\"", rows.cellIsEmpty {
                quoted = true
            } else if scalar == "," {
                try rows.endCell()
            } else {
                try rows.add(scalar)
            }
        }
        guard !quoted else { throw ImportError.unreadable }
        try rows.endRow()
        return rows.rows
    }

    /// The rows read so far, and the row and the cell being read.
    private struct Rows {
        let limits: CSVLimits
        private(set) var rows: [[String]] = []
        private var row: [String] = []
        private var cell = String.UnicodeScalarView()
        private var cellCount = 0

        init(limits: CSVLimits) {
            self.limits = limits
        }

        var cellIsEmpty: Bool { cellCount == 0 }

        mutating func add(_ scalar: Unicode.Scalar) throws {
            // A control character, but for a tab and a line break, is no text
            guard scalar == "\t" || scalar == "\n" || scalar.properties.generalCategory != .control else { return }
            cellCount += 1
            guard cellCount <= limits.maximumCellCharacters else { throw LimitReached(.characters) }
            cell.append(scalar)
        }

        mutating func endCell() throws {
            // A cell with no visible character, only white space, zero-width or format characters, is empty
            row.append(cell.contains(where: Self.isVisible) ? String(cell) : "")
            cell = String.UnicodeScalarView()
            cellCount = 0
            // A column counts as a cell of `LimitReached`'s kinds: it has no kind of its own
            guard row.count <= limits.maximumColumns else { throw LimitReached(.cells) }
        }

        private static func isVisible(_ scalar: Unicode.Scalar) -> Bool {
            if scalar.properties.isWhitespace { return false }
            switch scalar.properties.generalCategory {
            case .control, .format, .spaceSeparator, .lineSeparator, .paragraphSeparator: return false
            default: return true
            }
        }

        /// Ends the row; a blank one, a single empty cell, is skipped.
        mutating func endRow() throws {
            try endCell()
            if row != [""] { rows.append(row) }
            row = []
            // A row counts as a line of `LimitReached`'s kinds: it has no kind of its own
            guard rows.count <= limits.maximumRows else { throw LimitReached(.lines) }
        }
    }
}
