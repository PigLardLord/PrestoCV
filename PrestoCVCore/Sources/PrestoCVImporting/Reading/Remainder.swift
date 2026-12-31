/// The last look at a read document: any line of the text that no value, no text not imported, no text left out and no
/// heading holds becomes text not imported (ADR 0027). The readers place or unplace everything themselves; this is the
/// net under them, for the order of lines and the layouts they were not written for, so that nothing the person wrote
/// goes without a trace.
enum Remainder {

    /// The result with every line that nothing accounts for added to the text not imported, in its section.
    static func swept(_ result: ImportResult, sections: [Section]) -> ImportResult {
        var swept = result
        var spans = result.cv.sourceSpans
        spans += result.unplaced.map(\.span)
        spans += result.leftOut.compactMap(\.span)
        // A heading accounts for its line when its section holds a block. One that opens a section holding nothing may be
        // the last words of the line above, which no look tells from a heading: its line is text (#678, #689)
        spans += accountedHeadings(of: sections, in: result.document).compactMap(\.headingSpan)
        for title in titlesOverNothing(sections, in: result.document) {
            swept.leftOut.append(LeftOutText(text: title.text, span: title.span, reason: .documentTitle))
            spans.append(title.span)
        }
        // The section of a passage is the first one that holds it in one of its blocks
        let blocks = sections.enumerated().flatMap { place, section in section.blocks.map { (span: $0.span, section: place) } }
        let holders = SpanIndex(blocks.map(\.span))
        for piece in lost(in: result.document, by: spans) {
            let section = holders.firstHolding(piece.span).map { sections[blocks[$0].section] }
            swept.unplaced.append(UnplacedText(
                section: section?.kind ?? .unknown, heading: section?.headingText(in: result.document),
                text: piece.text, span: piece.span
            ))
        }
        swept.unplaced = merged(swept.unplaced, in: result.document)
        return swept
    }

    /// The sections whose heading accounts for its line: those that hold a block, and those that hold nothing because the
    /// next section goes on from them. Two shapes go on from an empty heading, and only these: the row that opens the next
    /// section of its kind repeats it ("Technical Skills" over a row "Technical Skills   SQL, Python", the same words),
    /// and the skills' group called "Languages" stands between it and a group of skills of another name ("Skills",
    /// "Languages", ..., "Trade skills", #305). Even then the heading is hidden only when the text above cannot run on into
    /// it (`textAbove(canRunOnInto:)`): else it may be the last word of a sentence. Any other empty heading is words that
    /// went missing.
    static func accountedHeadings(of sections: [Section], in document: SourceDocument) -> [Section] {
        let headings = Set(sections.compactMap { $0.heading?.index })
        return sections.enumerated().filter { place, section in
            guard section.blocks.isEmpty, let heading = section.heading else { return true }
            guard sections.indices.contains(place + 1), !textAbove(canRunOnInto: heading, headings: headings, in: document) else { return false }
            let word = SectionVocabulary.key(document.text(of: heading.span))
            let next = sections[place + 1]
            if next.kind == section.kind, let row = next.heading, row.cells.count > 1, next.blocks.first?.index == row.index {
                return SectionVocabulary.key(document.text(of: row.cells[0])) == word
            }
            guard section.kind == .skills, next.kind == .languages, sections.indices.contains(place + 2) else { return false }
            let group = sections[place + 2]
            return group.kind == .skills && group.headingText(in: document).map(SectionVocabulary.key) != word
        }.map(\.element)
    }

    /// Whether the line above a heading may go on into it: it is in the same column, no blank line or gap comes before the
    /// heading, it is no heading itself, and it does not end a sentence (`.`, `!`, `?`, `:`, `;`). The turn of a page
    /// is no gap: the last line of a column on one page goes on at the top of that column on the next (#754).
    private static func textAbove(canRunOnInto heading: SourceBlock, headings: Set<Int>, in document: SourceDocument) -> Bool {
        guard heading.index > 0, document.blocks.indices.contains(heading.index - 1) else { return false }
        let above = document.blocks[heading.index - 1]
        guard above.column == heading.column, !headings.contains(above.index) else { return false }
        guard !heading.followsGap || turnsAPage(from: above, to: heading) else { return false }
        guard let last = document.text(of: above.span).last(where: { !$0.isWhitespace }) else { return false }
        return !".!?:;".contains(last)
    }

    /// Whether a page turns between two blocks of one column. The page analysis sets `followsGap`, without measuring a
    /// gap, on every line whose column or page is not the line before's: no gap can be measured across a page.
    private static func turnsAPage(from above: SourceBlock, to heading: SourceBlock) -> Bool {
        guard let from = above.page, let to = heading.page else { return false }
        return from < to
    }

