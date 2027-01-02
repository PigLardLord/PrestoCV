import CVRendering

/// What a printed CV's page breaks get wrong (#467), with the page (0 first) and the text that shows it.
public enum PageBreakFault: Sendable, Equatable {
    /// The lowest line the page shows belongs to a section's start, its title or the head of its first entry: the start
    /// ends the page, and what follows it starts the next one.
    case startSplit(page: Int, line: String)
    /// The page leaves more than `PageBreaks.largestEmptyFoot` of its height between its margins empty under its lowest
    /// line, and the next page's top line belongs to a section's start: the whole start moved to the next page (#620).
    /// `emptyFoot` is that empty height in points. The check measures the empty foot and the start line only; it does
    /// not measure whether the title and the head of the first entry would have fit there. Only a start whose first
    /// entry has a description may break (#620); a start that moves whole on purpose, such as a long summary or skills
    /// block, can report it too. It reads the page's lowest line and the next page's highest line across all columns, so
    /// a sidebar line can hide the case, as for `startSplit`. A design that forces a page break before a section would
    /// report it; the documents the check prints force none.
    case startMoved(page: Int, line: String, emptyFoot: Double)
    /// A page break falls inside an entry (a role of `PageBreakDocument`, `entry` in lower case) that has `above` of its
    /// lines on the page and `below` on the next one: fewer than two on either side (the first role of a section, whose
    /// start keeps head and first line, may have one above the break). An entry that moves whole is no fault.
    case entryLines(page: Int, entry: String, above: Int, below: Int)
    /// The page shows no text.
    case blankPage(page: Int)
    /// A line the page shows reaches into its top or bottom margin: the page's edge cut through it.
    case cut(page: Int, text: String)
    /// A line lies wholly in the page's top or bottom margin, where the page is clipped, and the neighbouring page does not
    /// print it in its place: no page shows it.
    case hidden(page: Int, text: String)
    /// A line lies wholly in the page's margin, where the page is clipped, and the neighbouring page prints it: no page
    /// shows it there, but the PDF's text holds it twice.
    case clippedCopy(page: Int, text: String)
    /// The document's text nodes that the PDF's text lacks (`DocumentCompleteness`).
    case missing([String])
    /// Expected text nodes that the visible lines print more often than the document holds them: duplicated content.
    case duplicated([String])
    /// Lines outside their page or too small to read (`GeometricCompleteness`).
    case geometry([GeometryViolation])
}

/// Reads page-break faults in the layout a PDF inspector gives: the native renderers' tests print documents whose
/// section titles fall at every height of a page's foot and check each PDF with it.
public enum PageBreaks {
    /// The largest share of a page's height between its margins that may stay empty under its lowest line when the next
    /// page starts with a section's start: 0.4 of the 770 points of an A4 page between its 36-point margins, 308 points.
    /// A title that its reserve moves leaves its own line and the reserve empty: at the markup contract's limits in pt,
    /// 150 points for a first entry's description, 2 x 12 below the title and 4 of border, 178 points, and a title line
    /// of 58 points at the largest font size of 48 pt, 236 in all (`PageBreaksTests` derives this from the builder's
    /// reserve). A start that moves whole leaves more (#620). The documents the check prints force no page break.
    public static let largestEmptyFoot = 0.4

