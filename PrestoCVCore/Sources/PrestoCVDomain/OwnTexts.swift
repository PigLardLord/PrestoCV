/// The texts of a CV that the person wrote, one line each, and what they decided on them (ADR 0047, #993): a correction
/// of the spelling and grammar is a proposal, and a sentence that seems cut off waits for its end. Nothing here changes
/// a text by itself: only `CV.answer(_:to:isCutOff:)` does, and the text as written stays in the decision (`TextDecision`).

// MARK: - A decision

/// What the person decided on one of their texts. It holds while the CV has `text` on its `line` at `place`, wherever
/// an edit of the other lines moves it: once the person changes that text, the decision goes (`DraftBlock.held`).
public struct TextDecision: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// The correction as proposed.
        case used
        /// The correction as the person changed it.
        case edited
        /// The person's text, and not the correction proposed.
        case kept
        /// The person's text, whose end seemed cut off; no correction was decided on.
        case endMeant
    }

    /// The summary, or the description of an entry.
    public let place: ValuePlace
    /// The line of `text` at `place`: another line can read the same.
    public private(set) var line: Int
    /// The text as the person wrote it.
    public let written: String
    /// The correction the person decided on; nil while they decided on the end alone.
    public let proposal: String?
    /// The text in the CV.
    public let text: String
    /// Whether the person was told that the text seems cut off, and left it as it is.
    public let isEndMeant: Bool

    public var kind: Kind {
        guard let proposal else { return .endMeant }
        return text == proposal ? .used : text == written ? .kept : .edited
    }

    /// Nil for a place that holds no text of the person's, a line before the first, a text that is not one line, a
    /// proposal that changes nothing, or a decision on nothing.
    package init?(place: ValuePlace, line: Int, written: String, proposal: String?, text: String, isEndMeant: Bool) {
        guard place.holdsOwnTexts, line >= 0, [written, proposal ?? written, text].allSatisfy(Self.isText),
              proposal != written, proposal != nil || isEndMeant && text == written else { return nil }
        self.place = place; self.line = line; self.written = written; self.proposal = proposal; self.text = text
        self.isEndMeant = isEndMeant
    }

    /// The decision once its text is on another line.
    func moved(to line: Int) -> TextDecision {
        var moved = self
        moved.line = line
        return moved
    }

    private static func isText(_ text: String) -> Bool {
        LineID.isLine(text, upTo: CVLimits.maxTextCharacters) && LineID.trimmedLine(text) == text
    }

    /// The texts the decision stores.
    var storedTexts: [String] { [written, text] + [proposal].compactMap { $0 } }
}

extension TextDecision? {
    /// Whether both are the same decision, or none, on whatever line.
    func isSame(as other: TextDecision?) -> Bool { self?.moved(to: 0) == other?.moved(to: 0) }
}

/// What the person answers about one of their texts.
public enum TextAnswer: Hashable, Sendable {
    case use(proposal: String)
    /// The person's `words` in place of the proposal.
    case edit(proposal: String, words: String)
    /// The text as the person wrote it.
    case keep(proposal: String)
    /// The text ends where the person meant it to.
    case leaveAsItIs
    /// The person's `words`, with the end that was missing. The text is a new one of theirs, with no decision on it.
    case complete(words: String)
}

/// Why an answer was refused. The CV is left as it was.
public enum TextAnswerError: Error, Equatable, Sendable {
    /// The CV has another text there now.
    case textChanged
    /// The person's words are blank.
    case emptyText
    /// The answer, or the CV with it, would be over a size limit (`CVLimits`), and could not be saved.
    case noRoom
}

// MARK: - A text

/// One line of the person's own, without the mark of a list before it, unless the person typed it as a part of the text
/// they decided on.
public struct OwnText: Hashable, Sendable {
    public let place: ValuePlace
    /// Its line in the text of `place`.
    public let line: Int
    public let text: String
    public let decision: TextDecision?
    /// Whether it seems cut off and the person has decided nothing on it.
    public let seemsCutOff: Bool

    /// Whether a correction can be proposed: nothing was decided on one, and the text ends, or the person said it does.
    public var waitsForACorrection: Bool { decision.map { $0.kind == .endMeant } ?? !seemsCutOff }
}

