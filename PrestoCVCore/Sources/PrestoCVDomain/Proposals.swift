/// The coach's proposed lines and the records of the lines the person confirmed (ADR 0036, #871): a line of a trade's CV
/// waits beside the content as a proposal, and enters the content only when the person confirms it. A confirmed line
/// leaves the proposals for the records, which keep it while that exact line is still in the content, and then for the
/// handled lines, which the coach never proposes again; nothing else of a proposal is ever content, so nothing of it is
/// printed. The rules are here, not in a view model (R5).

// MARK: - Where a line comes from

/// The id of a line in a trade's CV, unique in its form; it means nothing outside that form.
public struct LineID: Hashable, Sendable {
    /// The longest id or source, in characters.
    public static let maxCharacters = 256

    public let value: String

    /// Nil for a value that is blank, longer than `maxCharacters`, or not one line as the text rule leaves it.
    public init?(_ value: String) {
        guard Self.isShortLine(value) else { return nil }
        self.value = value
    }

    /// A short value of a line: an id, a source, a slot's token or noun. One line, as the text rule leaves it, not blank,
    /// at most `maxCharacters`.
    static func isShortLine(_ value: String) -> Bool { isLine(value, upTo: maxCharacters) }

    /// One line, as the text rule leaves it, not blank, at most `limit` characters.
    static func isLine(_ value: String, upTo limit: Int) -> Bool {
        !value.allSatisfy(\.isWhitespace) && value.count <= limit && TextRules.singleLine(value) == value
    }

    /// What the person typed as one line, as the text rule leaves it, without the white space around it.
    static func trimmedLine(_ text: String) -> String {
        let line = TextRules.singleLine(text)
        return String(line.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
    }
}

/// A line of a trade's CV with its source as the form states it: an ESCO or O*NET address, a ROME code, or a note on who
/// wrote the line. A confirmed line keeps both (ADR 0036).
public struct TradeLine: Hashable, Sendable {
    public let id: LineID
    public let source: String

    /// Nil for a source that is blank, too long, or not one line (`LineID`).
    public init?(id: LineID, source: String) {
        guard LineID.isShortLine(source) else { return nil }
        self.id = id; self.source = source
    }
}

/// The SHA-256 of the trade's form a line came from, as 64 lowercase hexadecimal digits: the form's identity once forms
/// are named by their hash (the proposed ADR 0046, section 7), so a withdrawn form can be noted on the CVs it filled.
public struct FormHash: Hashable, Sendable {
    public let hex: String

    public init?(_ hex: String) {
        guard hex.count == 64, hex.allSatisfy({ "0123456789abcdef".contains($0) }) else { return nil }
        self.hex = hex
    }
}

// MARK: - A proposed line

/// A slot of a line, which a gap or an answer fills: its token (`employer`, `years`), and for a number the nouns that
/// follow it, one after the number one and the other after any other number. The token is the slot's kind; a gap
/// stores it and never prints.
public enum LineSlot: Hashable, Sendable {
    case plain(String)
    case counted(String, one: String, other: String)

    public var token: String {
        switch self {
        case .plain(let token), .counted(let token, _, _): token
        }
    }

    /// An answer as the slot prints it: as given, or followed by the noun of its number. The twin of the filler's rule
    /// for a number slot (`TradeCVs`), which the domain cannot import (R1).
    func printed(_ answer: String) -> String {
        switch self {
        case .plain: return answer
        case .counted(_, let one, let other):
            let trimmed = answer.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed()
            return answer + " " + (Int(String(trimmed)) == 1 ? one : other)
        }
    }

    var isValid: Bool { storedTexts.allSatisfy(LineID.isShortLine) }

    /// The texts the slot stores: its token, and the nouns of a number.
    var storedTexts: [String] {
        switch self {
        case .plain(let token): [token]
        case .counted(let token, let one, let other): [token, one, other]
        }
    }
}

/// A piece of a proposed line: words, an answer of the person in a slot, or a gap that waits for one.
public enum ProposalPiece: Hashable, Sendable {
    case text(String)
    case answer(LineSlot, String)
    case gap(LineSlot)

