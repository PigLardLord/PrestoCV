/// How the sentences of a profile are read and joined (#993): what ends one, and where a text has one.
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

    /// `text` without the stops and pauses at its end.
    static func withoutStop(_ text: String) -> String {
        String(text.reversed().drop { stops.contains($0) || pauses.contains($0) || $0.isWhitespace }.reversed())
    }

    // MARK: Reading the person's own sentences

    /// The sentences of `lines`, the person's own text. A line break ends one only where the text does: a line that
    /// goes on in lower case, or after a comma or a line after which the text goes on (`goesOn`), is joined to the one
    /// before. A blank line always ends one. The marks of a list are left out; its items in lower case are joined as
    /// one list, with commas. A number is such a mark only in a list of numbers (`isInAList`): any other is the
    /// person's own, as the day of a date, and goes on with a sentence that has not ended.
    static func sentences(in lines: [String], goesOn isUnfinished: (String) -> Bool) -> [String] {
        var sentences: [String] = []
        var goesOn = false, item: Int?
        let texts = lines.map(LineID.trimmedLine)
        for (index, text) in texts.enumerated() {
            let open = goesOn ? sentences.last.flatMap { endsASentence($0[...]) ? nil : $0 } : nil
            let number = listNumber(of: text)
            let isOwnNumber = number.map { number in
                // The entry after the last one, whatever ends the line before
                if item == number - 1 { return false }
                let isInTheMiddle = open.map { $0.last == "," || isUnfinished($0) } ?? false
                return isInTheMiddle || !isInAList(number, before: texts[(index + 1)...])
            } ?? false
            if !isOwnNumber, let number { item = number }
            let words = isOwnNumber ? text : withoutListMark(text)
            guard let first = words.first else {
                goesOn = false
                continue
            }
            if let before = open {
                let isPaused = before.last.map(pauses.contains) ?? false
                let isItem = words != text
                if isOwnNumber || first.isLowercase
                    || !isItem && (first == "(" || before.last == "," || isUnfinished(before)) {
                    sentences[sentences.count - 1] = before + (isItem && !isPaused ? ", " : " ") + words
                    continue
                }
            }
            sentences.append(words)
            goesOn = true
        }
        return sentences
    }

    /// Whether a line that starts with `number` starts a list of numbers: the next number is on a line `later`.
    private static func isInAList(_ number: Int, before later: ArraySlice<String>) -> Bool {
        later.contains { listNumber(of: $0) == number + 1 }
    }

    /// The number that is the mark at the start of `text`, nil when it has another mark or none.
    static func listNumber(of text: String) -> Int? { listMark(of: text).flatMap { Int($0.dropLast()) } }

    /// `text` without the mark of a list at its start: a bullet, or a dash, a star or a short number before a space.
    static func withoutListMark(_ text: String) -> String {
        listMark(of: text).map { LineID.trimmedLine(String(text[$0.endIndex...])) } ?? text
    }

    /// The mark of a list at the start of `text`, nil when it has none.
    static func listMark(of text: String) -> Substring? {
        if let first = text.first, "•◦▪‣●○■·".contains(first) { return text.prefix(1) }
        let digits = text.prefix { "0123456789".contains($0) }
        let mark: Substring
        if (1...2).contains(digits.count) {
            mark = text.prefix(digits.count + 1)
            guard mark.hasSuffix(".") || mark.hasSuffix(")") else { return nil }
        } else {
            mark = text.prefix(1)
            guard ["-", "–", "—", "*", "+"].contains(mark) else { return nil }
        }
        return text[mark.endIndex...].first?.isWhitespace ?? true ? mark : nil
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

    /// Whether `text` has `words` as whole words, in any case.
    static func says(_ words: String, in text: String) -> Bool {
        func isInAWord(_ character: Character) -> Bool { character.isLetter || character.isNumber }
        let text = text.lowercased()
        return text.ranges(of: words.lowercased()).contains { range in
            !(text[..<range.lowerBound].last.map(isInAWord) ?? false)
                && !(text[range.upperBound...].first.map(isInAWord) ?? false)
        }
    }
}