extension CV {
    /// The texts the person wrote in the summary and in the descriptions, in the order of the CV.
    ///
    /// - A line they ticked and left as it was is not theirs, nor is a value from an import or a composed profile while
    ///   its mark says so. A line that still holds a ticked line as a sentence, as an edited profile does, is left out.
    /// - A text broken over two lines is no text to correct, and is not cut off: the second goes on in lower case.
    /// - Parameter isCutOff: Whether a text seems cut off.
    public func ownTexts(isCutOff: (String) -> Bool) -> [OwnText] {
        ownTextPlaces.filter { place in
            switch draft?.origins[place] {
            case nil, .answered, .corrected: true
            case .imported, .trade, .composed: false
            }
        }.flatMap { place -> [OwnText] in
            let lines = TextLines.lines(of: place.text(in: personal, sections) ?? "")
            func goesOn(_ index: Int) -> Bool {
                guard lines.indices.contains(index), lines.indices.contains(index + 1),
                      LineID.trimmedLine(lines[index + 1]).first?.isLowercase == true else { return false }
                return isCutOff(TextLines.ownText(of: lines[index]))
            }
            return ownLines(at: place).compactMap { line in
                guard line.decision != nil || !goesOn(line.index) && !goesOn(line.index - 1) else { return nil }
                return OwnText(place: place, line: line.index, text: line.text, decision: line.decision,
                               seemsCutOff: line.decision == nil && isCutOff(line.text))
            }
        }
    }

    /// `text` as the CV has it now, on the line where an edit of the others moved it: the one rule of whether a text is
    /// still there, by which a screen shows it and an answer to it is taken (`answer(_:to:isCutOff:)`). Nil when the
    /// text or its decision is another, when it goes on in the next line now, or when it is not where it was and more
    /// than one could be it.
    /// - Parameter isCutOff: Whether a text seems cut off, as in `ownTexts(isCutOff:)`.
    public func current(_ text: OwnText, isCutOff: (String) -> Bool) -> OwnText? {
        guard let line = line(of: text) else { return nil }
        return ownTexts(isCutOff: isCutOff).first { $0.place == text.place && $0.line == line.index }
    }

    /// Whether the person said that `text`, one of the summary, ends where they meant it to. The mark at the start of
    /// its line can be in `text` alone, or in the decision alone.
    func isEndMeant(ofSummaryText text: String) -> Bool {
        draft?.decisions.contains {
            $0.place == .personal(.summary) && $0.isEndMeant
                && (TextLines.isRead(text, on: $0.text) || TextLines.isRead($0.text, on: text))
        } ?? false
    }

    private var ownTextPlaces: [ValuePlace] {
        [.personal(.summary)] + sections.experiences.compactMap { $0.id.map { .entry(.experienceDescription, $0) } }
            + sections.education.compactMap { $0.id.map { .entry(.educationDescription, $0) } }
            + sections.certifications.compactMap { $0.id.map { .entry(.certificationDescription, $0) } }
    }

    fileprivate func ownLines(at place: ValuePlace) -> [OwnLine] {
        OwnLine.lines(at: place, personal, sections, records: draft?.records ?? [], decisions: draft?.decisions ?? [])
    }

    // MARK: Answering

