/// The texts of a CV that the person wrote, one line each, and what they decided on them (ADR 0047, #993): a correction
/// of the spelling and grammar is a proposal, and a sentence that seems cut off waits for its end. Nothing here changes
/// a text by itself: only `CV.answer(_:to:)` does, and the text as written stays in the decision (`TextDecision`).

// MARK: - A decision

/// What the person decided on one of their texts. It holds while the CV has `text` at `place`: once the person changes
/// that text, the decision goes (`DraftBlock.held(by:_:from:)`).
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

    /// Nil for a place that holds no text of the person's, a text that is not one line, a proposal that changes
    /// nothing, or a decision on nothing.
    package init?(place: ValuePlace, written: String, proposal: String?, text: String, isEndMeant: Bool) {
        guard place.holdsOwnTexts, [written, proposal ?? written, text].allSatisfy(Self.isText),
              proposal != written, proposal != nil || isEndMeant && text == written else { return nil }
        self.place = place; self.written = written; self.proposal = proposal; self.text = text
        self.isEndMeant = isEndMeant
    }

    private static func isText(_ text: String) -> Bool {
        LineID.isLine(text, upTo: CVLimits.maxTextCharacters) && LineID.trimmedLine(text) == text
    }

    /// The texts the decision stores.
    var storedTexts: [String] { [written, text] + [proposal].compactMap { $0 } }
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
    /// With the answer the CV would be over a size limit (`CVLimits`), and could not be saved.
    case noRoom
}

// MARK: - A text

/// One line of the person's own, without the mark of a list before it.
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

    /// Whether the person said that `text`, one of the summary, ends where they meant it to.
    func isEndMeant(ofSummaryText text: String) -> Bool {
        draft?.decisions.contains { $0.place == .personal(.summary) && $0.text == text && $0.isEndMeant } ?? false
    }

    private var ownTextPlaces: [ValuePlace] {
        [.personal(.summary)] + sections.experiences.compactMap { $0.id.map { .entry(.experienceDescription, $0) } }
            + sections.education.compactMap { $0.id.map { .entry(.educationDescription, $0) } }
            + sections.certifications.compactMap { $0.id.map { .entry(.certificationDescription, $0) } }
    }

    private func ownLines(at place: ValuePlace) -> [OwnLine] {
        OwnLine.lines(at: place, personal, sections, records: draft?.records ?? [], decisions: draft?.decisions ?? [])
    }

    // MARK: Answering

    /// Puts the person's answer about `text` in the CV, with its decision in place of the one before. A corrected text
    /// marks its value (`ValueOrigin.corrected`).
    /// - Returns: What takes the answer back, or nil when the CV is as it was.
    @discardableResult
    public mutating func answer(_ answer: TextAnswer, to text: OwnText) throws(TextAnswerError) -> AnswerChange? {
        guard let line = line(of: text) else { throw .textChanged }
        let before = text.decision, written = before?.written ?? text.text
        let isEndMeant = before?.isEndMeant ?? false
        let words: String, proposal: String?
        switch answer {
        case .use(let proposed): (words, proposal) = (LineID.trimmedLine(proposed), LineID.trimmedLine(proposed))
        case .edit(let proposed, let edited):
            (words, proposal) = (TextLines.ownText(of: edited), LineID.trimmedLine(proposed))
        case .keep(let proposed): (words, proposal) = (written, LineID.trimmedLine(proposed))
        case .leaveAsItIs: (words, proposal) = (text.text, before?.proposal)
        case .complete(let completed): (words, proposal) = (TextLines.ownText(of: completed), nil)
        }
        guard !words.isEmpty else { throw .emptyText }
        var decision: TextDecision?
        if case .complete = answer {
            // A text left as it was is not completed
            guard words != text.text else { return nil }
        } else {
            decision = TextDecision(place: text.place, written: written, proposal: proposal, text: words,
                                    isEndMeant: isEndMeant || answer == .leaveAsItIs)
            guard let decision else { throw .textChanged }
            guard decision != before else { return nil }
        }
        let change = AnswerChange(
            place: text.place, line: line.index, before: text.text, after: words, decisionBefore: before,
            decision: decision, position: before.flatMap { draft?.decisions.firstIndex(of: $0) },
            value: text.place.text(in: personal, sections) ?? "", origin: draft?.origins[text.place])
        var changed = self
        changed.put(words, at: line.index, of: text.place, decision: decision, at: nil, insteadOf: before)
        guard change.isHeld(by: changed) else { throw .textChanged }
        guard changed.saveCheck() == .ok || saveCheck() != .ok else { throw .noRoom }
        self = changed
        return change
    }

    /// Takes an answer back: the text and its decision are as they were before it, and so is the mark of its value when
    /// nothing else changed there.
    /// - Returns: Whether it did; not when the text or its decision changed since, and then the CV is left as it is.
    @discardableResult
    public mutating func undo(_ change: AnswerChange) -> Bool {
        guard let line = change.line(in: ownLines(at: change.place)) else { return false }
        // A ticked line with the same text can stand for this one (`OwnLine.lines`): the one that was answered goes
        // back
        let lines = TextLines.lines(of: change.place.text(in: personal, sections) ?? "")
        let isWhereItWas = lines.indices.contains(change.line)
            && TextLines.ownText(of: lines[change.line]) == change.after
        put(change.before, at: isWhereItWas ? change.line : line.index, of: change.place,
            decision: change.decisionBefore, at: change.position, insteadOf: change.decision)
        guard change.place.text(in: personal, sections) == change.value else { return true }
        let block = (draft ?? DraftBlock(origins: [:], notPlaced: [])).marking(change.place, as: change.origin)
        draft = block.isEmpty ? nil : block
        return true
    }

    private func line(of text: OwnText) -> OwnLine? {
        let same = ownLines(at: text.place).filter { $0.text == text.text && $0.decision == text.decision }
        return same.first { $0.index == text.line } ?? same.first
    }

    /// Writes `words` as the text of line `index` at `place`, through the setters, with `decision` at `position` of the
    /// decisions, the last by default, in place of `old`.
    private mutating func put(_ words: String, at index: Int, of place: ValuePlace, decision: TextDecision?,
                              at position: Int?, insteadOf old: TextDecision?) {
        var decisions = draft?.decisions ?? []
        if let old, let found = decisions.firstIndex(of: old) { decisions.remove(at: found) }
        if let decision { decisions.insert(decision, at: min(position ?? decisions.count, decisions.count)) }
        let text = place.text(in: personal, sections) ?? ""
        let changed = TextLines.replacingOwnText(ofLine: index, with: words, in: text)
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
    /// The text before the answer, and after it.
    public let before: String, after: String
    let decisionBefore: TextDecision?
    /// The text as the person wrote it, before any decision.
    public var written: String { decisionBefore?.written ?? before }
    /// The decision the answer made; nil when the person completed the text.
    public let decision: TextDecision?
    /// The place of `decisionBefore` among the decisions.
    let position: Int?
    /// The whole value before, and its mark.
    let value: String, origin: ValueOrigin?

    /// Whether the CV has the text as the answer left it, with the decision the answer made.
    public func isHeld(by cv: CV) -> Bool {
        line(in: OwnLine.lines(at: place, cv.personal, cv.sections, records: cv.draft?.records ?? [],
                               decisions: cv.draft?.decisions ?? [])) != nil
    }

    /// Whether `text` is what this answer left.
    public func leaves(_ text: OwnText) -> Bool {
        place == text.place && after == text.text && decision == text.decision
    }

    /// Whether this answer was given to what `earlier` left.
    public func follows(_ earlier: AnswerChange) -> Bool {
        place == earlier.place && before == earlier.after && decisionBefore == earlier.decision
    }

    fileprivate func line(in lines: [OwnLine]) -> OwnLine? {
        let same = lines.filter { $0.text == after && $0.decision == decision }
        return same.first { $0.index == line } ?? same.first
    }
}

