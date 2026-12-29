/// The person's title drawn in capitals under the name ("Anna Weber / REGISTERED NURSE / person@example.com"), which
/// has the look of a section's heading that the vocabulary does not know (#983). Read as one, it closed the head: the
/// contacts under it became the text of an unknown section.
///
/// Its place tells it from a heading: it comes right after the first line, which is drawn larger, before any other line
/// of the head, and the contacts follow it at once. The first line need not have the shape of a name: PDFKit reads some
/// names with a space in them ("To r v a l d"). A heading of the vocabulary is never such a title.
enum TitleInCapitals {
    /// How much two sizes of one text may differ.
    private static let sizeTolerance = 0.25
    /// The most lines a title in capitals takes.
    private static let maximumLines = 3

    /// Whether the block at `position`, which comes after the blocks of the first section, is such a title, or a line
    /// of one that takes several.
    /// - Throws: `LimitReached` past the budget of `work`; `CancellationError` once the task is cancelled.
    static func stands(
        at position: Int, under head: Section, in document: SourceDocument,
        readings: inout HeaderReader.HeadReadings, work: inout AnalysisWork
    ) throws -> Bool {
        let block = document.blocks[position]
        guard head.kind == .header, head.heading == nil, let name = head.blocks.first,
              head.blocks.count <= maximumLines, isInCapitals(block, in: document),
              let size = block.fontSize, let nameSize = name.fontSize, nameSize > size + sizeTolerance else {
            return false
        }
        func isOfTheTitle(_ other: SourceBlock) -> Bool {
            isInCapitals(other, in: document) && other.column == block.column && other.page == block.page
                && abs((other.fontSize ?? 0) - size) <= sizeTolerance
        }
        guard name.column == block.column, head.blocks.dropFirst().allSatisfy(isOfTheTitle) else { return false }
        let linesLeft = maximumLines - head.blocks.count
        let after = document.blocks.dropFirst(position + 1).prefix(linesLeft + 1).first { !isOfTheTitle($0) }
        guard let after, after.column == block.column, after.page == block.page else { return false }
        try readings.read([after], in: document, work: &work)
        return HeaderReader.holdsAPersonalDetail([after], in: document, readings: &readings)
    }

    private static func isInCapitals(_ block: SourceBlock, in document: SourceDocument) -> Bool {
        guard block.kind == .line, block.cells.count == 1 else { return false }
        let text = document.text(of: block.span)
        return HeadingLook.isCapitals(text) && SectionVocabulary.kind(ofHeading: text) == nil
    }
}
