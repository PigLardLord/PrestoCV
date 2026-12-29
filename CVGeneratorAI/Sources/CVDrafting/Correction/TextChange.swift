/// One change between the person's text and a corrected one, as a screen marks it and a voice reads it.
///
/// A word is what stands between blanks, so a changed comma or full stop is a change of the word before it.
public struct TextChange: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case added
        case removed
        case changed
    }

    public let kind: Kind
    /// The person's word or words; empty when `kind` is `added`.
    public let written: String
    /// The words in their place; empty when `kind` is `removed`.
    public let proposed: String
    /// Where to mark the corrected text: the new words, or the two neighbours of a word taken away.
    public let marks: [Range<String.Index>]

    /// The changes from `written` to `corrected`, in the order of the text. The marks are places in `corrected`.
    public static func changes(from written: String, to corrected: String) -> [TextChange] {
        let after = words(of: corrected)
        let steps = Alignment(words(of: written), after, match: match).steps
        var changes: [TextChange] = []
        var lost: [Word] = []
        var added: [Word] = []
        // How many words of `after` were read.
        var place = 0
        func close() {
            if lost.count == added.count {
                for (old, new) in zip(lost, added) { changes.append(changed([old], [new])) }
            } else if added.isEmpty {
                let neighbours = [place - 1, place].filter(after.indices.contains)
                let marks = neighbours.map { after[$0].range }
                changes.append(TextChange(kind: .removed, written: joined(lost), proposed: "", marks: marks))
            } else if lost.isEmpty {
                let marks = added.map(\.range)
                changes.append(TextChange(kind: .added, written: "", proposed: joined(added), marks: marks))
            } else {
                changes.append(changed(lost, added))
            }
            lost = []
            added = []
        }
        for step in steps {
            if step.isMatch {
                close()
                if step.before.map(\.text) != step.after.map(\.text) {
                    changes.append(changed(Array(step.before), Array(step.after)))
                }
            } else {
                lost += step.before
                added += step.after
            }
            place += step.after.count
        }
        close()
        return changes
    }

    // MARK: - Words

    private struct Word {
        let text: String
        let range: Range<String.Index>
        /// The letters and digits alone, folded.
        let key: String
    }

    private static func words(of text: String) -> [Word] {
        text.split { $0.isWhitespace }.map { word in
            let key = CorrectionText.folded(String(word)).filter { $0.isLetter || $0.isNumber }
            return Word(text: String(word), range: word.startIndex..<word.endIndex, key: key)
        }
    }

    private static func match(_ before: [Word], _ after: [Word]) -> AlignmentMatch? {
        if before.map(\.text) == after.map(\.text) { return .same }
        let old = before.map(\.key).joined()
        let new = after.map(\.key).joined()
        if old == new { return .near }
        return before.count == after.count && Spelling.isNear(old, new) ? .near : nil
    }

    private static func changed(_ old: [Word], _ new: [Word]) -> TextChange {
        TextChange(kind: .changed, written: joined(old), proposed: joined(new), marks: new.map(\.range))
    }

    private static func joined(_ words: [Word]) -> String { words.map(\.text).joined(separator: " ") }
}
