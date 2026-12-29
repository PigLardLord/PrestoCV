/// The sentences of a profile (#993): what ends one, and where a text has one.
extension TextLines {
    private static let stops: Set<Character> = [".", "!", "?", "…"]
    /// Marks after which a full stop would be a second one.
    private static let pauses: Set<Character> = [",", ";", ":", "-", "–", "—"]
    private static let closings: Set<Character> = [")", "]", "\"", "”", "»", "’", "'"]

    // MARK: Ends

    /// `text` with a full stop, unless it ends with a mark of its own.
    static func ended(_ text: String) -> String {
        guard let last = text.last, !pauses.contains(last), !endsASentence(text[...]) else { return text }
        return text + "."
    }

    /// Whether `text` ends with a stop, also one inside its last brackets or quotes.
    private static func endsASentence(_ text: Substring) -> Bool {
        text.last { !closings.contains($0) && !$0.isWhitespace }.map(stops.contains) ?? false
    }

    // MARK: Finding one

    /// Where `text` has `line` as a whole sentence, with the full stop it gets there: after the end of another or at
    /// the start of a line, and before white space or the end.
    static func sentence(_ line: String, in text: String) -> Range<String.Index>? {
        text.ranges(of: ended(line)).first { range in
            guard range.upperBound == text.endIndex || text[range.upperBound].isWhitespace else { return false }
            let before = text[..<range.lowerBound]
            guard let last = before.last else { return true }
            let gap = before.reversed().prefix(while: \.isWhitespace)
            return last.isWhitespace && (gap.contains("\n") || gap.count == before.count || endsASentence(before))
        }
    }

    /// `text` without the sentence at `range`, the space that parted it from the next one, and its line when nothing
    /// else is on it.
    static func removing(_ range: Range<String.Index>, from text: String) -> String {
        func isSpace(_ character: Character) -> Bool { character.isWhitespace && character != "\n" }
        var before = text[..<range.lowerBound], after = text[range.upperBound...].drop(while: isSpace)
        guard after.first ?? "\n" == "\n" else { return String(before + after) }
        while let last = before.last, isSpace(last) { before.removeLast() }
        if before.last ?? "\n" == "\n" {
            if after.isEmpty { before = before.dropLast() } else { after = after.dropFirst() }
        }
        return String(before + after)
    }
}
