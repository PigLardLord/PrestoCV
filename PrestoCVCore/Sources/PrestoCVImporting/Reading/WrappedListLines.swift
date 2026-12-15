/// A one-column PDF's text, copied and pasted, keeps the PDF's wraps as line breaks (#788). In a list of skills,
/// interests or certifications, a line that ends with a connector of its heading's language ("and", "für", "pour",
/// "per", "para", "em") cannot end an item: the item goes on in the next line, which is joined to it. Only such a word
/// tells a wrap: whole items fill the column and start with a capital as well, so every other line stays apart as
/// before.
///
/// The words are few, and none ends a whole item in its own language. Left out because they do: "in" ("Log in", "Check
/// in"), "mit" (a German verb's prefix: "Im Chor singe ich mit"), "con" ("Comic con"), "com" ("ponto com"), and the
/// words of one letter ("Vitamina e", "Generación Y"). A word is read in its list's language only: "Special ed" under
/// "Skills" is an English item. In capitals only the words of three letters or more count, in a line all in capitals:
/// "DE", "EN" and "ED" are codes, "AND" in a line in lower case is a name; with a capital, "Di" ends a name ("Lady
/// Di"). An English line that holds its subject is a clause, which may end with its preposition ("Tools I work with").
enum WrappedListLines {

    /// The document with each such line joined to the next by a space where the line break was, or nil when no line
    /// goes on. A join keeps the text's length, so every span stays where it was.
    static func joined(_ document: SourceDocument, sections: [Section], noise: Set<Int>) -> SourceDocument? {
        guard document.format == .pastedText else { return nil }
        var wrapped = Set<Int>()
        for section in sections where listKinds.contains(section.kind) {
            // A section's blocks follow each other in the document
            for (block, next) in zip(section.blocks, section.blocks.dropFirst())
            where goesOn(block, in: next, of: document, languages: section.languages, noise: noise) {
                wrapped.insert(block.index)
            }
        }
        return wrapped.isEmpty ? nil : joining(document, after: wrapped)
    }

    /// Whether a line goes on in the next: a line of one cell that ends with a connector of the list's languages, and a
    /// next line of one cell, with no marker, no gap before it and no noise in it.
    private static func goesOn(
        _ block: SourceBlock, in next: SourceBlock, of document: SourceDocument, languages: Set<CVLanguage>, noise: Set<Int>
    ) -> Bool {
        // A Markdown heading is one line, and a line with a marker starts an item of its own
        guard block.kind == .line || block.kind == .listItem, next.kind == .line, !next.followsGap,
              block.cells.count == 1, next.cells.count == 1, !noise.contains(next.index) else { return false }
        let line = document.text(ofCell: 0, in: block)
        if line.split(separator: " ").contains(where: { isEnglishSubject($0.folded) }) { return false }
        return endsWithConnector(line, languages: languages)
    }

    /// "I", "we" and their contractions: a line that holds them is a clause.
    private static func isEnglishSubject(_ word: String) -> Bool {
        word == "i" || word == "we" || word.hasPrefix("i'") || word.hasPrefix("we'")
    }

    /// Whether the line's last word is a connector of the languages, written in lower case, with a capital, or, three
    /// letters long or more, in a line all in capitals.
    private static func endsWithConnector(_ line: String, languages: Set<CVLanguage>) -> Bool {
        guard let last = line.split(separator: " ").last else { return false }
        let word = String(last)
        let folded = word.folded
        guard languages.contains(where: { connectors[$0]?.contains(folded) == true }) else { return false }
        if word == word.lowercased() { return true }
        if word.dropFirst() == word.dropFirst().lowercased() { return folded != "di" }
        return folded.count >= 3 && !line.contains(where: \.isLowercase)
    }

    private static let listKinds: Set<SectionKind> = [.skills, .interests, .certifications]

    /// The connectors by language, in the form `folded` gives.
    private static let connectors: [CVLanguage: Set<String>] = [
        .en: ["and", "with", "of", "for", "&"],
        .de: ["und", "von", "fur", "&"],
        .fr: ["et", "avec", "de", "pour", "en", "&"],
        .it: ["ed", "di", "per", "&"],
        .es: ["de", "para", "en", "&"],
        .pt: ["de", "para", "em", "&"],
    ]

    /// The document with each block of `indices` joined to the block after it: the line break between them becomes a
    /// space, the two lines one block of one cell, which keeps the first one's kind and look.
    private static func joining(_ document: SourceDocument, after indices: Set<Int>) -> SourceDocument {
        var text = Array(document.text.unicodeScalars)
        var blocks: [SourceBlock] = []
        for block in document.blocks {
            guard let last = blocks.last, indices.contains(block.index - 1) else {
                blocks.append(block)
                continue
            }
            text[block.span.lowerBound - 1] = " "
            blocks[blocks.count - 1] = SourceBlock(
                index: last.index, span: SourceSpan(last.span.lowerBound, block.span.upperBound),
                cells: [SourceSpan(last.cells[0].lowerBound, block.cells[0].upperBound)], kind: last.kind,
                isEmphasized: last.isEmphasized, followsGap: last.followsGap, page: last.page, frame: last.frame,
                column: last.column, fontSize: last.fontSize, isTableRow: last.isTableRow, isRecognized: last.isRecognized,
                firstCellLook: last.firstCellLook, ownText: last.ownText
            )
        }
        var joined = String.UnicodeScalarView()
        joined.append(contentsOf: text)
        return SourceDocument(format: document.format, text: String(joined), blocks: blocks.enumerated().map { position, block in
            SourceBlock(
                index: position, span: block.span, cells: block.cells, kind: block.kind, isEmphasized: block.isEmphasized,
                followsGap: block.followsGap, page: block.page, frame: block.frame, column: block.column,
                fontSize: block.fontSize, isTableRow: block.isTableRow, isRecognized: block.isRecognized,
                firstCellLook: block.firstCellLook, ownText: block.ownText
            )
        })
    }
}