    /// Puts the person's answer about `text` in the CV, with its decision in place of the one before. A corrected text
    /// marks its value (`ValueOrigin.corrected`).
    /// - Parameter isCutOff: Whether a text seems cut off, as in the `ownTexts(isCutOff:)` that gave `text`.
    /// - Returns: What takes the answer back, or nil when the CV is as it was.
    @discardableResult
    public mutating func answer(
        _ answer: TextAnswer, to text: OwnText, isCutOff: (String) -> Bool
    ) throws(TextAnswerError) -> AnswerChange? {
        guard current(text, isCutOff: isCutOff) != nil, let line = line(of: text) else { throw .textChanged }
        let before = line.decision, written = before?.written ?? text.text
        let isEndMeant = before?.isEndMeant ?? false
        let raw = TextLines.lines(of: text.place.text(in: personal, sections) ?? "")[line.index]
        func typed(_ words: String, over shown: String...) -> String {
            TextLines.typed(words, over: [text.text] + shown, onLine: raw)
        }
        let words: String, proposal: String?
        switch answer {
        case .use(let proposed): (words, proposal) = (LineID.trimmedLine(proposed), LineID.trimmedLine(proposed))
        case .edit(let proposed, let edited):
            (words, proposal) = (typed(edited, over: proposed), LineID.trimmedLine(proposed))
        case .keep(let proposed): (words, proposal) = (written, LineID.trimmedLine(proposed))
        case .leaveAsItIs: (words, proposal) = (text.text, before?.proposal)
        case .complete(let completed): (words, proposal) = (typed(completed), nil)
        }
        // The mark of a list alone is no text
        guard !TextLines.withoutListMark(words).isEmpty else { throw .emptyText }
        guard CVLimits.fits(words) else { throw .noRoom }
        var decision: TextDecision?
        if case .complete = answer {
            // A text left as it was is not completed
            guard words != text.text else { return nil }
        } else {
            decision = TextDecision(place: text.place, line: line.index, written: written, proposal: proposal,
                                    text: words, isEndMeant: isEndMeant || answer == .leaveAsItIs)
            guard let decision else { throw .textChanged }
            guard decision != before else { return nil }
        }
        let answered = TextLines.line(raw, with: words, insteadOf: text.text)
        let textAfter = decision?.text ?? TextLines.ownText(of: answered)
        let hasTwin = ownLines(at: text.place).contains {
            $0.index != line.index && $0.text == textAfter && $0.decision.isSame(as: decision)
        }
        let change = AnswerChange(
            place: text.place, line: line.index, before: text.text, after: words, decisionBefore: before,
            decision: decision, position: before.flatMap { draft?.decisions.firstIndex(of: $0) }, hasTwin: hasTwin,
            value: text.place.text(in: personal, sections) ?? "", origin: draft?.origins[text.place])
        var changed = self
        changed.put(answered, at: line.index, of: text.place, decision: decision, at: nil, insteadOf: before)
        guard change.isHeld(by: changed) else { throw .textChanged }
        guard changed.saveCheck() == .ok || saveCheck() != .ok else { throw .noRoom }
        self = changed
        return change
    }

    /// Takes an answer back: the text and its decision are as they were before it, and so is the mark of its value when
    /// nothing else changed there.
    /// - Returns: Whether it did; not when the text or its decision changed since, or when another line could be the
    ///   one answered, and then the CV is left as it is.
    @discardableResult
    public mutating func undo(_ change: AnswerChange) -> Bool {
        guard let line = change.line(in: self) else { return false }
        // With no decision on it, a ticked line with the same text can stand for this one (`OwnLine.lines`): the one
        // that was answered goes back
        let lines = TextLines.lines(of: change.place.text(in: personal, sections) ?? "")
        let isWhereItWas = line.decision == nil && lines.indices.contains(change.line)
            && TextLines.ownText(of: lines[change.line]) == change.textAfter
        let index = isWhereItWas ? change.line : line.index
        // A line as the answer left it goes back whole, with the mark it had. One whose mark the person changed since
        // keeps that mark, unless they had typed the first one with the words: then it is another text
        let isAsLeft = lines[index] == change.lineAfter
        guard isAsLeft || change.textAfter == change.after else { return false }
        let answered = isAsLeft ? change.lineBefore
            : TextLines.line(lines[index], with: change.before, insteadOf: change.textAfter)
        put(answered, at: index, of: change.place, decision: change.decisionBefore?.moved(to: index),
            at: change.position, insteadOf: line.decision)
        guard change.place.text(in: personal, sections) == change.value else { return true }
        let block = (draft ?? DraftBlock(origins: [:], notPlaced: [])).marking(change.place, as: change.origin)
        draft = block.isEmpty ? nil : block
        return true
    }

    /// The line of `text` now; nil when none has it, or when it is not where it was and more than one could be it.
    private func line(of text: OwnText) -> OwnLine? {
        let same = ownLines(at: text.place).filter { $0.text == text.text && $0.decision.isSame(as: text.decision) }
        return same.first { $0.index == text.line } ?? (same.count == 1 ? same[0] : nil)
    }

