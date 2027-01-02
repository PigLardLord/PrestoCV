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

/// Completeness (R8, ADR 0011, measured as ADR 0051 says): every text node the builder produced must appear in the PDF,
/// counted occurrence by occurrence. A value that also occurs elsewhere (a skill named in the summary, two
/// identical entries, a date) is required as many times as the document contains it, so removing one
/// occurrence is detected. Case and whitespace are ignored: designs may use text-transform, and PDF text
/// extraction does not preserve spacing. So is the difference between characters a font draws alike (`ReadBackText`),
/// except in a document with words written from right to left.
///
/// A sign the system may draw as a picture (an emoji, "▪") is counted: each needs its character in the PDF's text, or
/// else a picture of its own.
public enum DocumentCompleteness {
    /// The steps the search may take before it gives up. Real documents use far fewer (`modules.md` records them).
    public static let stepBudget = 100_000
    /// The characters and places the search may look at before it gives up, whatever the texts are.
    static let workBudget = 50_000_000

    /// The text nodes the PDF text does not contain: `report(in:expected:).missing`.
    public static func missing(in pdfText: String, expected textNodes: [String]) -> [String] {
        report(in: pdfText, expected: textNodes).missing
    }

    /// Which text nodes the PDF text does not contain, and how much work the search took. Every node, each occurrence
    /// counted, needs its own span of the PDF text that no other node uses, so a value made of the end of one field
    /// and the start of the next ("Greg" + "Officer" contains "go") cannot stand in for a missing field. A node with a
    /// sign between its words may have a span for the words before it and one further down for those after it, never the
    /// other way round.
    ///
    /// Spans that start and end where the PDF text breaks (whitespace or a line end) are tried first, and the search
    /// backtracks when a choice leaves another node without a span ("Ann" + "Anna"). A search that exceeds its step or
    /// work budget, or whose task is cancelled, counts as incomplete: the check fails closed.
    ///
    /// When texts are missing, the search runs once more, on what is left of the budgets, with the names that a date
    /// interrupts put together again (`InterruptedNames`), and counts only if it then finds every text.
    public static func report(in pdfText: String, expected textNodes: [String]) -> CompletenessReport {
        report(in: pdfText, expected: textNodes, stepBudget: stepBudget)
    }

    static func report(
        in pdfText: String, expected textNodes: [String], stepBudget: Int, workBudget: Int = workBudget
    ) -> CompletenessReport {
        let form = ReadBackText.form(for: textNodes), expected = textNodes.map(form)
        var budget = WorkBudget(workBudget)
        let asRead = search(form(pdfText), for: expected, of: textNodes, stepBudget: stepBudget, &budget)
        guard !asRead.missing.isEmpty, !asRead.budgetExhausted else { return asRead }
        var names = InterruptedNames(in: pdfText, of: expected, form: form)
        guard let rejoined = names.rejoined(asRead.missing.map(form), &budget) else { return asRead }
        var whole = search(form(rejoined), for: expected, of: textNodes, stepBudget: stepBudget - asRead.steps, &budget)
        whole.steps += asRead.steps
        return whole.missing.isEmpty ? whole : asRead
    }

    private static func search(_ read: ReadBackText, for expected: [ReadBackText], of textNodes: [String], stepBudget: Int,
                               _ budget: inout WorkBudget) -> CompletenessReport {
        var search = CompletenessSearch(in: read, for: expected, stepBudget: stepBudget, budget: budget)
        let unplaced = search.unplacedTexts()
        budget = search.budget
        let missing = Set(unplaced).union(textsWithALostSign(in: expected, read: read))
        var seen = Set<String>()
        return CompletenessReport(missing: missing.sorted().map { textNodes[$0] }.filter { seen.insert($0).inserted },
                                  steps: search.steps, budgetExhausted: search.isExhausted)
    }

    /// The texts with a sign the PDF lacks. A sign read as its character needs no picture; the others need one each, and
    /// when there are fewer, nothing says which is lost, so every text with one of them is named.
    private static func textsWithALostSign(in expected: [ReadBackText], read: ReadBackText) -> [Int] {
        var unread: [Character: Int] = [:]
        for text in expected { unread.merge(text.signs, uniquingKeysWith: +) }
        for (sign, count) in read.signs where sign != ReadBackText.picture { unread[sign]? -= count }
        unread = unread.filter { $0.value > 0 }
        guard unread.values.reduce(0, +) > read.signs[ReadBackText.picture] ?? 0 else { return [] }
        return expected.indices.filter { expected[$0].signs.keys.contains { unread[$0] != nil } }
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