    /// What the piece prints; nil for a gap, which never prints.
    public var printed: String? {
        switch self {
        case .text(let words): words
        case .answer(let slot, let value): slot.printed(value)
        case .gap: nil
        }
    }

    var slot: LineSlot? {
        switch self {
        case .text: nil
        case .answer(let slot, _), .gap(let slot): slot
        }
    }

    /// Words are one line as the text rule leaves it, never empty; an answer the same, never blank, and no longer than
    /// any text of the CV; a slot has a token.
    var isValid: Bool {
        switch self {
        case .text(let words): !words.isEmpty && TextRules.singleLine(words) == words
        case .answer(let slot, let value): slot.isValid && LineID.isLine(value, upTo: CVLimits.maxTextCharacters)
        case .gap(let slot): slot.isValid
        }
    }

    /// Whether the piece puts something visible in the line: a slot, or words that are not only white space.
    var printsSomething: Bool {
        if case .text(let words) = self { !words.allSatisfy(\.isWhitespace) } else { true }
    }

    /// The texts the piece stores: its words, or its slot's and the answer in it.
    var storedTexts: [String] {
        switch self {
        case .text(let words): [words]
        case .answer(let slot, let value): slot.storedTexts + [value]
        case .gap(let slot): slot.storedTexts
        }
    }
}

/// Where a line goes once confirmed: a sentence of the summary, a line of a job's description, or a skill.
public enum ProposalPlace: Hashable, Sendable {
    case summary
    /// The description of the experience with this id: the line follows the job through every edit (ADR 0045).
    case experience(EntryID)
    case skills
}

/// What the line under a proposal says of it: it holds the person's answers, or it is typical of the trade. The coach
/// chooses it when it proposes the line.
public enum ProposalLabel: Hashable, Sendable {
    case fromAnswers, typicalOfTheTrade
}

/// A proposal waits (`open`) or the person removed it, and it stays so that the line is never proposed again for this CV
/// (`removed`); a removed one can be restored.
public enum ProposalState: Hashable, Sendable {
    case open, removed
}

/// A line of a trade's CV proposed for this CV. Its pieces are the line's words, the person's answers and the gaps that
/// wait for one; it prints only once confirmed, and only with every gap answered (ADR 0036: a placeholder is never
/// content).
public struct LineProposal: Hashable, Sendable {
    public let line: TradeLine
    public let form: FormHash
    public let place: ProposalPlace
    public private(set) var pieces: [ProposalPiece]
    public let label: ProposalLabel
    public private(set) var state: ProposalState

    /// Nil when a piece is not valid (`ProposalPiece`), or when the line would print nothing.
    public init?(line: TradeLine, form: FormHash, place: ProposalPlace, pieces: [ProposalPiece], label: ProposalLabel,
                 state: ProposalState = .open) {
        guard !pieces.isEmpty, pieces.allSatisfy(\.isValid), pieces.contains(where: \.printsSomething) else { return nil }
        self.line = line; self.form = form; self.place = place; self.pieces = pieces; self.label = label; self.state = state
    }

    /// Whether a gap waits for an answer: then the line cannot be confirmed.
    public var hasEmptyGap: Bool { pieces.contains { $0.printed == nil } }

    /// The texts the proposal stores: its line's id and source, its form's hash, and the texts of its pieces.
    var storedTexts: [String] { [line.id.value, line.source, form.hex] + pieces.flatMap(\.storedTexts) }

    /// The line as it prints, its words and answers in order; nil while a gap waits for an answer.
    public var text: String? {
        var text = ""
        for piece in pieces {
            guard let printed = piece.printed else { return nil }
            text += printed
        }
        return text
    }

    /// The proposal with `answer` in every slot named `token`, or with a gap there when the answer is blank, or is zero
    /// in a slot that counts: no line says "0 years of experience". The answer
    /// is one line, without the white space around it, within the limits of one text in bytes and in characters.
    func answering(_ token: String, with answer: String) throws(ProposalError) -> LineProposal {
        guard pieces.contains(where: { $0.slot?.token == token }) else { throw .unknownSlot }
        let trimmed = LineID.trimmedLine(answer)
        guard CVLimits.fits(trimmed) else { throw .answerTooLong }
        var result = self
        result.pieces = pieces.map { piece in
            guard let slot = piece.slot, slot.token == token else { return piece }
            if case .counted = slot, Int(trimmed) == 0 { return .gap(slot) }
            return trimmed.isEmpty ? .gap(slot) : .answer(slot, trimmed)
        }
        return result
    }

