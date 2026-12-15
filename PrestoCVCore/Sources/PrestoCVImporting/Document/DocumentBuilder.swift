// MARK: - Lines in

/// A line of the document in reading order, before normalisation: a line of pasted text, or a line the page analysis
/// made from a PDF's words, with its cells separated by tabs.
struct RawLine: Equatable {
    var text: String
    var page: Int?
    var frame: Rect?
    var column: Int?
    /// The PDF draws it bold, or larger than the body text. Never on a line a text recognizer read: a scan gives no weight,
    /// and the height of its lines, its only size, is unsure by a third (#678).
    var isEmphasized: Bool = false
    /// A text recognizer read the line on a scan.
    var isRecognized = false
    /// A wider gap than between lines comes before it on the page.
    var followsGap: Bool = false
    /// Where the line's text starts, past a list marker, in a PDF: a wrapped line of a list item starts there too.
    var textStart: Double?
    /// The largest font size of the line, in a PDF.
    var fontSize: Double?
    /// In a PDF: where the line's last cell starts and whether it is bold, whether its first cell is bold, how wide its
    /// first word is, and the right edge of its column. A line was wrapped when the next one's first word would not
    /// have fitted after it.
    var lastCellX: Double?
    var lastCellBold = false
    var firstCellBold = false
    var firstWordWidth: Double?
    var columnRight: Double?
    /// In a PDF: where the main text of each of the line's cells starts, and its size, in order, or nil for a cell that
    /// tells neither. Unlike the line's box and largest size, they are the cell's own: a date beside it in a larger size
    /// changes neither, nor does a small marker in it.
    var cellLooks: [SourceBlock.CellLook?] = []
    /// In a PDF: the line measured by its own words, where a larger word with no letter made its values (#520).
    var ownText: SourceBlock.OwnText?

    init(text: String, page: Int? = nil, frame: Rect? = nil, column: Int? = nil,
         isEmphasized: Bool = false, followsGap: Bool = false, textStart: Double? = nil, fontSize: Double? = nil) {
        self.text = text
        self.page = page
        self.frame = frame
        self.column = column
        self.isEmphasized = isEmphasized
        self.followsGap = followsGap
        self.textStart = textStart
        self.fontSize = fontSize
    }
}

/// Reads pasted text.
public enum PlainTextReader {
    /// The lines of a text, split at every kind of line break.
    public static func lines(of text: String) -> [String] {
        var lines: [String] = []
        var current = String.UnicodeScalarView()
        var previousWasCarriageReturn = false
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\n":
                if !previousWasCarriageReturn { lines.append(String(current)); current = String.UnicodeScalarView() }
                previousWasCarriageReturn = false
                continue
            case "\r", "\u{2028}", "\u{2029}", "\u{85}", "\u{0B}", "\u{0C}":
                lines.append(String(current))
                current = String.UnicodeScalarView()
                previousWasCarriageReturn = scalar == "\r"
                continue
            default:
                previousWasCarriageReturn = false
                current.append(scalar)
            }
        }
        lines.append(String(current))
        return lines
    }
}

// MARK: - The builder

/// Normalises the lines, joins the ones that go on from the line before, and lays the blocks out over one canonical
/// text. What it leaves out is noise, each piece with its reason.
enum DocumentBuilder {

    private struct Pending {
        var cells: [String]
        var kind: SourceBlock.Kind
        var isEmphasized: Bool
        var followsGap: Bool
        var isTableRow: Bool
        var isRecognized: Bool
        var lineEnd: NormalizedLine.LineEnd
        var page: Int?
        var frame: Rect?
        var column: Int?
        var textStart: Double?
        var fontSize: Double?
        var lastCellX: Double?
        var lastCellBold: Bool
        var columnRight: Double?
        var firstCellLook: SourceBlock.CellLook?
        var ownText: SourceBlock.OwnText?
        /// The lines the block holds, in order: a block of pasted text can still take the line after it (#788), and the
        /// lines that went on in another show how wide the PDF's column was.
        var lines: [(line: NormalizedLine, raw: RawLine)] = []
    }