    /// The faults of `layout`, page by page. `starts` are the lines of the sections' starts. A start line matches a line
    /// whatever its case and spacing, since a design may print its titles in capitals or with spaced letters. A line may
    /// reach `GeometricCompleteness.pageTolerance` into a margin of `margin` points, as glyph boxes overhang their line.
    ///
    /// The renderers clip each page to the area between its margins, and WebKit also paints into a page the first line of
    /// the next page, or the last line of the previous one, when that line touches the page's edge. The PDF text holds
    /// that copy, wholly in a margin, though the page does not show it (#467). A line wholly in a margin is such a copy
    /// when the neighbouring page prints it one page further, in the same place; else it is hidden. The page's foot is the
    /// lowest line the page shows, and the next page's top is the highest line that page shows.
    public static func faults(in layout: PDFLayout, starts: [String], margin: Double) -> [PageBreakFault] {
        let startKeys = Set(starts.map(key)), tolerance = GeometricCompleteness.pageTolerance
        return layout.pages.indices.flatMap { page -> [PageBreakFault] in
            let box = layout.pages[page], lines = layout.lines.filter { $0.pageIndex == page }
            let hidden = lines.filter { inMargin($0, of: box, margin: margin) }
                .filter { !printedElsewhere($0, from: box, in: layout, margin: margin) }
                .map { PageBreakFault.hidden(page: page, text: $0.text) }
            let shown = shownLines(on: page, of: layout, margin: margin)
            guard let lowest = shown.min(by: { $0.box.y < $1.box.y }) else { return hidden + [.blankPage(page: page)] }
            let cut = shown.filter { $0.box.y < box.y + margin - tolerance || $0.box.maxY > box.maxY - margin + tolerance }
                .map { PageBreakFault.cut(page: page, text: $0.text) }
            let split = startKeys.contains(key(lowest.text)) ? [PageBreakFault.startSplit(page: page, line: lowest.text)] : []
            return cut + hidden + split + entryLines(from: page, in: layout, margin: margin)
                + moved(from: page, foot: lowest, in: layout, startKeys: startKeys, margin: margin)
        }
    }

    /// `entryLines` for each entry that has lines on `page` and on the next one: the lines of its body that each page
    /// shows, read from the role the line names (`PageBreakDocument.role(of:)`).
    private static func entryLines(from page: Int, in layout: PDFLayout, margin: Double) -> [PageBreakFault] {
        guard page + 1 < layout.pages.count else { return [] }
        func counts(_ page: Int) -> [String: Int] {
            Dictionary(shownLines(on: page, of: layout, margin: margin).compactMap { PageBreakDocument.role(of: $0.text) }.map { ($0, 1) },
                       uniquingKeysWith: +)
        }
        let here = counts(page), next = counts(page + 1)
        return here.keys.sorted().compactMap { role in
            guard let above = here[role], let below = next[role] else { return nil }
            let least = role == PageBreakDocument.firstRole ? 1 : 2
            return above < least || below < 2 ? .entryLines(page: page, entry: role, above: above, below: below) : nil
        }
    }

    /// `startMoved` when the page leaves more than `largestEmptyFoot` empty under its foot and the next page's top is a
    /// start line; nothing on the last page, or before a page that shows no line.
    private static func moved(from page: Int, foot: PDFTextLine, in layout: PDFLayout, startKeys: Set<String>,
                              margin: Double) -> [PageBreakFault] {
        let box = layout.pages[page], emptyFoot = foot.box.y - (box.y + margin)
        guard page + 1 < layout.pages.count, emptyFoot > largestEmptyFoot * (box.height - 2 * margin),
              let top = shownLines(on: page + 1, of: layout, margin: margin).max(by: { $0.box.maxY < $1.box.maxY }),
              startKeys.contains(key(top.text)) else { return [] }
        return [.startMoved(page: page, line: top.text, emptyFoot: emptyFoot)]
    }

    /// The lines the PDF's text holds twice, since a page's margin has a clipped copy of a line its neighbour prints
    /// (#1052). `faults` lets them pass: on paper nothing shows.
    public static func clippedCopies(in layout: PDFLayout, margin: Double) -> [PageBreakFault] {
        layout.lines.filter {
            let box = layout.pages[$0.pageIndex]
            return inMargin($0, of: box, margin: margin) && printedElsewhere($0, from: box, in: layout, margin: margin)
        }.map { .clippedCopy(page: $0.pageIndex, text: $0.text) }
    }

    /// The lines `page` shows: those not wholly in its top or bottom margin.
    private static func shownLines(on page: Int, of layout: PDFLayout, margin: Double) -> [PDFTextLine] {
        layout.lines.filter { $0.pageIndex == page && !inMargin($0, of: layout.pages[page], margin: margin) }
    }

