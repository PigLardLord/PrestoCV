/// The check of a correction, in code: it keeps the person's facts, or the person's text stays as written (ADR 0047).
///
/// It lines the two texts up word by word. A word may stay, change a few letters, or be written in one piece instead of
/// two; only small words such as articles may come and go.
struct CorrectionCheck: Sendable {
    /// Why a correction is not shown.
    enum Refusal: Sendable, Equatable, CaseIterable {
        case empty
        case number
        case name
        /// A negation or a limiting word ("only", "a little") was added, lost or changed.
        case limit
        /// A word tells another person, time or gender ("leggo" to "leggi").
        case ending
        /// A word came in that the person did not write.
        case addedWord
        case lostWord
        /// A sentence was cut in two or two were joined, which can move a "not" to another word.
        case sentence
        case language
        case tooFewWordsKept
    }

    /// The share of the person's words a correction has to keep, from 0 to 1. In the probe of 2026-12-29, on a Mac in
    /// six languages, the right corrections kept 0.93 or more; the room below is for short texts.
    static let smallestShareKept = 0.8

    private let language: CorrectionLanguage
    private let words: CorrectionWords

    init(language: CorrectionLanguage) {
        self.language = language
        words = .of(language)
    }

    /// The reason to refuse `corrected`, or nil when it may be shown.
    func refusal(of corrected: String, for written: String) -> Refusal? {
        let before = CorrectionText(written, in: language).pieces
        let after = CorrectionText(corrected, in: language).pieces
        guard !after.isEmpty else { return .empty }
        guard !changesLanguage(from: before, to: after) else { return .language }
        let steps = Alignment(before, after, match: match).steps
        var previous: String?
        for step in steps {
            if let refusal = refusal(of: step, after: previous) { return refusal }
            previous = step.after.last?.key ?? previous
        }
        return Self.shareKept(steps) < Self.smallestShareKept ? .tooFewWordsKept : nil
    }

    /// The share of the person's words the correction keeps, spelling aside.
    private static func shareKept(_ steps: [Alignment.Step]) -> Double {
        var kept = 0
        var all = 0
        for step in steps {
            all += step.before.count
            if step.isMatch { kept += step.before.count }
        }
        return all == 0 ? 1 : Double(kept) / Double(all)
    }

    // MARK: - One step

    private func refusal(of step: Alignment.Step, after previous: String?) -> Refusal? {
        if step.isMatch {
            let isRespelled = step.before.map(\.exact).joined() != step.after.map(\.exact).joined()
            if isRespelled, step.before.contains(where: \.isName) { return .name }
            if isRespelled, changesEnding(step, after: previous) { return .ending }
            return movesSentence(step) ? .sentence : nil
        }
        for piece in step.before {
            if let refusal = refusal(of: piece, otherwise: .lostWord) { return refusal }
        }
        for piece in step.after {
            if let refusal = refusal(of: piece, otherwise: .addedWord) { return refusal }
        }
        return nil
    }

    private func changesEnding(_ step: Alignment.Step, after previous: String?) -> Bool {
        guard step.before.count == 1, step.after.count == 1, let old = step.before.first, let new = step.after.first,
              !old.isNumber, !new.isNumber, !words.fixed.contains(old.key), !words.small.contains(old.key),
              !areAlike(old, new) else { return false }
        return CorrectionEndings.of(language).differ(old, new, after: previous)
    }

    /// Numbers are left out: the stop before one is often an abbreviation's ("ca. 30").
    private func movesSentence(_ step: Alignment.Step) -> Bool {
        guard let old = step.before.first, let new = step.after.first,
              !old.isNumber, !new.isNumber else { return false }
        return old.starts != new.starts
    }

    private func refusal(of piece: CorrectionText.Piece, otherwise: Refusal) -> Refusal? {
        if piece.isNumber { return .number }
        if words.fixed.contains(piece.key) { return .limit }
        if words.small.contains(piece.key) { return nil }
        return piece.isName ? .name : otherwise
    }