    /// The title of the document over nothing ("Lebenslauf", "Curriculum Vitae", a title split over two lines), which a
    /// pasted text leaves out as the title: the heading sections that hold nothing and are not accounted for.
    static func titlesOverNothing(_ sections: [Section], in document: SourceDocument) -> [Piece] {
        let accounted = accountedHeadings(of: sections, in: document)
        return sections.filter { section in !accounted.contains(section) }.compactMap { section in
            guard let span = section.headingSpan, EntryVocabulary.isDocumentTitle(document.text(of: span)) else { return nil }
            return Piece(text: document.text(of: span), span: span)
        }
    }

    /// The text not imported as separate passages of the source, in order: passages that share some of their text are
    /// one passage, so that nothing the person wrote is shown twice. The passage has the section of the first of them
    /// that is in a section.
    static func merged(_ unplaced: [UnplacedText], in document: SourceDocument) -> [UnplacedText] {
        var passages: [UnplacedText] = []
        for item in unplaced.sorted(by: { $0.span < $1.span }) {
            guard let last = passages.last, item.span.lowerBound < last.span.upperBound else {
                passages.append(item)
                continue
            }
            let span = SourceSpan(last.span.lowerBound, max(last.span.upperBound, item.span.upperBound))
            let owner = last.section == .unknown ? item : last
            passages[passages.count - 1] = UnplacedText(
                section: owner.section, heading: owner.heading, text: document.text(of: span), span: span
            )
        }
        return passages
    }

    /// What the person wrote that the spans do not cover, line by line, and that is no structure: the labels and the
    /// connectors of a layout are not content, a line of text is. The label of a contact that names no contact, beside it
    /// or on the line under it, is text of its own ("iOS Engineer · Mobile").
    static func lost(in document: SourceDocument, by spans: [SourceSpan]) -> [Piece] {
        var labels = LabelsWithoutAValue(document)
        return uncovered(document, by: spans).flatMap { $0.split(by: ["\n", "\t"]) }.filter { piece in
            !isStructural(piece.text) || labels.hold(piece)
        }
    }

    /// The labels of a contact that name no contact, read once for each line that has one (R8).
    private struct LabelsWithoutAValue {
        private let document: SourceDocument
        /// The lines of the document, built at the first contact label.
        private var lines: SpanIndex<Int>?
        private var labels: [Int: SpanIndex<Int>] = [:]

        init(_ document: SourceDocument) {
            self.document = document
        }

        /// Whether the piece is the label of a contact that names no contact.
        mutating func hold(_ piece: Piece) -> Bool {
            guard ContactReader.isContactLabel(piece.text) else { return false }
            let lines = lines ?? SpanIndex(document.blocks.map(\.span))
            self.lines = lines
            guard let index = lines.firstHolding(piece.span) else { return false }
            let found = labels[index] ?? SpanIndex(ContactReader.labelsWithoutAValue(in: document.blocks[index], of: document).map(\.span))
            labels[index] = found
            return found.holds(piece.span)
        }
    }

    /// The runs of the text that no span covers and that hold a letter or a digit.
    static func uncovered(_ document: SourceDocument, by spans: [SourceSpan]) -> [Piece] {
        var covered = [Bool](repeating: false, count: document.scalarCount)
        for span in spans where span.lowerBound >= 0 && span.upperBound <= covered.count {
            for index in span.lowerBound..<span.upperBound { covered[index] = true }
        }
        let scalars = Array(document.text.unicodeScalars)
        var runs: [Piece] = []
        var start: Int?
        for index in 0...scalars.count {
            let isOpen = index < scalars.count && !covered[index]
            if isOpen, start == nil { start = index }
            if !isOpen, let begin = start {
                let span = SourceSpan(begin, index)
                let text = document.text(of: span)
                if text.contains(where: { $0.isLetter || $0.isNumber }) { runs.append(Piece(text: text, span: span)) }
                start = nil
            }
        }
        return runs
    }

    /// A label of a form or of a table of the Europass, a language label, or the word between a role and its employer.
    static func isStructural(_ text: String) -> Bool {
        if ContactReader.isContactLabel(text) || EntryVocabulary.personalLabel(text) != nil || EntryVocabulary.entryLabel(text) != nil
            || SectionVocabulary.isLanguageLabel(text) { return true }
        let key = SectionVocabulary.key(text)
        return EntryVocabulary.roleEmployerConnectors.contains { SectionVocabulary.key($0) == key }
    }
}
