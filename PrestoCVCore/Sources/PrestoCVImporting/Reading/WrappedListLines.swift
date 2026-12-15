/// A one-column PDF's text, copied and pasted, keeps the PDF's wraps as line breaks (#788). In a list of skills,
/// interests or certifications, a line that ends with a connector of its heading's language ("and", "für", "pour",
/// "per", "para", "em") after a phrase cannot end an item: the item goes on in the next line, which is joined to it.
/// Only that tells a wrap: whole items fill the column and start with a capital as well, so every other line stays
/// apart as before.
///
/// The connector's spelling alone is no evidence, because whole items end in the same words: an operator ("BITWISE
/// AND", "Boolean and"), a language pair or code ("Traduction fr > en"), a title or clause with its preposition at the
/// end ("To Die For", "Tools I work with"), a name ("Lady Di"). So a line goes on only when all of these hold:
/// - its last word is a connector of the list's language, in lower case or with a capital (never in capitals, the
///   spelling of operators and codes; "Di" with a capital ends a name; "&" has no case);
/// - the word before it has three characters or more (not a code of two letters, an arrow, a number or a mark);
/// - a conjunction ("and", "&", "und", "et", "ed") follows three words or more: after fewer it names an operator as
///   often;
/// - the line holds no language pair (">", "→", "/") and no word of an English clause: a subject, "to", "worth", a
///   relative pronoun, an auxiliary or a modal verb;
/// - it is one line of the paste: a line the paste already went on in, by a lower-case start, may have taken a whole
///   item in.
///
/// The words are few, and none ends a whole item in its own language. Left out because they do: "in" ("Log in", "Check
/// in"), "mit" (a German verb's prefix: "Im Chor singe ich mit"), "con" ("Comic con"), "com" ("ponto com"), and the
/// words of one letter ("Vitamina e", "Generación Y"). A word is read in its list's language only: "Special ed" under
/// "Skills" is an English item.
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

    /// Whether a line goes on in the next: one line of the paste, of one cell, that ends with a connector after a
    /// phrase, and a next line of one cell, with no marker, no gap before it and no noise in it.
    private static func goesOn(
        _ block: SourceBlock, in next: SourceBlock, of document: SourceDocument, languages: Set<CVLanguage>,
        noise: Set<Int>
    ) -> Bool {
        // A Markdown heading is one line, and a line with a marker starts an item of its own
        guard block.kind == .line || block.kind == .listItem, next.kind == .line, !next.followsGap, block.lines == 1,
              block.cells.count == 1, next.cells.count == 1, !noise.contains(next.index) else { return false }
        let line = document.text(ofCell: 0, in: block)
        let words = line.split(separator: " ")
        guard let last = words.last, let before = words.dropLast().last, isPlainWord(before),
              !line.contains(where: { pairMarks.contains($0) }),
              !line.words.contains(where: { isClauseWord($0.folded) }) else { return false }
        let word = String(last)
        let folded = word.folded
        guard languages.contains(where: { connectors[$0]?.contains(folded) == true }) else { return false }
        if conjunctions.contains(folded), words.count <= 3 { return false }
        if word == word.lowercased() { return true }
        return word.dropFirst() == word.dropFirst().lowercased() && folded != "di"
    }

    /// Three characters or more, each a letter, an apostrophe or a hyphen ("Ein-" in "Ein- und"): no code of two
    /// letters, no arrow, number or mark.
    private static func isPlainWord(_ word: Substring) -> Bool {
        word.count >= 3 && word.allSatisfy { $0.isLetter || $0 == "'" || $0 == "’" || $0 == "-" }
    }

    /// A word that makes an English line a clause, which may end with its preposition: "Tools I work with", "Recipes to
    /// die for", "Causes worth fighting for", "The Stuff Heroes Are Made Of". A contraction counts by its first part.
    private static func isClauseWord(_ word: String) -> Bool {
        clauseWords.contains(word.split(separator: "'").first.map(String.init) ?? word)
    }

    private static let clauseWords: Set<String> = [
        "i", "we", "you", "they", "he", "she", "to", "worth", "that", "which", "what", "who", "whom",
        "am", "is", "are", "was", "were", "be", "been", "have", "has", "had", "do", "does", "did",
        "can", "could", "will", "would", "may", "might", "must", "should", "shall",
    ]

    /// The marks of a language pair or a direction.
    private static let pairMarks: Set<Character> = [">", "<", "→", "←", "↔", "⇄", "⇒", "/", "=", "|"]

    private static let conjunctions: Set<String> = ["and", "&", "und", "et", "ed"]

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
                firstCellLook: last.firstCellLook, ownText: last.ownText, lines: last.lines + block.lines
            )
        }
        var joined = String.UnicodeScalarView()
        joined.append(contentsOf: text)
        return SourceDocument(format: document.format, text: String(joined), blocks: blocks.enumerated().map { position, block in
            SourceBlock(
                index: position, span: block.span, cells: block.cells, kind: block.kind, isEmphasized: block.isEmphasized,
                followsGap: block.followsGap, page: block.page, frame: block.frame, column: block.column,
                fontSize: block.fontSize, isTableRow: block.isTableRow, isRecognized: block.isRecognized,
                firstCellLook: block.firstCellLook, ownText: block.ownText, lines: block.lines
            )
        })
    }
}