    /// Writes `line` as line `index` at `place`, through the setters, with `decision` at `position` of the decisions,
    /// the last by default, in place of `old`.
    private mutating func put(_ line: String, at index: Int, of place: ValuePlace, decision: TextDecision?,
                              at position: Int?, insteadOf old: TextDecision?) {
        var decisions = draft?.decisions ?? []
        if let old, let found = decisions.firstIndex(of: old) { decisions.remove(at: found) }
        if let decision { decisions.insert(decision, at: min(position ?? decisions.count, decisions.count)) }
        let text = place.text(in: personal, sections) ?? ""
        var lines = TextLines.lines(of: text)
        lines[index] = line
        let changed = lines.joined(separator: "\n")
        if changed != text { setText(changed, at: place) }
        var block = (draft ?? DraftBlock(origins: [:], notPlaced: [])).changing(decisions: decisions)
        if changed != text, decisions.contains(where: { $0.place == place && $0.text != $0.written }) {
            block = block.marking(place, as: .corrected)
        }
        draft = block.isEmpty ? nil : block
    }

    private mutating func setText(_ text: String, at place: ValuePlace) {
        var details = personal, changed = sections
        switch place {
        case .personal(.summary):
            details.summary = text
            return setPersonalDetails(details)
        case .entry(.experienceDescription, let id):
            guard let index = changed.experiences.firstIndex(where: { $0.id == id }) else { return }
            changed.experiences[index].description = text
        case .entry(.educationDescription, let id):
            guard let index = changed.education.firstIndex(where: { $0.id == id }) else { return }
            changed.education[index].description = text
        case .entry(.certificationDescription, let id):
            guard let index = changed.certifications.firstIndex(where: { $0.id == id }) else { return }
            changed.certifications[index].description = text
        case .personal, .entry, .interest: return
        }
        setSections(changed)
    }
}

/// One answer about a text, with what takes it back.
public struct AnswerChange: Hashable, Sendable {
    public let place: ValuePlace
    /// The line of the text when it was answered.
    public let line: Int
    /// The text before the answer, and after it, with all that the person typed.
    public let before: String, after: String
    let decisionBefore: TextDecision?
    /// The text as the person wrote it, before any decision.
    public var written: String { decisionBefore?.written ?? before }
    /// The decision the answer made; nil when the person completed the text.
    public let decision: TextDecision?
    /// The place of `decisionBefore` among the decisions.
    let position: Int?
    /// Whether another line read the same as this one after the answer, with the same decision or none.
    let hasTwin: Bool
    /// The whole value before, and its mark.
    let value: String, origin: ValueOrigin?

    /// The whole line before the answer, and as the answer left it.
    fileprivate var lineBefore: String { TextLines.lines(of: value)[line] }
    fileprivate var lineAfter: String { TextLines.line(lineBefore, with: after, insteadOf: before) }
    /// The text that is read on the line after the answer. With no decision that holds it whole, a mark typed at the
    /// start of `after` is read as the mark of a list.
    fileprivate var textAfter: String { decision?.text ?? TextLines.ownText(of: lineAfter) }

    /// Whether the CV has the text as the answer left it, with the decision the answer made.
    public func isHeld(by cv: CV) -> Bool { line(in: cv) != nil }

    /// Whether `text` is what this answer left.
    public func leaves(_ text: OwnText) -> Bool {
        place == text.place && textAfter == text.text && decision.isSame(as: text.decision)
    }

    /// Whether this answer was given to what `earlier` left.
    public func follows(_ earlier: AnswerChange) -> Bool {
        place == earlier.place && before == earlier.textAfter && decisionBefore.isSame(as: earlier.decision)
    }

    /// The line this answer left. One of equal lines is it only where it was, while the text has as many lines as
    /// then: after another edit it could be any of them.
    fileprivate func line(in cv: CV) -> OwnLine? {
        let same = cv.ownLines(at: place).filter { $0.text == textAfter && $0.decision.isSame(as: decision) }
        guard hasTwin || same.count > 1 else { return same.first }
        let count = TextLines.lines(of: place.text(in: cv.personal, cv.sections) ?? "").count
        guard count == TextLines.lines(of: value).count else { return nil }
        return same.first { $0.index == line } ?? (same.count == 1 ? same[0] : nil)
    }
}

// MARK: - Reading the lines

/// A line of the person's own at a place, with the decision on it.
struct OwnLine {
    let index: Int
    let text: String
    let decision: TextDecision?