// MARK: - Reading the lines

/// A line of the person's own at a place, with the decision on it.
struct OwnLine {
    let index: Int
    let text: String
    let decision: TextDecision?

    /// The lines at `place` that are not blank and that no record of `records` holds. Of equal lines the last are the
    /// ticked ones, as unticking takes out the last, and the first are those with a decision.
    static func lines(at place: ValuePlace, _ personal: PersonalDetails, _ sections: CVSections,
                      records: [ConfirmedLine], decisions: [TextDecision]) -> [OwnLine] {
        let all = TextLines.lines(of: place.text(in: personal, sections) ?? "")
        var ticked: Set<Int> = []
        for record in records where record.place.value == place {
            if let line = all.indices.last(where: { all[$0] == record.text && !ticked.contains($0) }) {
                ticked.insert(line)
            } else {
                ticked.formUnion(all.indices.filter { TextLines.sentence(record.text, in: all[$0]) != nil })
            }
        }
        var waiting = decisions.filter { $0.place == place }
        return all.indices.filter { !ticked.contains($0) }.compactMap { index in
            let text = TextLines.ownText(of: all[index])
            guard !text.isEmpty else { return nil }
            let decision = waiting.firstIndex { $0.text == text }.map { waiting.remove(at: $0) }
            return OwnLine(index: index, text: text, decision: decision)
        }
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
    /// The decisions whose text the content still has, each on a line of its own.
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

    /// `text` with `words` in place of the own text of its line `index`; the mark of a list and the space around stay.
    fileprivate static func replacingOwnText(ofLine index: Int, with words: String, in text: String) -> String {
        var lines = lines(of: text)
        guard let range = lines[index].ranges(of: ownText(of: lines[index])).last else { return text }
        lines[index].replaceSubrange(range, with: words)
        return lines.joined(separator: "\n")
    }
}
