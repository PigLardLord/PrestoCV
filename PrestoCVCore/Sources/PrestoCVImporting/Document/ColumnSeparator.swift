// MARK: - Two columns on the same lines

/// Reads apart a text whose two columns were pasted side by side, a line holding a piece of each (#660): the layout
/// kept by a text extraction, with a run of spaces between the sidebar's line and the main column's.
///
/// The signal is a layout and nothing else: many lines have their second piece starting at one and the same character
/// position, after a gap of the width a table's cells are set apart by, and the lines beyond it that stand alone start
/// at that position too. Then every line is cut there, and the text is read as a person reads the page: the lines above
/// the first split line (the name and headline), the left column, then the right.
///
/// Doubt leaves the text as it is. No line may cross the cut after the first split line, no value of the text is
/// changed, and a text that does not show the layout is returned untouched: a wrong cut would carry a line away from
/// the entry it belongs to, while the text as it is reads as it always did.
enum ColumnSeparator {
    /// The width of a run of spaces that sets two pieces of a line apart: the same as between a table's cells.
    private static let gap = 3
    /// The cut is not nearer to the line's start than this: a narrower sidebar is not a column.
    private static let minimumCut = 12
    /// The lines whose second piece starts at the cut, at the least, and of those the ones that hold a piece of each
    /// column: fewer is a table or a date set apart, not two columns.
    private static let minimumSplitLines = 6
    private static let minimumSharedLines = 3

    /// The lines of the text read column after column, or the lines as they are.
    static func separated(_ lines: [String]) -> [String] {
        guard let cut = cut(of: lines) else { return lines }
        var header: [String] = []
        var left: [String] = []
        var right: [String] = []
        var inColumns = false
        for line in lines {
            let characters = Array(line)
            let pieces = split(characters, at: cut)
            if !inColumns {
                guard let first = pieces.split, !first.right.isEmpty else { header.append(line); continue }
                inColumns = true
            }
            guard let pieces = pieces.split else { return lines }
            if pieces.left.isEmpty && pieces.right.isEmpty {
                left.append("")
                right.append("")
                continue
            }
            if !pieces.left.isEmpty { left.append(pieces.left) }
            if !pieces.right.isEmpty { right.append(pieces.right) }
        }
        return header + left + [""] + right
    }

    // MARK: Where the columns part

    /// The position the second piece of the split lines starts at, when the text shows two columns.
    private static func cut(of lines: [String]) -> Int? {
        var starts: [Int: Int] = [:]
        for line in lines {
            if line.contains("\t") { return nil }
            if let start = secondPieceStart(Array(line)) { starts[start, default: 0] += 1 }
        }
        // Ties go to the nearest to the line's start
        guard let (cut, count) = starts.max(by: { ($0.value, -$0.key) < ($1.value, -$1.key) }),
              cut >= minimumCut, count >= minimumSplitLines else { return nil }
        var shared = 0
        var rights = 0
        var attached = 0
        for line in lines {
            let pieces = split(Array(line), at: cut)
            guard let right = pieces.right, !right.isEmpty else { continue }
            rights += 1
            if isAttached(right) { attached += 1 }
            if let left = pieces.split?.left, !left.isEmpty { shared += 1 }
        }
        // A column of content is made of lines; dates, levels and short tokens beside their line are no second column
        return shared >= minimumSharedLines && 2 * attached < rights ? cut : nil
    }

    /// A second piece that is a single word, or a date or a period of up to three tokens ("2019 – 2021"): a level, a date or a
    /// token set beside its line, which a second column of content is not.
    private static func isAttached(_ piece: String) -> Bool {
        let tokens = piece.split(separator: " ")
        return tokens.count == 1 || (tokens.count <= 3 && piece.contains(where: \.isNumber))
    }

    /// Where a piece starts after a run of spaces that follows text, or, in a line that starts with such a run, where its
    /// text starts.
    private static func secondPieceStart(_ characters: [Character]) -> Int? {
        var run = 0
        for (index, character) in characters.enumerated() {
            if character == " " {
                run += 1
            } else {
                if run >= gap { return index }
                run = 0
            }
        }
        return nil
    }

    // MARK: Cutting a line

    /// The pieces of a line cut at `cut`: `right` is nil when the line holds nothing at or past it; `split` is nil when the
    /// line crosses the cut, with text on both sides of it and no gap there.
    private static func split(_ characters: [Character], at cut: Int)
        -> (right: String?, split: (left: String, right: String)?) {
        guard characters.count > cut else {
            let text = String(characters).trimmedTrailingSpaces
            return (nil, (text, ""))
        }
        let right = String(characters[cut...]).trimmedTrailingSpaces
        if right.isEmpty { return (nil, (String(characters[..<cut]).trimmedTrailingSpaces, "")) }
        let before = characters[(cut - gap)..<cut]
        guard before.allSatisfy({ $0 == " " }) else { return (right, nil) }
        // The right piece's own leading spaces, beyond the cut, are its indentation: the reader trims them
        return (right, (String(characters[..<cut]).trimmedTrailingSpaces, right))
    }
}

extension String {
    fileprivate var trimmedTrailingSpaces: String {
        var characters = Substring(self)
        while characters.last == " " { characters = characters.dropLast() }
        return String(characters)
    }
}