    /// The lines at `place` that are not blank and that no record of `records` holds, each with the decision made on
    /// it. Of equal lines the last with no decision are the ticked ones, as unticking takes out the last.
    static func lines(at place: ValuePlace, _ personal: PersonalDetails, _ sections: CVSections,
                      records: [ConfirmedLine], decisions: [TextDecision]) -> [OwnLine] {
        let all = TextLines.lines(of: place.text(in: personal, sections) ?? "")
        let decided = decisions.filter { decision in
            decision.place == place && all.indices.contains(decision.line)
                && TextLines.isRead(decision.text, on: all[decision.line])
        }
        let decidedLines = Set(decided.map(\.line))
        var ticked: Set<Int> = []
        for record in records where record.place.value == place {
            let same = all.indices.filter { all[$0] == record.text && !ticked.contains($0) }
            if let line = same.last(where: { !decidedLines.contains($0) }) ?? same.last {
                ticked.insert(line)
            } else {
                ticked.formUnion(all.indices.filter { TextLines.sentence(record.text, in: all[$0]) != nil })
            }
        }
        return all.indices.filter { !ticked.contains($0) }.compactMap { index in
            let decision = decided.first { $0.line == index }
            let text = decision?.text ?? TextLines.ownText(of: all[index])
            return text.isEmpty ? nil : OwnLine(index: index, text: text, decision: decision)
        }
    }
}

/// Where the lines of a text go when it changes, for the decisions on them. A line that could have gone to two places,
/// or whose place another line could have taken, has none: its decision would be on a line it was not made on.
private struct MovedLines {
    /// The lines without their marks, by which they are compared.
    private let old: [String], new: [String]
    private let oldLines: [String], newLines: [String]
    /// The person's own lines of the old text.
    private let own: [Int: OwnLine]
    /// How many lines are the same at the start and at the end.
    private let start: Int, end: Int

    init(from old: String, _ own: [OwnLine], to new: String) {
        oldLines = TextLines.lines(of: old)
        newLines = TextLines.lines(of: new)
        self.old = oldLines.map(TextLines.ownText)
        self.new = newLines.map(TextLines.ownText)
        self.own = Dictionary(uniqueKeysWithValues: own.map { ($0.index, $0) })
        start = zip(self.old, self.new).prefix { $0 == $1 }.count
        end = zip(self.old.reversed(), self.new.reversed()).prefix { $0 == $1 }.count
    }

    /// The line `decision` is on in the new text; nil when its text is gone, or could be on more than one.
    func line(of decision: TextDecision) -> Int? {
        let line = decision.line
        guard old.indices.contains(line), TextLines.isRead(decision.text, on: oldLines[line]) else { return nil }
        if old.count == new.count, TextLines.isRead(decision.text, on: newLines[line]) { return line }
        guard let place = place(ofLine: line, with: decision),
              TextLines.isRead(decision.text, on: newLines[place]) else { return nil }
        return place
    }

    private func place(ofLine line: Int, with decision: TextDecision) -> Int? {
        let text = old[line], shift = new.count - old.count
        if let only = Self.only(text, in: old[...], new[...]) { return only }
        let places = Set([line < start ? line : nil, line >= old.count - end ? line + shift : nil].compactMap { $0 })
        guard let place = places.first else {
            // In the part that changed
            guard start + end <= min(old.count, new.count) else { return nil }
            return Self.only(text, in: old[start..<(old.count - end)], new[start..<(new.count - end)])
        }
        let origins = [place < start ? place : nil, place >= new.count - end ? place - shift : nil].compactMap { $0 }
        // A ticked line is no rival: while its record stays, it is the one that keeps the place (`OwnLine.lines`)
        let isAlone = origins.compactMap { own[$0] }.allSatisfy { $0.decision.isSame(as: decision) }
        return places.count == 1 && isAlone ? place : nil
    }

    /// Where `text` is in `new`, when it is there once and was once in `old`.
    private static func only(_ text: String, in old: ArraySlice<String>, _ new: ArraySlice<String>) -> Int? {
        guard old.count(where: { $0 == text }) == 1, new.count(where: { $0 == text }) == 1 else { return nil }
        return new.firstIndex(of: text)
    }
}