    func with(_ state: ProposalState) -> LineProposal {
        var result = self
        result.state = state
        return result
    }
}

// MARK: - A confirmed line

/// The record of a line the person confirmed: the proposal as they confirmed it, every gap answered, and the text
/// written into the content. It is valid while that exact line is still at its place, and goes when it is not: an edit
/// of the line makes it the person's own (ADR 0036), and the line is handled. In a composed profile, and in what the
/// person makes of it, the line stands as a sentence (`CV.use(_:)`). Taking the confirmation back proposes the line
/// again.
public struct ConfirmedLine: Hashable, Sendable {
    public let proposal: LineProposal
    /// Exactly the text written: a line of the summary or of the job's description, or the name of a skill.
    public let text: String

    /// Nil while a gap of the proposal waits for an answer; the text is the one the line prints (`CV.confirm`).
    package init?(confirming proposal: LineProposal) {
        guard let text = proposal.text else { return nil }
        self.proposal = proposal.with(.open); self.text = text
    }

    /// A record as the store keeps it: nil while a gap of the proposal waits for an answer, or when `text` is not one
    /// line as the text rule leaves it, or blank. The text is what was written, never compared with what the line
    /// prints now: a later change of that rule (`LineSlot.printed`) leaves every stored record as it is. Only the
    /// store's reader makes one; whether the content holds the text is `CV.setDraft`'s check.
    package init?(proposal: LineProposal, written text: String) {
        guard !proposal.hasEmptyGap, LineID.isLine(text, upTo: CVLimits.maxTextCharacters) else { return nil }
        self.proposal = proposal.with(.open); self.text = text
    }

    public var line: TradeLine { proposal.line }
    public var form: FormHash { proposal.form }
    public var place: ProposalPlace { proposal.place }

    /// Whether the content still holds the line at its place, as a line or as a sentence of the summary.
    func isHeld(by personal: PersonalDetails, _ sections: CVSections) -> Bool {
        place.holds(text, personal, sections) || isOnlyASentence(of: personal, sections)
    }

    /// Whether the line stands in the summary as a sentence and not as a line of its own, as only a composed profile
    /// leaves it.
    func isOnlyASentence(of personal: PersonalDetails, _ sections: CVSections) -> Bool {
        place == .summary && !place.holds(text, personal, sections)
            && TextLines.sentence(text, in: personal.summary) != nil
    }

    /// Whether the content holds the line as confirm wrote it, with nothing of the person's: a skill they gave a level
    /// is theirs.
    func isUntouched(in personal: PersonalDetails, _ sections: CVSections) -> Bool {
        guard place == .skills else { return isHeld(by: personal, sections) }
        return sections.skills.contains { $0.isWritten(as: text) }
    }
}

private extension Skill {
    /// Whether this is the skill confirm wrote for `text`.
    func isWritten(as text: String) -> Bool { name == text && level == nil }
}

/// Why an operation on a proposed or confirmed line was refused. The CV is left as it was.
public enum ProposalError: Error, Equatable, Sendable {
    /// No proposal or record of the draft has this line.
    case unknownLine
    /// A gap of the line waits for an answer, so the line cannot be confirmed.
    case gapEmpty
    /// The person removed the proposal: it is restored first.
    case removed
    /// The line is confirmed: its confirmation is taken back first.
    case confirmed
    /// The line has no slot with this token.
    case unknownSlot
    /// The answer is longer than any text of the CV may be, in characters or in UTF-8 bytes (`CVLimits`).
    case answerTooLong
    /// The line's place is not in the CV; a CV never holds such a proposal (`CV.setDraft`, `CV.setSections`).
    case placeMissing
    /// The line, or the summary or description it would end, would be longer than any text of the CV may be, in
    /// characters or in UTF-8 bytes (`CVLimits`), so the CV could not be saved.
    case lineTooLong
    /// The words the person wrote in place of the line are blank.
    case emptyText
}

/// How many lines of the coach wait, and how the person answered the others: for the coach's card and the notice
/// before an export (ADR 0036: what is not confirmed is not printed, and the export does not wait for it).
public struct ProposalCounts: Hashable, Sendable {
    /// The proposals that wait for the person, those with a gap included.
    public let open: Int
    /// The open proposals with a gap that waits for an answer.
    public let waitingForAnswer: Int
    public let confirmed: Int
    public let removed: Int