    static func build(lines: [RawLine], format: SourceFormat) -> (SourceDocument, [LeftOutText]) {
        var leftOut: [LeftOutText] = []
        let normalized = lines.map { LineNormalizer.normalize($0.text) }
        let chatter = chatterLines(normalized)

        var pending: [Pending] = []
        var gap = false
        for (index, line) in normalized.enumerated() {
            let raw = lines[index]
            if chatter.contains(index) {
                leftOut.append(LeftOutText(text: line.text, span: nil, reason: .chatter))
                gap = true
                continue
            }
            switch line.markup {
            case .rule:
                leftOut.append(LeftOutText(text: raw.text.trimmingSpaces().description, span: nil, reason: .markup))
                gap = true
                continue
            case .tableSeparator:
                leftOut.append(LeftOutText(text: raw.text.trimmingSpaces().description, span: nil, reason: .markup))
                if let last = pending.indices.last, pending[last].kind == .line { pending[last].kind = .tableHeader }
                continue
            default:
                break
            }
            if line.isEmpty {
                gap = true
                continue
            }
            let blankBefore = gap
            let followsGap = gap || raw.followsGap
            gap = false
            if let last = pending.indices.last,
               continues(pending[last], with: line, raw: raw, followsGap: followsGap, pasted: format == .pastedText) {
                join(&pending[last], with: line, raw: raw)
                pending[last].lines.append((line, raw))
                continue
            }
            let kind: SourceBlock.Kind
            switch line.markup {
            case .heading(let level): kind = .heading(level: level)
            case .listItem: kind = .listItem
            default: kind = .line
            }
            pending.append(Pending(
                cells: line.cells, kind: kind, isEmphasized: line.isBold || raw.isEmphasized, followsGap: followsGap,
                isTableRow: line.isTableRow, isRecognized: raw.isRecognized, lineEnd: line.lineEnd, page: raw.page, frame: raw.frame,
                column: raw.column,
                textStart: raw.textStart, fontSize: raw.fontSize, lastCellX: raw.lastCellX, lastCellBold: raw.lastCellBold,
                columnRight: raw.columnRight,
                // Only when the PDF's cells are the line's cells one by one is the PDF's first cell the line's first: a
                // cell left out as noise, an icon's glyph, shifts them
                firstCellLook: raw.cellLooks.count == line.cells.count ? raw.cellLooks.first ?? nil : nil,
                ownText: raw.ownText.map { own in
                    SourceBlock.OwnText(
                        x: own.x, fontSize: own.fontSize, isEmphasized: line.isBold || own.isEmphasized,
                        followsGap: blankBefore || own.followsGap
                    )
                },
                lines: [(line, raw)]
            ))
        }
        guard format == .pastedText else { return (layOut(pending, format: format, wraps: []), leftOut) }
        let joined = withUnmarkedLinesJoined(pending)
        return (layOut(joined, format: format, wraps: possibleWraps(joined)), leftOut)
    }

    // MARK: Continuation lines

    /// A line goes on from the block before when nothing separates them and it is not a block of its own: a word broken
    /// by a hyphen, a wrapped line that goes on in lower case after a list item or prose, in a PDF a line indented under
    /// a list item's text, and in pasted text a line after one that ends with a joining word (#788).
    private static func continues(
        _ block: Pending, with line: NormalizedLine, raw: RawLine, followsGap: Bool, pasted: Bool
    ) -> Bool {
        // A scan has no look to tell a heading from the text above it: a line a recognizer read that is a section's
        // heading in a heading's shape starts a block of its own (#678)
        if raw.isRecognized, line.cells.count == 1, SectionVocabulary.kind(ofShapedHeading: line.cells[0]) != nil { return false }
        // In a PDF, a line the layout wrapped goes on in the next line that starts where its last cell starts, in the
        // same style: the same weight, and no emphasis (a larger size) when the text it goes on from has none
        // Only a table's cell or prose wraps: a list in a narrow column looks the same, line by line
        let isProse = (block.cells.last?.words.count ?? 0) >= 6
        if !followsGap, line.markup == .none, line.cells.count == 1, block.column == raw.column, block.cells.count >= 2 || isProse,
           let lastCellX = block.lastCellX, let frame = raw.frame, abs(frame.x - lastCellX) < 2,
           let blockFrame = block.frame, let right = block.columnRight, let firstWord = raw.firstWordWidth,
           blockFrame.maxX + 0.3 * (raw.fontSize ?? 10) + firstWord > right + 1,
           block.lastCellBold == raw.firstCellBold, !raw.isEmphasized || block.isEmphasized,
           block.kind == .line || block.kind == .listItem {
            return true
        }
        guard !followsGap, line.markup == .none, block.cells.count == 1, line.cells.count == 1,
              block.column == raw.column, block.kind == .line || block.kind == .listItem,
              let previous = block.cells.last, let next = line.cells.first else { return false }
        if previous.hasSuffix(":") { return false }
        // A line that opens with emphasis, or is built of parts between bars, is a line of its own
        let rawStart = raw.text.trimmingSpaces()
        if rawStart.hasPrefix("**") || rawStart.hasPrefix("__") || next.contains(" | ") { return false }
        // The next line goes on in lower case with a word, not with an address or a number
        let goesOn = next.split(separator: " ").first.map { token in
            token.first?.isLetter == true && token.allSatisfy { ($0.isLetter && $0.isLowercase) || "-'’,;.".contains($0) }
        } ?? false
        if block.lineEnd != .plain && goesOn { return true }
        // A bracket left open, as a period wrapped at its dash: "(2012 -" and "2015)"
        if previous.filter({ $0 == "(" }).count > previous.filter({ $0 == ")" }).count { return true }
        if goesOn && (block.kind == .listItem || previous.words.count >= 6) { return true }
        if block.kind == .listItem, let textStart = block.textStart, let frame = raw.frame,
           abs(frame.x - textStart) < 3, !line.isBold {
            return true
        }
        if pasted { return goesOnAfterJoiningWord(block, previous: previous, next: next) }
        return false
    }