extension CV {
    /// Whether the draft has what the corrections of the person's texts leave: a decision, or the mark of a corrected
    /// value, which stays when the person then changes the decided line and leaves the rest.
    package var draftHoldsDecisions: Bool {
        guard let draft else { return false }
        return !draft.decisions.isEmpty || draft.origins.values.contains(.corrected)
    }
}

extension DraftBlock {
    /// The decisions when the content changes from `old` and `oldSections` to `personal` and `sections`, each where its
    /// line went, and without those whose line is gone or could be another.
    func followedDecisions(to personal: PersonalDetails, _ sections: CVSections, from old: PersonalDetails,
                           _ oldSections: CVSections) -> [TextDecision] {
        guard !decisions.isEmpty else { return [] }
        let moved = Dictionary(uniqueKeysWithValues: Set(decisions.map(\.place)).map { place in
            let own = OwnLine.lines(at: place, old, oldSections, records: records, decisions: decisions)
            return (place, MovedLines(from: place.text(in: old, oldSections) ?? "", own,
                                      to: place.text(in: personal, sections) ?? ""))
        })
        return decisions.compactMap { decision in
            moved[decision.place]?.line(of: decision).map(decision.moved(to:))
        }
    }

    /// The decisions whose text the content has, each on its line, and one alone on each line.
    func heldDecisions(by personal: PersonalDetails, _ sections: CVSections) -> [TextDecision] {
        guard !decisions.isEmpty else { return [] }
        var held = Set(decisions.map(\.place)).flatMap { place in
            OwnLine.lines(at: place, personal, sections, records: records, decisions: decisions)
        }.compactMap(\.decision)
        return decisions.filter { decision in
            guard let index = held.firstIndex(of: decision) else { return false }
            held.remove(at: index)
            return true
        }
    }
}

extension ProposalPlace {
    /// The value a line at this place is part of; nil for a skill.
    fileprivate var value: ValuePlace? {
        switch self {
        case .summary: .personal(.summary)
        case .experience(let id): .entry(.experienceDescription, id)
        case .skills: nil
        }
    }
}

extension ValuePlace {
    /// Whether the value is a text the person writes in sentences: never a name, a place, a date or a contact.
    package var holdsOwnTexts: Bool {
        switch self {
        case .personal(.summary), .entry(.experienceDescription, _), .entry(.educationDescription, _),
             .entry(.certificationDescription, _): true
        case .personal, .entry, .interest: false
        }
    }

    /// The text of such a value; nil for another value, or when its entry is gone.
    fileprivate func text(in personal: PersonalDetails, _ sections: CVSections) -> String? {
        switch self {
        case .personal(.summary): personal.summary
        case .entry(let field, let id) where holdsOwnTexts: field.value(in: sections, id: id) as? String
        case .personal, .entry, .interest: nil
        }
    }
}

extension TextLines {
    /// The text of `line` without the mark of a list and the white space around it.
    fileprivate static func ownText(of line: String) -> String { withoutListMark(LineID.trimmedLine(line)) }

    /// Whether `text` is the text of `line`, without its mark or, as a person can have typed it, with it.
    fileprivate static func isRead(_ text: String, on line: String) -> Bool {
        LineID.trimmedLine(line) == text || ownText(of: line) == text
    }

    /// `line` with `words` in place of its `text`; the mark of a list before it and the space around stay.
    fileprivate static func line(_ line: String, with words: String, insteadOf text: String) -> String {
        let space = line.reversed().prefix(while: \.isWhitespace).count
        let end = line.index(line.endIndex, offsetBy: -space)
        guard line[..<end].hasSuffix(text) else { return line }
        return line[..<end].dropLast(text.count) + words + line[end...]
    }

    /// What the person typed for `line`, all of it. Only the line's own mark, typed again, is left out, as the line
    /// keeps it: not when one of the `shown` texts starts with that mark, which is then part of the text.
    /// - Parameter shown: The text of the line, then the proposal the person changed.
    fileprivate static func typed(_ words: String, over shown: [String], onLine line: String) -> String {
        let words = LineID.trimmedLine(words), line = LineID.trimmedLine(line)
        guard let mark = listMark(of: line), shown.first != line, listMark(of: words) == mark,
              !shown.contains(where: { listMark(of: $0) == mark }) else { return words }
        return withoutListMark(words)
    }
}
