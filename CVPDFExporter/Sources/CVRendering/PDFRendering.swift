import Foundation
import CVDocumentModel

/// The page the renderers print on. Every page keeps `verticalMarginPoints` free at its top and bottom, which a design's
/// padding cannot do past the first page; the left and right margins are the design's (markup-contract.md, "Pages").
public struct PageSetup: Sendable, Equatable {
    public var widthPoints: Double, heightPoints: Double, maxPages: Int, verticalMarginPoints: Double
    public static let a4 = PageSetup(widthPoints: 595, heightPoints: 842, maxPages: 4)
    public init(widthPoints: Double, heightPoints: Double, maxPages: Int, verticalMarginPoints: Double = 36) {
        self.widthPoints = widthPoints; self.heightPoints = heightPoints; self.maxPages = maxPages
        self.verticalMarginPoints = verticalMarginPoints
    }
}

/// `pageCount` is the number of pages in `data`; `requiredPages` is how many the content needed.
/// Truncation is derived, never self-declared.
public struct RenderedPDF: Sendable, Equatable {
    public var data: Data, pageCount: Int, requiredPages: Int
    public var truncated: Bool { requiredPages > pageCount }
    public init(data: Data, pageCount: Int, requiredPages: Int) {
        self.data = data; self.pageCount = pageCount; self.requiredPages = requiredPages
    }
}

/// Outbound port: one adapter per platform (ADR 0003). Sendable, async, not actor-constrained (R3).
public protocol PDFRendering: Sendable {
    func render(html: String, page: PageSetup) async throws -> RenderedPDF
}

/// Reads what a PDF really contains (PDFKit on Apple platforms). Used by the export workflow to check
/// every export, and by the renderer contract suite.
public protocol PDFInspecting: Sendable {
    func pageCount(of data: Data) -> Int?
    /// The text of every page, with one U+FFFC (the object replacement character) for each picture a page shows: the
    /// system draws an emoji as a picture, which has no text of its own (#1041).
    func text(of data: Data) -> String?
}

/// Completeness (R8, ADR 0011): every text node the builder produced must appear in the PDF, counted
/// occurrence by occurrence. A value that also occurs elsewhere (a skill named in the summary, two
/// identical entries, a date) is required as many times as the document contains it, so removing one
/// occurrence is detected. Case and whitespace are ignored: designs may use text-transform, and PDF text
/// extraction does not preserve spacing. So is the difference between characters a font draws alike (`ReadBackText`).
///
/// A sign the system may draw as a picture (an emoji, "▪") has no text to find, so the signs are counted: the PDF needs
/// as many, read as text or drawn as pictures, as the document holds.
public enum DocumentCompleteness {
    /// The steps the search may take before it gives up. Real documents use far fewer (`modules.md` records them).
    public static let stepBudget = 100_000

    /// The text nodes the PDF text does not contain: `report(in:expected:).missing`.
    public static func missing(in pdfText: String, expected textNodes: [String]) -> [String] {
        report(in: pdfText, expected: textNodes).missing
    }

    /// Which text nodes the PDF text does not contain, and how much work the search took. Every node, each occurrence
    /// counted, needs its own span of the PDF text that no other node uses, so a value made of the end of one field
    /// and the start of the next ("Greg" + "Officer" contains "go") cannot stand in for a missing field.
    ///
    /// Spans that start and end where the PDF text breaks (whitespace or a line end) are tried first, and the search
    /// backtracks when a choice leaves another node without a span ("Ann" + "Anna"). A search that exceeds its step
    /// budget counts as incomplete: the check fails closed.
    public static func report(in pdfText: String, expected textNodes: [String]) -> CompletenessReport {
        report(in: pdfText, expected: textNodes, stepBudget: stepBudget)
    }

