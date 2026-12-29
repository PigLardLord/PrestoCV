/// The check of a correction, in code: it keeps the person's facts, or the person's text stays as written (ADR 0047).
///
/// It lines the two texts up word by word. Every word stays, and a word the language has stays as it is: a correction
/// may change its accents, its apostrophe or its capital, give it the ending that the word before asks for, or swap it
/// with one that people confuse it with, from closed lists. Only a word the language does not have may be respelled,
/// into one it has and that sounds alike. When in doubt the correction is refused, and the person's text stays.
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
        /// A word was respelled into another one, or into one that no dictionary has.
        case otherWord
        /// A sign beside a word or a number was lost, added or changed ("C++", "20%", a quotation mark).
        case sign
        case lostWord
        /// The proposal goes on after the person's last word: only the person knows how a text ends.
        case addedAtEnd
        /// A sentence was cut in two or two were joined, which can move a "not" to another word.
        case sentence
        case language
    }

    private typealias Piece = CorrectionText.Piece
    private typealias Steps = Alignment<Piece>

    private let language: CorrectionLanguage
    private let words: CorrectionWords
    private let dictionary: any KnownWords

    init(language: CorrectionLanguage, dictionary: any KnownWords) {
        self.language = language
        words = .of(language)
        self.dictionary = dictionary
    }

    /// The reason to refuse `corrected`, or nil when it may be shown.
    func refusal(of corrected: String, for written: String) async -> Refusal? {
        let before = CorrectionText(written, in: language)
        let after = CorrectionText(corrected, in: language)
        guard !after.pieces.isEmpty else { return .empty }
        guard !changesLanguage(from: before.pieces, to: after.pieces) else { return .language }
        let steps = Alignment(before.pieces, after.pieces, match: match).steps
        guard !goesOn(steps) else { return .addedAtEnd }
        let lexicon = await lexicon(for: steps)
        for (index, step) in steps.enumerated() {
            let refusal = step.isMatch
                ? refusal(ofMatch: step, after: previous(of: index, in: steps), lexicon)
                : refusal(ofChange: step, at: index, in: steps)
            if let refusal { return refusal }
        }
        return before.lastSigns == after.lastSigns ? nil : .sign
    }

    /// The dictionary's answers about the words that are written differently in the two texts.
    private func lexicon(for steps: [Steps.Step]) async -> Lexicon {
        var asked: Set<String> = []
        for step in steps where step.isMatch && step.before.map(\.exact) != step.after.map(\.exact) {
            for piece in step.before + step.after { asked.formUnion(Lexicon.forms(of: piece.text)) }
        }
        return asked.isEmpty ? Lexicon(known: []) : Lexicon(known: await dictionary.known(among: asked, in: language))
    }

    /// The word before a step, when both texts have it there. The French "ne" that a correction adds is read past.
    private func previous(of index: Int, in steps: [Steps.Step]) -> Piece? {
        let before = steps[..<index].last { !$0.before.isEmpty || !isNegation($0.after.first) }
        return before?.isMatch == true ? before?.before.last : nil
    }

    // MARK: - Two words lined up

    private func refusal(ofMatch step: Steps.Step, after previous: Piece?, _ lexicon: Lexicon) -> Refusal? {
        guard step.before.map(\.signs).joined() == step.after.map(\.signs).joined() else { return .sign }
        guard !movesSentence(step) else { return .sentence }
        guard let old = step.before.first, let new = step.after.first else { return nil }
        guard step.before.count == 1, step.after.count == 1 else { return refusal(ofJoin: step, lexicon) }
        if old.isNumber || new.isNumber { return changesNumber(old, new, lexicon) ? .number : nil }
        guard old.exact != new.exact else { return nil }
        if old.isName { return .name }
        let isGrade = old.key.count == 1 && previous.map { CorrectionWords.grades.contains($0.key) } == true
        if isGrade { return .otherWord }
        if areAlike(old, new) { return nil }
        let isAgreement = CorrectionAgreement.of(language).asks(for: new, insteadOf: old, after: previous)
        if isAgreement, lexicon.has(new.text) { return nil }
        return old.key == new.key
            ? refusal(ofAccents: new, on: old, lexicon) : refusal(ofLetters: new, for: old, lexicon)
    }

    /// Accents alone: allowed on a word the language has too, unless they tell another time. German marks another word
    /// or another time with them ("fuhren", "führen"), so there they are allowed only on a word it does not have.
    private func refusal(ofAccents new: Piece, on old: Piece, _ lexicon: Lexicon) -> Refusal? {
        guard isKnown(old, lexicon) else { return isWord(new, lexicon) ? nil : .otherWord }
        if language == .german { return .otherWord }
        if words.small.contains(old.key) || words.fixed.contains(old.key) { return nil }
        return CorrectionEndings.of(language).tellAnother(old, new) ? .ending : nil
    }

    private func refusal(ofLetters new: Piece, for old: Piece, _ lexicon: Lexicon) -> Refusal? {
        // A capital that comes with other letters makes a name, and an unknown word with a capital may be one. German
        // gives every noun a capital, so there the correction's says nothing.
        if new.isCapital, !old.isCapital, language != .german { return .name }
        if CorrectionEndings.of(language).differ(old, new) { return .ending }
        if isKnown(old, lexicon) { return .otherWord }
        if language == .german, old.text.first?.isUppercase == true { return .name }
        return isWord(new, lexicon) && Spelling.isSlip(old.key, new.key, in: language) ? nil : .otherWord
    }

    private func isKnown(_ piece: Piece, _ lexicon: Lexicon) -> Bool {
        words.small.contains(piece.key) || words.fixed.contains(piece.key) || lexicon.has(piece.text)
    }

    /// Whether the language has the word a correction writes, and not only as a name; in German a noun looks like one.
    private func isWord(_ piece: Piece, _ lexicon: Lexicon) -> Bool {
        language == .german ? lexicon.has(piece.text) : lexicon.hasInSmallLetters(piece.text)
    }

    /// Two words written as one, or one as two, letter for letter. "In esperto" is not "inesperto".
    private func refusal(ofJoin step: Steps.Step, _ lexicon: Lexicon) -> Refusal? {
        let isJoined = step.before.count == 2
        let (pair, whole) = isJoined ? (step.before, step.after) : (step.after, step.before)
        guard let one = whole.first, let second = pair.last else { return nil }
        let isRespelled = step.before.map(\.exact).joined() != step.after.map(\.exact).joined()
        if isRespelled, step.before.contains(where: \.isName) { return .name }
        if second.isBound || words.joined.contains(one.key) { return nil }
        let wasWritten = isJoined ? !pair.allSatisfy { isKnown($0, lexicon) } : !isKnown(one, lexicon)
        let isRight = isJoined ? isWord(one, lexicon) : pair.allSatisfy { isKnown($0, lexicon) }
        return wasWritten && isRight ? nil : .otherWord
    }

    // MARK: - A word lost or added

    private func refusal(ofChange step: Steps.Step, at index: Int, in steps: [Steps.Step]) -> Refusal? {
        for piece in step.before {
            if let refusal = refusal(of: piece, otherwise: .lostWord) { return refusal }
        }
        for piece in step.after where !mayComeIn(piece, at: index, in: steps) {
            return refusal(of: piece, otherwise: .addedWord)
        }
        return nil
    }

    private func refusal(of piece: Piece, otherwise: Refusal) -> Refusal? {
        if piece.isNumber { return .number }
        if words.fixed.contains(piece.key) { return .limit }
        return piece.isName ? .name : otherwise
    }

    /// The only words a correction may add: the French "ne" of a negation the person wrote, and the English "a", which
    /// is not one beside a limiting word ("little" and "a little") or a grade ("licence a").
    private func mayComeIn(_ piece: Piece, at index: Int, in steps: [Steps.Step]) -> Bool {
        guard piece.signs.isEmpty else { return false }
        let next = steps[(index + 1)...].lazy.flatMap(\.after)
        switch language {
        case .french:
            let negations: Set<String> = ["pas", "jamais", "rien", "aucun", "aucune"]
            return isNegation(piece) && next.prefix(3).contains { negations.contains($0.key) }
        case .english:
            guard ["a", "an"].contains(piece.key), let word = next.first else { return false }
            let isAfterGrade = steps[..<index].last?.after.last.map { CorrectionWords.grades.contains($0.key) } == true
            return !isAfterGrade && !word.isNumber && !words.fixed.contains(word.key) && !words.small.contains(word.key)
        case .italian, .german, .spanish, .portuguese: return false
        }
    }

    private func isNegation(_ piece: Piece?) -> Bool { language == .french && ["ne", "n"].contains(piece?.key) }

    /// More words after the last one both texts have than the person wrote there. As many is a last word put in place
    /// of another, which the other rules judge.
    private func goesOn(_ steps: [Steps.Step]) -> Bool {
        let end = steps.reversed().prefix { !$0.isMatch }
        return end.reduce(0) { $0 + $1.after.count - $1.before.count } > 0
    }

    /// Numbers are left out: the stop before one is often an abbreviation's ("ca. 30").
    private func movesSentence(_ step: Steps.Step) -> Bool {
        guard let old = step.before.first, let new = step.after.first,
              !old.isNumber, !new.isNumber else { return false }
        return old.starts != new.starts
    }

    // MARK: - Two words that are one

    private func match(_ before: [Piece], _ after: [Piece]) -> AlignmentMatch? {
        guard before.count == 1, after.count == 1 else {
            // Written in one piece or in two, letter for letter: with a letter to spare, a short word lost or added
            // beside a long one ("clienti e") would read as a slip. Numbers were read before, and stay whole.
            guard !(before + after).contains(where: \.isNumber) else { return nil }
            return before.map(\.key).joined() == after.map(\.key).joined() ? .same : nil
        }
        let old = before[0]
        let new = after[0]
        if old.isNumber || new.isNumber { return matchNumbers(old, new) }
        if old.key == new.key { return .same }
        if areAlike(old, new) { return .near }
        if words.fixed.contains(old.key) || words.fixed.contains(new.key) { return nil }
        return Spelling.isNear(old.key, new.key) ? .near : nil
    }

    private func areAlike(_ old: Piece, _ new: Piece) -> Bool {
        words.alike.contains { $0.contains(old.key) && $0.contains(new.key) }
    }

    private func matchNumbers(_ old: Piece, _ new: Piece) -> AlignmentMatch? {
        if old.isNumber, new.isNumber { return old.key == new.key ? .same : nil }
        let (number, word) = old.isNumber ? (old, new) : (new, old)
        let ones: Set<String> = [
            "one", "un", "uno", "una", "une", "ein", "eine", "einen", "einem", "einer", "um", "uma",
        ]
        if number.key == "1", ones.contains(word.key) { return .same }
        // A number word misspelt by the person: long enough to be no other word.
        guard new.isNumber, !new.word.allSatisfy(\.isNumber),
              max(old.word.count, new.word.count) > 5 else { return nil }
        return Spelling.distance(old.word, new.word) < 2 ? .near : nil
    }

    /// A number in digits for a word: right for "one" and for a misspelt number near no other one. "Sesenta" is as near
    /// to 60 as to 70 in Portuguese.
    private func changesNumber(_ old: Piece, _ new: Piece, _ lexicon: Lexicon) -> Bool {
        guard !old.isNumber, new.key != "1" else { return false }
        let near = WrittenNumbers.of(language).values.filter { Spelling.distance($0.key, old.word) < 2 }
        return isKnown(old, lexicon) || Set(near.values).count > 1
    }

    // MARK: - Language

    /// True when the correction speaks another language's small words where the person's text did not.
    private func changesLanguage(from before: [Piece], to after: [Piece]) -> Bool {
        CorrectionLanguage.allCases.contains { other in
            other != language && lead(of: other, in: after) > max(0, lead(of: other, in: before))
        }
    }

    /// How many more small words of `other` than of the person's language a text has.
    private func lead(of other: CorrectionLanguage, in pieces: [Piece]) -> Int {
        let theirs = CorrectionWords.of(other).small
        return pieces.count { theirs.contains($0.key) } - pieces.count { words.small.contains($0.key) }
    }
}
