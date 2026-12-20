/// The coach's proposed lines and the records of the lines the person confirmed (ADR 0036, #871): a line of a trade's CV
/// waits beside the content as a proposal, and enters the content only when the person confirms it. A confirmed line
/// leaves the proposals for the records, which keep it while that exact line is still in the content; nothing else of
/// a proposal is ever content, so nothing of it is printed. The rules are here, not in a view model (R5).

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

    var isValid: Bool {
        switch self {
        case .plain(let token): LineID.isShortLine(token)
        case .counted(let token, let one, let other): [token, one, other].allSatisfy(LineID.isShortLine)
        }
    }
}

/// A piece of a proposed line: words, an answer of the person in a slot, or a gap that waits for one.
public enum ProposalPiece: Hashable, Sendable {
    case text(String)
    case answer(LineSlot, String)
    case gap(LineSlot)

    /// What the piece prints; nil for a gap, which never prints.
    var printed: String? {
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

    /// The line as it prints, its words and answers in order; nil while a gap waits for an answer.
    public var text: String? {
        var text = ""
        for piece in pieces {
            guard let printed = piece.printed else { return nil }
            text += printed
        }
        return text
    }

    /// The proposal with `answer` in every slot named `token`, or with a gap there when the answer is blank. The answer
    /// is one line, without the white space around it.
    func answering(_ token: String, with answer: String) throws(ProposalError) -> LineProposal {
        guard pieces.contains(where: { $0.slot?.token == token }) else { throw .unknownSlot }
        let cleaned = TextRules.singleLine(answer)
        let trimmed = String(cleaned.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
        guard trimmed.count <= CVLimits.maxTextCharacters else { throw .answerTooLong }
        var result = self
        result.pieces = pieces.map { piece in
            guard let slot = piece.slot, slot.token == token else { return piece }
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
/// of the line makes it the person's own (ADR 0036). Taking the confirmation back proposes the line again.
public struct ConfirmedLine: Hashable, Sendable {
    public let proposal: LineProposal
    /// Exactly the text written: a line of the summary or of the job's description, or the name of a skill.
    public let text: String

    /// Nil while a gap of the proposal waits for an answer. Only `CV.confirm` and the store's reader make one.
    package init?(confirming proposal: LineProposal) {
        guard let text = proposal.text else { return nil }
        self.proposal = proposal.with(.open); self.text = text
    }

    public var line: TradeLine { proposal.line }
    public var form: FormHash { proposal.form }
    public var place: ProposalPlace { proposal.place }

    /// Whether the content still holds the line at its place.
    func isHeld(by personal: PersonalDetails, _ sections: CVSections) -> Bool {
        switch place {
        case .summary: TextLines.lines(of: personal.summary).contains(text)
        case .experience(let id):
            sections.experiences.first { $0.id == id }.map { TextLines.lines(of: $0.description).contains(text) } ?? false
        case .skills: sections.skills.contains { $0.name == text }
        }
    }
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
    /// The answer is longer than any text of the CV may be (`CVLimits.maxTextCharacters`).
    case answerTooLong
    /// The line's place is not in the CV; a CV never holds such a proposal (`CV.setDraft`, `CV.setSections`).
    case placeMissing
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

    /// The record that taking back `id` removes; nil when the line waits, so there is nothing to take back.
    func record(takingBack id: LineID) throws(ProposalError) -> ConfirmedLine? {
        if let record = records.first(where: { $0.line.id == id }) { return record }
        guard proposals.contains(where: { $0.line.id == id }) else { throw .unknownLine }
        return nil
    }

    /// The block without `record`, and its proposal open again, last.
    func takingBack(_ record: ConfirmedLine) -> DraftBlock {
        changing(proposals: proposals + [record.proposal], records: records.filter { $0.line.id != record.line.id })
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
    /// its entry is there, a record while its line is (the edited line is the person's own, and the coach no longer
    /// follows it). A block with nothing left is none.
    func held(by personal: PersonalDetails, _ sections: CVSections) -> DraftBlock? {
        let block = changing(proposals: proposals.filter { $0.place.isInside(sections) },
                             records: records.filter { $0.isHeld(by: personal, sections) })
        return block.isEmpty ? nil : block
    }

    /// Refuses a block that names an entry the CV lacks, holds a line twice, or records a line the content does not hold.
    func check(in personal: PersonalDetails, _ sections: CVSections) throws(DraftError) {
        guard origins.keys.allSatisfy({ $0.isInside(sections) }), proposals.allSatisfy({ $0.place.isInside(sections) }),
              records.allSatisfy({ $0.place.isInside(sections) }) else { throw .placeOutsideSections }
        var lines = Set<LineID>()
        guard (proposals.map(\.line.id) + records.map(\.line.id)).allSatisfy({ lines.insert($0).inserted }) else {
            throw .lineTwice
        }
        guard records.allSatisfy({ $0.isHeld(by: personal, sections) }) else { throw .recordNotHeld }
    }
}

extension ProposalPlace {
    func isInside(_ sections: CVSections) -> Bool {
        switch self {
        case .summary, .skills: true
        case .experience(let id): sections.experiences.contains { $0.id == id }
        }
    }
}

// MARK: - The content

extension CV {
    /// Writes the line of `record` at its place: the last line of the summary or of the job's description, or a new skill.
    /// It goes through the setters, so the draft follows (an import mark on a text that gains the line goes).
    mutating func write(_ record: ConfirmedLine) throws(ProposalError) {
        switch record.place {
        case .summary:
            var details = personal
            details.summary = TextLines.appending(record.text, to: details.summary)
            setPersonalDetails(details)
        case .experience(let id):
            var changed = sections
            guard let index = changed.experiences.firstIndex(where: { $0.id == id }) else { throw .placeMissing }
            changed.experiences[index].description = TextLines.appending(record.text, to: changed.experiences[index].description)
            setSections(changed)
        case .skills:
            var changed = sections
            changed.skills.append(Skill(name: record.text))
            setSections(changed)
        }
    }

    /// Removes the line of `record` from its place, the last one equal to it: the one confirm wrote, when the person
    /// wrote the same line too. A record is held by the content, so the line is there.
    mutating func erase(_ record: ConfirmedLine) {
        switch record.place {
        case .summary:
            var details = personal
            details.summary = TextLines.removingLast(record.text, from: details.summary)
            setPersonalDetails(details)
        case .experience(let id):
            var changed = sections
            guard let index = changed.experiences.firstIndex(where: { $0.id == id }) else { return }
            changed.experiences[index].description = TextLines.removingLast(record.text, from: changed.experiences[index].description)
            setSections(changed)
        case .skills:
            var changed = sections
            guard let index = changed.skills.lastIndex(where: { $0.name == record.text }) else { return }
            changed.skills.remove(at: index)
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

    /// `text` without its last line equal to `line`; `text` itself when it has none.
    static func removingLast(_ line: String, from text: String) -> String {
        var lines = lines(of: text)
        guard let index = lines.lastIndex(of: line) else { return text }
        lines.remove(at: index)
        return lines.joined(separator: "\n")
    }
}