    // MARK: - Two words that are one

    private func match(_ before: [CorrectionText.Piece], _ after: [CorrectionText.Piece]) -> Alignment.Match? {
        guard before.count == 1, after.count == 1 else {
            // Written in one piece or in two. Numbers were read before, and stay whole. With one letter to spare at
            // most, so that a short word lost beside a long one ("peu espagnol") does not read as a slip.
            guard !(before + after).contains(where: \.isNumber) else { return nil }
            let old = before.map(\.key).joined()
            let new = after.map(\.key).joined()
            if old == new { return .same }
            let hasFixedWord = (before + after).contains { words.fixed.contains($0.key) }
            return old.count > 6 && !hasFixedWord && Self.distance(old, new) < 2 ? .near : nil
        }
        let old = before[0]
        let new = after[0]
        if old.isNumber || new.isNumber { return matchNumbers(old, new) }
        if old.key == new.key { return .same }
        if areAlike(old, new) { return .near }
        if words.fixed.contains(old.key) || words.fixed.contains(new.key) { return nil }
        if new.isCapital, !old.isCapital, language != .german {
            return Self.distance(old.key, new.key) < 2 ? .near : nil
        }
        return Self.isNear(old.key, new.key) ? .near : nil
    }

    private func areAlike(_ old: CorrectionText.Piece, _ new: CorrectionText.Piece) -> Bool {
        words.alike.contains { $0.contains(old.key) && $0.contains(new.key) }
    }

    private func matchNumbers(_ old: CorrectionText.Piece, _ new: CorrectionText.Piece) -> Alignment.Match? {
        if old.isNumber, new.isNumber { return old.key == new.key ? .same : nil }
        let (number, word) = old.isNumber ? (old, new) : (new, old)
        let ones: Set<String> = [
            "one", "un", "uno", "una", "une", "ein", "eine", "einen", "einem", "einer", "um", "uma",
        ]
        if number.key == "1", ones.contains(word.key) { return .same }
        // A number word misspelt by the person: long enough to be no other word.
        guard new.isNumber, !new.word.allSatisfy(\.isNumber),
              max(old.word.count, new.word.count) > 5 else { return nil }
        return Self.distance(old.word, new.word) < 2 ? .near : nil
    }

    /// Two spellings of one word: one letter apart in a short word, two or three in a long one.
    private static func isNear(_ old: String, _ new: String) -> Bool {
        guard min(old.count, new.count) > 2 else { return false }
        let longest = max(old.count, new.count)
        return distance(old, new) <= (longest < 6 ? 1 : longest < 10 ? 2 : 3)
    }

    /// How many letters to add, drop, change or swap to make one word the other.
    static func distance(_ old: String, _ new: String) -> Int {
        let old = Array(old)
        let new = Array(new)
        var beforeLast: [Int] = []
        var last = Array(0...new.count)
        for (row, letter) in old.enumerated() {
            var current = [row + 1]
            for (column, other) in new.enumerated() {
                var best = min(last[column + 1] + 1, current[column] + 1, last[column] + (letter == other ? 0 : 1))
                if row > 0, column > 0, letter == new[column - 1], old[row - 1] == other {
                    best = min(best, beforeLast[column - 1] + 1)
                }
                current.append(best)
            }
            beforeLast = last
            last = current
        }
        return last[new.count]
    }

    // MARK: - Language

    /// True when the correction speaks another language's small words where the person's text did not.
    private func changesLanguage(from before: [CorrectionText.Piece], to after: [CorrectionText.Piece]) -> Bool {
        CorrectionLanguage.allCases.contains { other in
            other != language && lead(of: other, in: after) > max(0, lead(of: other, in: before))
        }
    }

    /// How many more small words of `other` than of the person's language a text has.
    private func lead(of other: CorrectionLanguage, in pieces: [CorrectionText.Piece]) -> Int {
        let theirs = CorrectionWords.of(other).small
        return pieces.count { theirs.contains($0.key) } - pieces.count { words.small.contains($0.key) }
    }
}