    /// Pasted text, where a PDF's wraps stay as line breaks: a line that ends with a word that cannot end an item goes on
    /// in the next, which starts with a capital or a digit (#788). Not into a heading, a line that opens with a date (an
    /// entry's head), or, after a line that is no list item, the end of a sentence: the entries' reader reads a
    /// description without markers line by line, and a join there moves where an entry ends. For the same reason a line
    /// in lower case goes on only by the rules above.
    private static func goesOnAfterJoiningWord(_ block: Pending, previous: String, next: String) -> Bool {
        guard !next.startsInLowerCase, SectionVocabulary.kind(ofHeading: next) == nil else { return false }
        if block.kind == .line, next.hasSuffix("."), !next.hasSuffix("..") { return false }
        if DateReader.periods(in: next).contains(where: { $0.range.lowerBound == next.startIndex }) { return false }
        return JoiningWords.endLeavesOpen(previous)
    }

    /// Pasted text: in a list whose items start with a marker, right after a heading or a gap, a line without one between
    /// two items goes on with the item above (#788). Not a line that reads as a line of its own: emphasised, a heading,
    /// a period, a label before a colon or a group of skills, parts between bars, or a sentence. Not after an item that
    /// holds a period either: such items are the heads of jobs or schools, and the lines between them their details. A
    /// list that follows a job's head, where a line between items may be a role, is left as it is.
    private static func withUnmarkedLinesJoined(_ pending: [Pending]) -> [Pending] {
        func isHeading(_ block: Pending) -> Bool {
            if case .heading = block.kind { return true }
            return block.cells.count == 1 && SectionVocabulary.kind(ofHeading: block.cells[0]) != nil
        }
        func goesOn(_ block: Pending) -> Bool {
            guard block.kind == .line, block.cells.count == 1, !block.isEmphasized else { return false }
            let text = block.cells[0]
            return DateReader.periods(in: text).isEmpty && SectionVocabulary.kind(ofHeading: text) == nil
                && !text.hasSuffix(":") && !text.contains(" | ") && !SkillGroups.isLabel(text)
                && !(text.hasSuffix(".") && !text.hasSuffix(".."))
        }
        func holdsAPeriod(_ block: Pending) -> Bool {
            block.cells.contains { !DateReader.periods(in: $0).isEmpty }
        }
        var tails = Set<Int>()
        var index = 0
        while index < pending.count {
            guard pending[index].kind == .listItem else {
                index += 1
                continue
            }
            let opens = index == 0 || pending[index].followsGap || isHeading(pending[index - 1])
            var end = index
            while end + 1 < pending.count, !pending[end + 1].followsGap {
                if pending[end + 1].kind == .listItem {
                    end += 1
                } else if end + 2 < pending.count, pending[end + 1].kind == .line, pending[end + 2].kind == .listItem,
                          !pending[end + 2].followsGap {
                    if opens, !holdsAPeriod(pending[end]), goesOn(pending[end + 1]) { tails.insert(end + 1) }
                    end += 2
                } else {
                    break
                }
            }
            index = end + 1
        }
        guard !tails.isEmpty else { return pending }
        var joined: [Pending] = []
        for (index, block) in pending.enumerated() {
            guard tails.contains(index), var item = joined.popLast() else {
                joined.append(block)
                continue
            }
            for (line, raw) in block.lines {
                join(&item, with: line, raw: raw)
                item.lines.append((line, raw))
            }
            joined.append(item)
        }
        return joined
    }

