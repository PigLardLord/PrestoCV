import Testing
@testable import PrestoCVImporting

/// One entry as the readers of a single rule take it: every line under the heading is the entry's, the first one with a
/// period its anchor, and the bullets its description. The prose and the bounds of a real section are not decided here.
struct EntrySketch {
    let document: SourceDocument
    var section: Section
    var draft: EntryReader.Draft
    let kind: EntryReader.Kind

    init(_ text: String, kind: EntryReader.Kind = .experience,
         sourceLocation: SourceLocation = #_sourceLocation) throws {
        let (document, sections) = pasted((kind == .experience ? "Experience\n" : "Education\n") + text)
        let section = try #require(sections.first { $0.kind == (kind == .experience ? .experience : .education) },
                                   sourceLocation: sourceLocation)
        #expect(section.blocks.count == text.split(separator: "\n").count, "every line is in the section",
                sourceLocation: sourceLocation)
        let lines = section.blocks.map { EntryReader.line($0, cells: section.cells(of: $0, in: document)) }
        let parts = lines.filter { !$0.isBody }
        let anchor = parts.firstIndex { $0.period != nil }
        var draft = EntryReader.Draft()
        draft.head = Array(parts[..<(anchor ?? parts.endIndex)])
        draft.anchor = anchor.map { parts[$0] }
        draft.tail = anchor.map { Array(parts[($0 + 1)...]) } ?? []
        draft.body = lines.filter(\.isBody)
        (self.document, self.section, self.draft, self.kind) = (document, section, draft, kind)
    }

    /// The text as a piece of the document, where it first stands.
    func piece(_ text: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> Piece {
        let whole = Piece(text: document.text, span: SourceSpan(0, document.text.unicodeScalars.count))
        return whole.sub(try #require(document.text.range(of: text), sourceLocation: sourceLocation))
    }

    /// The index of the line that reads so.
    func block(_ text: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> Int {
        try #require(section.blocks.first { document.text(of: $0.span) == text }, sourceLocation: sourceLocation).index
    }

    func reading(
        secondaryFirst: Bool = false, by lists: EntryVocabulary.StudyWords = .withSchoolLeaverTitles,
        shortPlace: EntryReading.ShortPlace = .byItsLine
    ) -> EntryReading {
        EntryReading(
            of: draft, kind: kind, order: EntryReading.Order(secondaryFirst: secondaryFirst), by: lists,
            places: .byEvidence(namesPrimary: false, namesSecondary: false, codeFollows: false), shortPlace: shortPlace
        )
    }
}
