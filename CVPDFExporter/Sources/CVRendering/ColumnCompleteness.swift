/// What a PDF in two columns gets wrong that `DocumentCompleteness` and `GeometricCompleteness` do not see (#469, ADR 0050).
public enum ColumnViolation: Sendable, Equatable {
    /// A page's top or bottom edge cuts through a line.
    case cut(page: Int, text: String)
    /// Two lines lie one over the other.
    case overlap(page: Int, text: String, other: String)
    /// A line reaches past the edge of its column, where the base style cuts it.
    case pastColumn(page: Int, text: String)
    /// Texts that the header or a column does not hold where the document has them: read from top to bottom, page after
    /// page.
    case misplaced([String])
}

/// Checks the header of a PDF and each column under it on their own, by where their lines lie: every text in its own part,
/// in the document's order, no line cut, none over another and none past its column. Where nothing stands beside, the one
/// column is as wide as the page (`ColumnStyle`), whose edges `GeometricCompleteness` checks.
public enum ColumnCompleteness {
    /// How far a whole line's box may reach into a margin, in points: glyph boxes overhang their line slightly. Past the side
    /// of a column it may reach no further than past the side of a page.
    static let marginTolerance = 2.0

    public static func violations(in layout: PDFLayout, of document: RenderedDocument, page: PageSetup) -> [ColumnViolation] {
        violations(in: layout, of: document, page: page, workBudget: DocumentCompleteness.workBudget)
    }

    /// A check that gives up, at its budget or because its task is cancelled, calls the texts it has not found misplaced.
    static func violations(in layout: PDFLayout, of document: RenderedDocument, page: PageSetup,
                           workBudget: Int) -> [ColumnViolation] {
        guard let columns = document.columns else { return [] }
        var budget = WorkBudget(workBudget)
        let form = ReadBackText.form(for: columns.header.flatMap(\.self) + columns.side + columns.main)
        func expected(_ texts: [String]) -> [PlacedTexts.Expected] { texts.map { PlacedTexts.Expected($0, form: form) } }
        let lines = layout.lines.filter { layout.pages.indices.contains($0.pageIndex) && isShown($0, on: layout.pages[$0.pageIndex], page) }
        let cut = lines.filter { isCut($0, on: layout.pages[$0.pageIndex], page) }.map { ColumnViolation.cut(page: $0.pageIndex, text: $0.text) }
        let overlaps = overlaps(in: lines, &budget)
        let rows = PlacedTexts.rows(of: lines.map { PlacedTexts.Line($0, form: form) })
        let (lost, under) = split(rows, after: columns.header.map(expected), &budget)
        let side = under.filter { isBeside($0.line, on: layout.pages[$0.line.pageIndex]) }
        let main = under.filter { !isBeside($0.line, on: layout.pages[$0.line.pageIndex]) }
        let misplaced = lost + PlacedTexts.misplaced([expected(columns.side)], in: side, &budget)
            + PlacedTexts.misplaced([expected(columns.main)], in: main, &budget)
        // Without the whole header, its own lines are among these.
        let past = !lost.isEmpty ? [] : linesPast(sideEdge, of: side, on: layout.pages) + linesPast(\.maxX, of: main, on: layout.pages)
        return cut + past + overlaps + (misplaced.isEmpty ? [] : [.misplaced(misplaced)])
    }

    /// The print paths also paint the first line of a page, clipped, into the margin of its neighbour: a line wholly in a
    /// margin is such a copy, and nobody sees it.
    private static func isShown(_ line: PDFTextLine, on box: PDFBox, _ page: PageSetup) -> Bool {
        line.box.maxY > box.y + page.verticalMarginPoints && line.box.y < box.maxY - page.verticalMarginPoints
    }

    private static func isCut(_ line: PDFTextLine, on box: PDFBox, _ page: PageSetup) -> Bool {
        line.box.y < box.y + page.verticalMarginPoints - marginTolerance
            || line.box.maxY > box.maxY - page.verticalMarginPoints + marginTolerance
    }

    /// The header ends with the first row of the first page that completes its texts: a line of a column above that row, or
    /// in it, is not in its column. Where the page does not hold them all, `lost` names those, and every line counts as
    /// under the header.
    private static func split(_ rows: [[PlacedTexts.Line]], after header: [[PlacedTexts.Expected]],
                              _ budget: inout WorkBudget) -> (lost: [String], under: [PlacedTexts.Line]) {
        let first = rows.prefix { $0[0].line.pageIndex == 0 }
        for end in first.indices where !budget.isExhausted {
            if PlacedTexts.misplaced(header, in: first[...end].flatMap(\.self), &budget).isEmpty {
                return ([], rows[(end + 1)...].flatMap(\.self))
            }
        }
        return (PlacedTexts.misplaced(header, in: first.flatMap(\.self), &budget), rows.flatMap(\.self))
    }

    private static func isBeside(_ line: PDFTextLine, on box: PDFBox) -> Bool {
        line.box.x < sideEdge(of: box)
    }

    /// The lines of a column that end past its right edge. One that starts before the left edge is in the other column, or
    /// off the page.
    private static func linesPast(_ edge: (PDFBox) -> Double, of column: [PlacedTexts.Line],
                                  on pages: [PDFBox]) -> [ColumnViolation] {
        column.map(\.line).filter { $0.box.maxX > edge(pages[$0.pageIndex]) + GeometricCompleteness.pageTolerance }
            .map { .pastColumn(page: $0.pageIndex, text: $0.text) }
    }

    /// Where the side column ends and the main one starts. The main one ends with the page.
    private static func sideEdge(of box: PDFBox) -> Double { box.x + box.width * Double(ColumnStyle.sidePercent) / 100 }

    private static func overlaps(in lines: [PDFTextLine], _ budget: inout WorkBudget) -> [ColumnViolation] {
        var found: [ColumnViolation] = []
        for first in lines.indices where !budget.isExhausted {
            budget.spend(lines.count - first)
            found += lines[(first + 1)...].filter { $0.pageIndex == lines[first].pageIndex && overlap(lines[first].box, $0.box) }
                .map { .overlap(page: $0.pageIndex, text: lines[first].text, other: $0.text) }
        }
        return found
    }

    private static func overlap(_ a: PDFBox, _ b: PDFBox) -> Bool {
        min(a.maxX, b.maxX) - max(a.x, b.x) > GeometricCompleteness.pageTolerance && PlacedTexts.sharesRow(a, b)
    }
}
