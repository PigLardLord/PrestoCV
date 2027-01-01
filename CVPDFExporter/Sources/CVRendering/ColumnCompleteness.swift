/// What a PDF in two columns gets wrong that `DocumentCompleteness` and `GeometricCompleteness` do not see (#469, ADR 0050).
public enum ColumnViolation: Sendable, Equatable {
    /// A page's top or bottom edge cuts through a line.
    case cut(page: Int, text: String)
    /// Two lines lie one over the other.
    case overlap(page: Int, text: String, other: String)
    /// A line of the side column reaches past the column's edge, where the base style cuts it.
    case pastColumn(page: Int, text: String)
    /// Texts that the header or a column does not hold where the document has them: read from top to bottom, page after
    /// page.
    case misplaced([String])
}

/// Checks the header of a PDF and each column under it on their own, by where their lines lie: every text in its own part,
/// in the document's order, no line cut, none over another and none past its column. A document with no side column has nothing to check here.
public enum ColumnCompleteness {
    /// How far a whole line's box may reach into a margin, or past its column, in points: glyph boxes overhang their line slightly.
    static let marginTolerance = 2.0

    public static func violations(in layout: PDFLayout, of document: RenderedDocument, page: PageSetup) -> [ColumnViolation] {
        guard let columns = document.columns else { return [] }
        let lines = layout.lines.filter { layout.pages.indices.contains($0.pageIndex) && isShown($0, on: layout.pages[$0.pageIndex], page) }
        let cut = lines.filter { isCut($0, on: layout.pages[$0.pageIndex], page) }.map { ColumnViolation.cut(page: $0.pageIndex, text: $0.text) }
        let (lost, under) = split(PlacedTexts.rows(of: lines), after: columns.header)
        let side = under.filter { isBeside($0, on: layout.pages[$0.pageIndex]) }
        let main = under.filter { !isBeside($0, on: layout.pages[$0.pageIndex]) }
        let misplaced = lost + PlacedTexts.misplaced(columns.side, in: side) + PlacedTexts.misplaced(columns.main, in: main)
        // Without the whole header, its own lines are among these.
        let past = !lost.isEmpty ? [] : side.filter { $0.box.maxX > sideEdge(of: layout.pages[$0.pageIndex]) + marginTolerance }
            .map { ColumnViolation.pastColumn(page: $0.pageIndex, text: $0.text) }
        return cut + past + overlaps(in: lines) + (misplaced.isEmpty ? [] : [.misplaced(misplaced)])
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
    private static func split(_ rows: [[PDFTextLine]],
                              after header: [String]) -> (lost: [String], under: [PDFTextLine]) {
        let first = rows.prefix { $0[0].pageIndex == 0 }
        guard let end = first.indices.first(where: { PlacedTexts.misplaced(header, in: first[...$0].flatMap(\.self)).isEmpty }) else {
            return (PlacedTexts.misplaced(header, in: first.flatMap(\.self)), rows.flatMap(\.self))
        }
        return ([], rows[(end + 1)...].flatMap(\.self))
    }

    private static func isBeside(_ line: PDFTextLine, on box: PDFBox) -> Bool {
        line.box.x < sideEdge(of: box)
    }

    /// Where the side column ends and the main one starts. The main one ends with the page (`GeometricCompleteness`).
    private static func sideEdge(of box: PDFBox) -> Double { box.x + box.width * Double(ColumnStyle.sidePercent) / 100 }

    private static func overlaps(in lines: [PDFTextLine]) -> [ColumnViolation] {
        lines.indices.flatMap { first in
            lines[(first + 1)...].filter { $0.pageIndex == lines[first].pageIndex && overlap(lines[first].box, $0.box) }
                .map { .overlap(page: $0.pageIndex, text: lines[first].text, other: $0.text) }
        }
    }

    private static func overlap(_ a: PDFBox, _ b: PDFBox) -> Bool {
        min(a.maxX, b.maxX) - max(a.x, b.x) > GeometricCompleteness.pageTolerance && PlacedTexts.sharesRow(a, b)
    }
}