    /// Whether `line` lies wholly in the top or the bottom margin of its page `box`.
    private static func inMargin(_ line: PDFTextLine, of box: PDFBox, margin: Double) -> Bool {
        line.box.maxY <= box.y + margin || line.box.y >= box.maxY - margin
    }

    /// Whether `line`, wholly in a margin of its page `box`, is printed one page further in the same place: on the next
    /// page for a line in the bottom margin, on the previous one for a line in the top margin. A page step is the page's
    /// height less its margins; WebKit rounds it to its own pixels, so the place matches within the page tolerance.
    private static func printedElsewhere(_ line: PDFTextLine, from box: PDFBox, in layout: PDFLayout, margin: Double) -> Bool {
        let step = box.height - 2 * margin, below = line.box.maxY <= box.y + margin
        let page = below ? line.pageIndex + 1 : line.pageIndex - 1, y = below ? line.box.y + step : line.box.y - step
        return layout.lines.contains {
            $0.pageIndex == page && $0.text == line.text && abs($0.box.y - y) <= GeometricCompleteness.pageTolerance
        }
    }

    /// Every fault of `document` printed as `layout`: the page faults above, the text nodes the visible lines lack, the
    /// nodes they print more often than the document holds, and the lines `GeometricCompleteness` rejects. Only the lines
    /// a page shows count: the copy a page clips in its margin is neither a node's print nor a duplicate of it, and a
    /// line in a margin that no page prints is not shown, so it counts for nothing.
    public static func faults(of document: RenderedDocument, printedAs layout: PDFLayout, starts: [String],
                              page: PageSetup) -> [PageBreakFault] {
        let margin = page.verticalMarginPoints
        let shown = layout.lines.filter { !inMargin($0, of: layout.pages[$0.pageIndex], margin: margin) }
        let lines = shown.map(\.text), text = lines.joined(separator: "\n")
        let missing = DocumentCompleteness.missing(in: text, expected: document.textNodes)
        let excess = missing.isEmpty ? duplicated(in: lines, expected: document.textNodes) : []
        let violations = GeometricCompleteness.violations(in: layout, minimumGlyphHeight: GeometricCompleteness.minimumGlyphHeight)
        return faults(in: layout, starts: starts, margin: margin) + (missing.isEmpty ? [] : [.missing(missing)])
            + (excess.isEmpty ? [] : [.duplicated(excess)]) + (violations.isEmpty ? [] : [.geometry(violations)])
    }

    /// The expected nodes that `text`, the shown lines, prints more often than the document holds them, in the order the
    /// document has them. A node is printed once more than held when the text still gives one more copy of it a span of
    /// its own after every expected node has taken its own, as `DocumentCompleteness` places them: a span may cross a line
    /// end, so a node that wraps counts, and the text a longer node takes ("Experience with X") is no print of a shorter
    /// node inside it ("Experience").
    ///
    /// The spans follow no order, as a design with a sidebar or two columns prints its lines in another order than the
    /// document's. Counting a node's matches in the joined lines against its matches in the joined nodes would depend on
    /// the order: a match across two lines ("Greg" then "Officer" holds "go") that the document's order does not join
    /// reads as an extra print. Here that text belongs to the two nodes, so no copy of "Go" fits in it. A copy fits only
    /// in text that no node needs, so the search runs only where the text has that much more than the nodes and the node
    /// matches more often than held. It runs on a complete print only: with a node missing, no placement holds every node.
    /// A search stopped by its budget counts the node as duplicated, so the check fails closed.
    ///
    /// A page break may also print only one line of a wrapped node twice, so no second whole copy exists. A shown line
    /// is left over when the text without it still places every node; a left-over line that is a part of a node's text
    /// (three characters or more, so a hyphen or a bullet is none) is a duplicate of the first node that holds it. Any
    /// copy of a repeated line may be the extra one ("Duty 1" printed before and after the node it starts), so each copy
    /// of a line the print holds more often than the nodes is tried until one is left over (`leftOverCandidates`). It runs
    /// on a complete print only, so a correct print, which repeats no line more often than its nodes hold it, costs next
    /// to nothing.
    private static func duplicated(in lines: [String], expected: [String]) -> [String] {
        let text = lines.joined(separator: "\n")
        let whole = duplicatedWhole(in: text, expected: expected)
        var leftOver = Set<String>(), parts = Set<String>()
        for index in leftOverCandidates(in: lines, expected: expected) {
            let k = key(lines[index])
            guard !leftOver.contains(k), let node = expected.first(where: { key($0).contains(k) }) else { continue }
            var rest = lines
            rest.remove(at: index)
            let report = DocumentCompleteness.report(in: rest.joined(separator: "\n"), expected: expected)
            if report.missing.isEmpty || report.budgetExhausted { leftOver.insert(k); parts.insert(node) }
        }
        var seen = Set<String>()
        return expected.filter { (whole.contains($0) || parts.contains($0)) && seen.insert($0).inserted }
    }