    /// Pasted text: the blocks whose last line may go on in the next one, as a PDF's wrap (#788). The lines that went on
    /// show the column's width: the longest of them. A line of one cell, as long as that within a tenth, after which
    /// the next line's first word would not have fit, may go on in that line, unless a separator ends the one or opens
    /// the other, or the other is a heading. Without a line that went on, nothing shows a column, and nothing is marked.
    private static func possibleWraps(_ pending: [Pending]) -> Set<Int> {
        func length(_ raw: RawLine) -> Int { raw.text.trimmingSpaces().count }
        let width = pending.flatMap { $0.lines.dropLast().map { length($0.raw) } }.max() ?? 0
        guard width > 0 else { return [] }
        let separators: Set<Character> = [",", ";", "|", "–", "—", "-", ":", "·", "/", "•"]
        var wraps = Set<Int>()
        for index in pending.indices.dropLast() {
            let block = pending[index], next = pending[index + 1]
            guard !next.followsGap, next.kind == .line, block.kind == .line || block.kind == .listItem,
                  block.cells.count == 1, next.cells.count == 1, let last = block.lines.last,
                  let end = block.cells[0].last, let start = next.cells[0].first,
                  !separators.contains(end), !separators.contains(start),
                  SectionVocabulary.kind(ofHeading: next.cells[0]) == nil else { continue }
            let lineLength = length(last.raw)
            let firstWord = next.cells[0].split(separator: " ").first?.count ?? 0
            if 10 * lineLength <= 11 * width, lineLength + 1 + firstWord > width { wraps.insert(index) }
        }
        return wraps
    }

    private static func join(_ block: inout Pending, with line: NormalizedLine, raw: RawLine) {
        guard let previous = block.cells.last, let next = line.cells.first else { return }
        let joined: String
        switch block.lineEnd {
        case .softHyphen:
            // The soft hyphen is already gone: the word's two parts meet
            joined = previous + next
        case .hyphen:
            // A visible hyphen before a lower-case letter only broke the word; before a capital it is part of the word,
            // and in a web address it is the address's own: a narrow column breaks an address only after one
            let brokeTheWord = next.startsInLowerCase && (previous.hasSuffix("-") || previous.hasSuffix("‐"))
                && !endsInWebAddress(previous)
            joined = brokeTheWord ? String(previous.dropLast()) + next : previous + next
        case .plain:
            joined = previous + " " + next
        }
        block.cells[block.cells.count - 1] = joined
        block.lineEnd = line.lineEnd
        // With one cell, the line joins the block's first cell: its main text keeps its size only when the line is one
        // cell in that size too; otherwise the cell holds its text in two sizes, and tells neither
        if block.cells.count == 1, raw.cellLooks.count != 1 || raw.cellLooks[0]?.fontSize != block.firstCellLook?.fontSize {
            block.firstCellLook = nil
        }
        // A block of two lines is measured by its rows, as before: its own words could start and end on either
        block.ownText = nil
        // The block's frame ends where its last line ends, so a wrapped line is told from the line it wrapped
        if let frame = raw.frame, let old = block.frame {
            let united = old.union(frame)
            block.frame = Rect(x: united.x, y: united.y, width: frame.maxX - united.x, height: united.height)
        } else if let frame = raw.frame {
            block.frame = frame
        }
    }