    public init(open: Int, waitingForAnswer: Int, confirmed: Int, removed: Int) {
        self.open = open; self.waitingForAnswer = waitingForAnswer; self.confirmed = confirmed; self.removed = removed
    }

    public static let none = ProposalCounts(open: 0, waitingForAnswer: 0, confirmed: 0, removed: 0)
}

// MARK: - The draft's rules

extension DraftBlock {
    /// The counts of the coach's lines.
    public var openProposals: ProposalCounts {
        let open = proposals.filter { $0.state == .open }
        return ProposalCounts(open: open.count, waitingForAnswer: open.filter(\.hasEmptyGap).count, confirmed: records.count,
                              removed: proposals.count - open.count)
    }

    /// The record that confirming `id` writes; nil when the line is confirmed already, so a second confirm writes nothing.
    func record(confirming id: LineID) throws(ProposalError) -> ConfirmedLine? {
        if records.contains(where: { $0.line.id == id }) { return nil }
        guard let proposal = proposals.first(where: { $0.line.id == id }) else { throw .unknownLine }
        guard proposal.state == .open else { throw .removed }
        guard let record = ConfirmedLine(confirming: proposal) else { throw .gapEmpty }
        return record
    }

    /// The block with `record` among the records and its proposal no longer waiting.
    func confirming(_ record: ConfirmedLine) -> DraftBlock {
        changing(proposals: proposals.filter { $0.line.id != record.line.id }, records: records + [record])
    }

    /// The block with the line of `record` handled and its proposal no longer waiting: the content holds the line
    /// already, written by the person, so nothing is written or recorded.
    func handling(_ record: ConfirmedLine) -> DraftBlock {
        changing(proposals: proposals.filter { $0.line.id != record.line.id }, records: records,
                 handled: handled + [record.line.id])
    }

    /// The record that taking back `id` removes; nil when the line waits, so there is nothing to take back.
    func record(takingBack id: LineID) throws(ProposalError) -> ConfirmedLine? {
        if let record = records.first(where: { $0.line.id == id }) { return record }
        guard proposals.contains(where: { $0.line.id == id }) else { throw .unknownLine }
        return nil
    }

    /// The block without `record`, and its proposal open again, last. The line waits again, so it is not handled
    /// either: taking the line out of the content hands every record it held to the handled lines (`held(by:_:)`), this
    /// one among them, and only the others stay there.
    func takingBack(_ record: ConfirmedLine) -> DraftBlock {
        let id = record.line.id
        return changing(proposals: proposals + [record.proposal], records: records.filter { $0.line.id != id },
                        handled: handled.filter { $0 != id })
    }

    /// The block with `answer` in the slot `token` of the line `id` (a blank answer empties it again).
    func answering(_ token: String, ofLine id: LineID, with answer: String) throws(ProposalError) -> DraftBlock {
        let index = try waiting(id)
        guard proposals[index].state == .open else { throw .removed }
        var changed = proposals
        changed[index] = try proposals[index].answering(token, with: answer)
        return changing(proposals: changed, records: records)
    }

    /// The block with the proposal of `id` in `state`.
    func setting(_ state: ProposalState, ofLine id: LineID) throws(ProposalError) -> DraftBlock {
        let index = try waiting(id)
        var changed = proposals
        changed[index] = proposals[index].with(state)
        return changing(proposals: changed, records: records)
    }

    /// The position of the proposal of `id`, which waits: a confirmed line is taken back first.
    private func waiting(_ id: LineID) throws(ProposalError) -> Int {
        if records.contains(where: { $0.line.id == id }) { throw .confirmed }
        guard let index = proposals.firstIndex(where: { $0.line.id == id }) else { throw .unknownLine }
        return index
    }

