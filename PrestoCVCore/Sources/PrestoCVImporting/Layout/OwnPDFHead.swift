/// The head of the app's own PDF in the design Line (#1052): the contacts stand beside the name, above the column of
/// the dates, and on a CV with few lines the two together look like a sidebar.
///
/// A foreign page with text over its dates is read as a sidebar: a profile with no heading may stand beside contacts,
/// and a date under them may be a date of birth. So the page must be drawn in the design's sizes, whatever its scale:
/// the name at 27.5 points and the title at 12.5, the contacts and the dates at 10, and what stands beside a date, the
/// title of a job or a study, at 10.8.
enum OwnPDFHead {
    private static let nameSize = 27.5
    private static let titleSize = 12.5
    private static let entryTitleSize = 10.8
    private static let textSize = 10.0
    /// How far a ratio of two sizes may be from the design's: two sizes that PDFKit gives to a hundredth of a point.
    private static let tolerance = 0.005

    /// How many of `lines`, all the pages', are the head of such a PDF: those above its first heading. None when the
    /// pages are not drawn so, or no date stands under the head.
    static func lineCount(of lines: [LayoutAnalyzer.PageLine], gutter: Double, work: inout AnalysisWork) throws -> Int {
        try work.count(lines.reduce(lines.count) { $0 + $1.cells.reduce($1.cells.count) { $0 + $1.words.count } })
        let isHeading = { (cell: LayoutAnalyzer.Cell) in SectionVocabulary.kind(ofHeading: cell.text) != nil }
        let end = lines.firstIndex { $0.cells.contains(where: isHeading) } ?? lines.count
        let head = lines[..<end].map { sides(of: $0, gutter: gutter) }
        let dated = lines[end...].map { sides(of: $0, gutter: gutter) }.filter { !$0.right.isEmpty }
        guard let text = head.lazy.flatMap(\.right).first, text > 0, !dated.isEmpty else { return 0 }

        func isDrawn(_ sizes: [Double], at expected: Double...) -> Bool {
            sizes.allSatisfy { size in expected.contains { abs(size / text - $0 / textSize) < tolerance } }
        }
        let isOwn = head.allSatisfy { isDrawn($0.left, at: nameSize, titleSize) && isDrawn($0.right, at: textSize) }
            && dated.allSatisfy {
                !$0.left.isEmpty && isDrawn($0.left, at: entryTitleSize) && isDrawn($0.right, at: textSize)
            }
        return isOwn ? end : 0
    }

    /// The sizes of a line's words on each side of the gutter.
    private static func sides(of line: LayoutAnalyzer.PageLine, gutter: Double) -> (left: [Double], right: [Double]) {
        func sizes(_ cells: [LayoutAnalyzer.Cell]) -> [Double] { cells.flatMap(\.words).map(\.fontSize) }
        return (sizes(line.cells.filter { $0.frame.x < gutter }), sizes(line.cells.filter { $0.frame.x >= gutter }))
    }
}