    /// Whether a text ends in a web address: its last word starts with a scheme or "www.", or is a host with a dot
    /// followed by a path ("linkedin.com/in/…"). A slash alone makes no address: "Marketing/Kommuni-" is a word.
    private static func endsInWebAddress(_ text: String) -> Bool {
        guard let last = text.split(whereSeparator: \.isWhitespace).last?.lowercased() else { return false }
        if last.hasPrefix("http://") || last.hasPrefix("https://") || last.hasPrefix("www.") { return true }
        guard let slash = last.firstIndex(of: "/") else { return false }
        let host = last[..<slash].split(separator: ".", omittingEmptySubsequences: false)
        return host.count >= 2 && host.allSatisfy { !$0.isEmpty && $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" } }
    }

    // MARK: A chat assistant's sentences

    /// The opening and closing sentences of a chat assistant's answer: among the first and last three lines, a line
    /// that opens as such a sentence does in the six languages, and that introduces or offers something.
    private static func chatterLines(_ lines: [NormalizedLine]) -> Set<Int> {
        let content = lines.indices.filter { !lines[$0].isEmpty && lines[$0].markup != .rule && lines[$0].markup != .tableSeparator }
        var found = Set<Int>()
        for index in content.prefix(3) {
            let line = lines[index]
            if case .heading = line.markup { break }
            let text = line.text
            let folded = String(text.folded.drop { !$0.isLetter })
            let introduces = text.hasSuffix(":") || text.hasSuffix("!") || documentWords.contains { folded.contains($0) }
            guard openingPhrases.contains(where: { folded.hasPrefix($0) }), introduces, text.words.count >= 3 else { break }
            found.insert(index)
        }
        for index in content.suffix(3).reversed() {
            let folded = String(lines[index].text.folded.drop { !$0.isLetter })
            guard closingPhrases.contains(where: { folded.hasPrefix($0) }), lines[index].text.words.count >= 4 else { break }
            found.insert(index)
        }
        return found
    }

    private static let documentWords = ["cv", "curriculum", "lebenslauf", "resume", "currículo".folded, "version", "versione"]

    private static let openingPhrases = [
        "sure", "certainly", "of course", "absolutely", "here's", "here is", "here are", "below is", "great", "okay",
        "ecco", "certo", "certamente", "ok", "va bene", "perfetto", "di seguito", "qui sotto", "ho preparato", "ho riscritto",
        "hier ist", "hier sind", "gerne", "natürlich", "klar", "sicher", "nachfolgend",
        "aquí tienes", "aquí está", "claro", "por supuesto", "a continuación",
        "voici", "bien sûr", "certainement", "ci-dessous", "avec plaisir",
        "aqui está", "aqui estão", "segue", "com certeza", "abaixo",
    ].map(\.folded)

    private static let closingPhrases = [
        "let me know", "if you'd like", "if you want", "would you like", "i can also", "hope this", "feel free",
        "fammi sapere", "se vuoi", "se desideri", "posso anche", "spero", "vuoi che",
        "lass mich wissen", "sag mir", "wenn du", "möchtest du", "ich kann", "ich hoffe", "falls du",
        "avísame", "dime si", "si quieres", "si deseas", "puedo", "espero", "¿quieres", "quieres que",
        "dis-moi", "n'hésite", "si tu veux", "si vous souhaitez", "je peux", "j'espère", "souhaites-tu",
        "diz-me", "avisa-me", "se quiser", "se quiseres", "posso também", "queres que", "quer que",
    ].map(\.folded)

    // MARK: Layout

    private static func layOut(_ pending: [Pending], format: SourceFormat, wraps: Set<Int>) -> SourceDocument {
        var text = String.UnicodeScalarView()
        var offset = 0
        var blocks: [SourceBlock] = []
        for (index, block) in pending.enumerated() {
            if index > 0 {
                text.append("\n")
                offset += 1
            }
            let start = offset
            var cells: [SourceSpan] = []
            for (cellIndex, cell) in block.cells.enumerated() {
                if cellIndex > 0 {
                    text.append("\t")
                    offset += 1
                }
                let scalars = cell.unicodeScalars
                text.append(contentsOf: scalars)
                cells.append(SourceSpan(offset, offset + scalars.count))
                offset += scalars.count
            }
            var made = SourceBlock(
                index: index, span: SourceSpan(start, offset), cells: cells, kind: block.kind, isEmphasized: block.isEmphasized,
                followsGap: block.followsGap, page: block.page, frame: block.frame, column: block.column, fontSize: block.fontSize,
                isTableRow: block.isTableRow, isRecognized: block.isRecognized,
                firstCellLook: block.firstCellLook, ownText: block.ownText
            )
            made.mayGoOn = wraps.contains(index)
            blocks.append(made)
        }
        return SourceDocument(format: format, text: String(text), blocks: blocks)
    }
}