    /// What the block keeps of the coach's lines when the content becomes `personal` and `sections`: a proposal while
    /// its entry is there, a record while its line is. A line edited (a skill given a level too) or deleted, alone or
    /// with its job, is the person's own: its record goes and its line is handled, so the coach never proposes it
    /// again. So is a line of the summary the person went on writing after, unless it was a sentence of a composed
    /// profile in `old`, the details before the change. A decision stays while its text does, on the line it went to
    /// from `old` and `oldSections` (`followedDecisions`). A block with nothing left is none.
    func held(by personal: PersonalDetails, _ sections: CVSections, from old: PersonalDetails,
              _ oldSections: CVSections) -> DraftBlock? {
        let gone = records.filter { record in
            !record.isUntouched(in: personal, sections)
                || record.isOnlyASentence(of: personal, sections) && !record.isOnlyASentence(of: old, sections)
        }.map(\.line.id)
        let block = changing(proposals: proposals.filter { $0.place.isInside(sections) },
                             records: records.filter { !gone.contains($0.line.id) }, handled: handled + gone)
        let followed = followedDecisions(to: personal, sections, from: old, oldSections)
        let held = block.changing(decisions: block.changing(decisions: followed).heldDecisions(by: personal, sections))
        return held.isEmpty ? nil : held
    }

    /// Refuses a block that names an entry the CV lacks, holds a line twice (proposed, recorded or handled), or records
    /// a line, or a decision on a text, that the content does not hold. The one check of a draft: the store's reader
    /// runs it on every draft it reads (`CV.setDraft`), and the save rule on every draft it lets be written
    /// (`CV.saveCheck`).
    func check(in personal: PersonalDetails, _ sections: CVSections) throws(DraftError) {
        guard origins.keys.allSatisfy({ $0.isInside(sections) }), proposals.allSatisfy({ $0.place.isInside(sections) }),
              records.allSatisfy({ $0.place.isInside(sections) }) else { throw .placeOutsideSections }
        var lines = Set<LineID>()
        let ids = proposals.map(\.line.id) + records.map(\.line.id) + handled
        guard ids.allSatisfy({ lines.insert($0).inserted }) else { throw .lineTwice }
        guard records.allSatisfy({ $0.isHeld(by: personal, sections) }) else { throw .recordNotHeld }
        guard heldDecisions(by: personal, sections).count == decisions.count else { throw .decisionNotHeld }
    }
}

extension ProposalPlace {
    /// Whether the content holds `text` as a line, or a skill, at this place.
    func holds(_ text: String, _ personal: PersonalDetails, _ sections: CVSections) -> Bool {
        switch self {
        case .summary: TextLines.lines(of: personal.summary).contains(text)
        case .experience(let id):
            sections.experiences.first { $0.id == id }.map { TextLines.lines(of: $0.description).contains(text) }
                ?? false
        case .skills: sections.skills.contains { $0.name == text }
        }
    }

    func isInside(_ sections: CVSections) -> Bool {
        switch self {
        case .summary, .skills: true
        case .experience(let id): sections.experiences.contains { $0.id == id }
        }
    }
}

// MARK: - The content

extension CV {
    /// Whether `text`, and the summary or the description it would end at `place`, are within the limits of one text
    /// (`CVLimits`): a confirmed line is stored twice, in the content and in its record, and the save rule counts both.
    func canTake(_ text: String, at place: ProposalPlace) -> Bool {
        CVLimits.fits(text) && lines(at: place).map { CVLimits.fits(TextLines.appending(text, to: $0)) } ?? true
    }

    /// Whether the content has `text` at `place`: as a line or a skill, or as a sentence of the summary, where a
    /// composed profile joins the lines (`ComposedProfile`).
    func says(_ text: String, at place: ProposalPlace) -> Bool {
        place.holds(text, personal, sections)
            || place == .summary && TextLines.sentence(text, in: personal.summary) != nil
    }

    /// Whether the draft has what only a composed profile leaves: its mark, or a confirmed line that stands in the
    /// summary as a sentence, also after the person changed the rest.
    package var draftIsOfAComposedProfile: Bool {
        guard let draft else { return false }
        return draft.origins.values.contains(.composed)
            || draft.records.contains { $0.isOnlyASentence(of: personal, sections) }
    }