    static func report(in pdfText: String, expected textNodes: [String], stepBudget: Int) -> CompletenessReport {
        // The PDF text without whitespace, and for each position whether a break precedes or follows it.
        var pdf: [Unicode.Scalar] = [], startsAfterBreak: [Bool] = [], endsBeforeBreak: [Bool] = []
        var sawBreak = true
        let read = ReadBackText(pdf: pdfText)
        for scalar in read.scalars {
            if scalar.properties.isWhitespace {
                sawBreak = true
                if !endsBeforeBreak.isEmpty { endsBeforeBreak[endsBeforeBreak.count - 1] = true }
                continue
            }
            pdf.append(scalar); startsAfterBreak.append(sawBreak); endsBeforeBreak.append(false); sawBreak = false
        }
        if !endsBeforeBreak.isEmpty { endsBeforeBreak[endsBeforeBreak.count - 1] = true }

        struct Span { let start: Int; let end: Int }
        /// `spans` are the places the needle may take, the best first; `byEnd` the same ones by where they end.
        struct Node {
            let index: Int, needle: ReadBackText.Needle, spans: [Span], byEnd: [Span]
            var length: Int { needle.scalars.count }
            var text: String { String(String.UnicodeScalarView(needle.scalars)) }
        }
        let expected = textNodes.map(ReadBackText.init(document:))
        let inAnyOrder = expected.contains(where: \.isRightToLeft)
        let needles = expected.enumerated().flatMap { index, text in
            text.needles(inAnyOrder: inAnyOrder).map { (index: index, needle: $0) }
        }
        let nodes: [Node] = needles.map { index, needle in
            var found: [(span: Span, rank: Int)] = []
            for start in pdf.indices {
                guard let match = needle.match(in: pdf, at: start) else { continue }
                // A mark that is the whole word stands alone: one beside letters belongs to their word.
                let isAlone = startsAfterBreak[start] && endsBeforeBreak[match.end - 1]
                if match.unread == needle.scalars.count, !isAlone { continue }
                // Two more than the breaks can give: a place where more letters are read always comes first.
                let rank = (startsAfterBreak[start] ? 0 : 1) + (endsBeforeBreak[match.end - 1] ? 0 : 1) + 3 * match.unread
                found.append((Span(start: start, end: match.end), rank))
            }
            return Node(index: index, needle: needle,
                        spans: found.sorted { $0.rank != $1.rank ? $0.rank < $1.rank : $0.span.start < $1.span.start }.map(\.span),
                        byEnd: found.map(\.span).sorted { $0.end != $1.end ? $0.end < $1.end : $0.start < $1.start })
        }.sorted {   // longest first; identical values next to each other, for symmetry breaking
            if $0.length != $1.length { return $0.length > $1.length }
            if $0.needle != $1.needle { return $0.text < $1.text }
            return $0.index < $1.index
        }

        var claimed = [Bool](repeating: false, count: pdf.count)
        func free(_ span: Span) -> Bool { !claimed[span.start..<span.end].contains(true) }
        func mark(_ span: Span, _ value: Bool) { for i in span.start..<span.end { claimed[i] = value } }

        // Depth-first search for a complete assignment, within a step budget. Identical values take increasing
        // positions, so their permutations are never explored twice; a choice that leaves a later node without
        // any free candidate is undone at once.
        var steps = 0, exhausted = false
        var chosen = [Int](repeating: -1, count: nodes.count)
        /// A necessary condition: every group of identical later values still has at least as many disjoint free spans
        /// as it has members left to place. Taking them by where they end gives the maximum number of disjoint ones.
        func everyLaterNodeCanStillBePlaced(after k: Int) -> Bool {
            var j = k + 1
            while j < nodes.count {
                var end = j
                while end + 1 < nodes.count && nodes[end + 1].needle == nodes[j].needle { end += 1 }
                let floor = j > 0 && nodes[j - 1].needle == nodes[j].needle ? chosen[j - 1] : -1
                var disjoint = 0, lastEnd = 0
                for span in nodes[j].byEnd where span.start > floor && span.start >= lastEnd && free(span) {
                    disjoint += 1; lastEnd = span.end
                }
                if disjoint < end - j + 1 { return false }
                j = end + 1
            }
            return true
        }
        func place(_ k: Int) -> Bool {
            if k == nodes.count { return true }
            steps += 1
            if steps > stepBudget { exhausted = true; return false }
            let floor = k > 0 && nodes[k].needle == nodes[k - 1].needle ? chosen[k - 1] : -1
            for span in nodes[k].spans where span.start > floor && free(span) {
                mark(span, true)
                chosen[k] = span.start
                if everyLaterNodeCanStillBePlaced(after: k), place(k + 1) { return true }
                mark(span, false)
                if exhausted { return false }
            }
            return false
        }
        // The signs, which have no place in the text: when some are missing nothing says which, so every text with one is
        // named.
        let signsAreThere = expected.reduce(0) { $0 + $1.signs } <= read.signs
        let textIsThere = everyLaterNodeCanStillBePlaced(after: -1) && place(0)
        var missingIndices = Set(signsAreThere ? [] : expected.indices.filter { expected[$0].signs > 0 })
        if textIsThere {
            return CompletenessReport(missing: named(missingIndices, of: textNodes), steps: steps, budgetExhausted: false)
        }

        // No complete assignment. First name the values that are short on their own: fewer disjoint occurrences in
        // the PDF text than in the document, whatever the other fields do. Only when every value has enough on its own
        // does the conflict lie between fields, and a greedy pass names what it cannot place.
        var unplaced = Set<Int>()
        var g = 0
        while g < nodes.count {
            var end = g
            while end + 1 < nodes.count && nodes[end + 1].needle == nodes[g].needle { end += 1 }
            var disjoint = 0, lastEnd = 0
            for span in nodes[g].byEnd where span.start >= lastEnd { disjoint += 1; lastEnd = span.end }
            if disjoint < end - g + 1 { for m in g...end { unplaced.insert(nodes[m].index) } }
            g = end + 1
        }
        if unplaced.isEmpty {
            claimed = [Bool](repeating: false, count: pdf.count)
            for node in nodes {
                if let span = node.spans.first(where: free) { mark(span, true) } else { unplaced.insert(node.index) }
            }
        }
        if unplaced.isEmpty, let last = nodes.last { unplaced.insert(last.index) }   // budget exceeded: fail closed
        missingIndices.formUnion(unplaced)
        return CompletenessReport(missing: named(missingIndices, of: textNodes), steps: steps, budgetExhausted: exhausted)
    }

    /// The texts at `indices`, in the document's order, each named once.
    private static func named(_ indices: Set<Int>, of textNodes: [String]) -> [String] {
        var seen = Set<String>()
        return indices.sorted().map { textNodes[$0] }.filter { seen.insert($0).inserted }
    }
}

/// What a completeness search found: the missing text nodes, the steps it took, and whether it stopped at its budget.
/// A search stopped by its budget always names a missing node, so it never reads as complete.
public struct CompletenessReport: Sendable, Equatable {
    public var missing: [String], steps: Int, budgetExhausted: Bool
    public init(missing: [String], steps: Int, budgetExhausted: Bool) {
        self.missing = missing; self.steps = steps; self.budgetExhausted = budgetExhausted
    }
}