    /// The indices of the shown lines that may be left over: a part of a node's text, three characters or more, no
    /// longer than the spare text, whose text the print holds more often than the nodes hold it, each node counted on its
    /// own. A left-over copy is one more than the nodes need, so a line printed as often as held, as the duties of a
    /// correct print that repeat word for word, is never searched however many copies there are. Like the whole-node
    /// search, this reads disjoint matches: a copy the nodes need only across the place of the removed line is not
    /// counted.
    static func leftOverCandidates(in lines: [String], expected: [String]) -> [Int] {
        let printed = Array(key(lines.joined(separator: "\n")).unicodeScalars)
        let spare = printed.count - expected.reduce(0) { $0 + key($1).unicodeScalars.count }
        let nodes = expected.map { Array(key($0).unicodeScalars) }
        var overPrinted = [String: Bool]()
        return lines.indices.filter { index in
            let k = key(lines[index]), needle = Array(k.unicodeScalars)
            guard needle.count >= 3, needle.count <= spare, expected.contains(where: { key($0).contains(k) }) else { return false }
            if let known = overPrinted[k] { return known }
            let over = matches(of: needle, in: printed) > nodes.reduce(0) { $0 + matches(of: needle, in: $1) }
            overPrinted[k] = over
            return over
        }
    }

    private static func duplicatedWhole(in text: String, expected: [String]) -> [String] {
        let printed = Array(key(text).unicodeScalars)
        let spare = printed.count - expected.reduce(0) { $0 + key($1).unicodeScalars.count }
        let held = Dictionary(expected.map { (key($0), 1) }, uniquingKeysWith: +)
        var seen = Set<String>()
        return expected.filter { node in
            let k = key(node), needle = Array(k.unicodeScalars)
            guard !needle.isEmpty, needle.count <= spare, seen.insert(k).inserted,
                  matches(of: needle, in: printed) > held[k, default: 0] else { return false }
            let report = DocumentCompleteness.report(in: text, expected: expected + [node])
            return report.missing.isEmpty || report.budgetExhausted
        }
    }

    /// How many disjoint times `needle` occurs in `text`. Every match has the needle's length, so taking them from the left
    /// gives the most.
    private static func matches(of needle: [Unicode.Scalar], in text: [Unicode.Scalar]) -> Int {
        var count = 0, start = 0
        while start + needle.count <= text.count {
            let found = text[start..<start + needle.count].elementsEqual(needle)
            count += found ? 1 : 0; start += found ? needle.count : 1
        }
        return count
    }

    /// A text in lower case, without whitespace: enough for the plain words of the texts these checks print.
    private static func key(_ text: String) -> String {
        String(String.UnicodeScalarView(text.lowercased().unicodeScalars.filter { !$0.properties.isWhitespace }))
    }
}