    /// The text of `place` that holds lines: the summary or the job's description; nil for the skills or a job gone.
    func lines(at place: ProposalPlace) -> String? {
        switch place {
        case .summary: personal.summary
        case .experience(let id): sections.experiences.first { $0.id == id }?.description
        case .skills: nil
        }
    }

    /// Writes `text` at `place`: the last line of the summary or of the job's description, or a new skill. It goes
    /// through the setters, so the draft follows (an import mark on a text that gains the line goes).
    mutating func write(_ text: String, at place: ProposalPlace) throws(ProposalError) {
        guard place.isInside(sections) else { throw .placeMissing }
        changeLines(at: place, { TextLines.appending(text, to: $0) }, skills: { $0.append(Skill(name: text)) })
    }

    /// Removes `text` from `place`, the last line equal to it: the one confirm wrote, when the person wrote the same
    /// line too. In a composed profile the sentence goes, and no other word. A skill with a level is the person's, and
    /// stays.
    mutating func erase(_ text: String, at place: ProposalPlace) {
        let holdsLine = place.holds(text, personal, sections)
        changeLines(at: place, { summary in
            guard !holdsLine, let sentence = TextLines.sentence(text, in: summary) else {
                return TextLines.replacingLast(text, with: nil, in: summary)
            }
            return TextLines.removing(sentence, from: summary)
        }, skills: { skills in
            if let index = skills.lastIndex(where: { $0.isWritten(as: text) }) { skills.remove(at: index) }
        })
    }

    /// Puts `words` in place of `text` at `place`, where the last line equal to it stands, or as a sentence where the
    /// summary has it as one. A skill keeps its id and level.
    mutating func replace(_ text: String, with words: String, at place: ProposalPlace) {
        let holdsLine = place.holds(text, personal, sections)
        changeLines(at: place, { summary in
            guard !holdsLine, let sentence = TextLines.sentence(text, in: summary) else {
                return TextLines.replacingLast(text, with: words, in: summary)
            }
            return summary.replacingCharacters(in: sentence, with: TextLines.ended(words))
        }, skills: { skills in
            let written = skills.lastIndex { $0.isWritten(as: text) }
            if let index = written ?? skills.lastIndex(where: { $0.name == text }) { skills[index].name = words }
        })
    }

    /// Changes the text of `place`, or the list of the skills, through the setters.
    mutating func changeLines(at place: ProposalPlace, _ change: (String) -> String,
                                      skills: (inout [Skill]) -> Void) {
        switch place {
        case .summary:
            var details = personal
            details.summary = change(details.summary)
            setPersonalDetails(details)
        case .experience(let id):
            var changed = sections
            guard let index = changed.experiences.firstIndex(where: { $0.id == id }) else { return }
            changed.experiences[index].description = change(changed.experiences[index].description)
            setSections(changed)
        case .skills:
            var changed = sections
            skills(&changed.skills)
            setSections(changed)
        }
    }
}

/// A multi-line text (the summary, a description) as its lines.
enum TextLines {
    static func lines(of text: String) -> [String] {
        text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    /// `text` with `line` as its last line.
    static func appending(_ line: String, to text: String) -> String {
        text.isEmpty || text.hasSuffix("\n") ? text + line : text + "\n" + line
    }

    /// `text` with `line` as its line number `index`, or its last one when it has fewer.
    static func inserting(_ line: String, at index: Int, in text: String) -> String {
        guard !text.isEmpty else { return line }
        var lines = lines(of: text)
        lines.insert(line, at: min(index, lines.count))
        return lines.joined(separator: "\n")
    }

    /// `text` with `words` in place of its last line equal to `line`, or without that line when `words` is nil; `text`
    /// itself when it has none.
    static func replacingLast(_ line: String, with words: String?, in text: String) -> String {
        var lines = lines(of: text)
        guard let index = lines.lastIndex(of: line) else { return text }
        if let words { lines[index] = words } else { lines.remove(at: index) }
        return lines.joined(separator: "\n")
    }
}
