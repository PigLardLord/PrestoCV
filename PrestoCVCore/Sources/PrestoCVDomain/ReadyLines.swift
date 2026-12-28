/// The ready lines a person chooses from (ADR 0047, #720). The bank's lines for a CV are worked out again at each start
/// and never stored while the person has not touched them: a refresh of the bank then changes no CV (ADR 0048,
/// section 7), and a line withdrawn from the bank is offered no more because nothing kept it. The draft holds only what
/// the person did: a line they ticked or took back, one they chose and that waits for a value, one they removed.

// MARK: - The list

/// A ready line as it stands for a CV.
public struct ReadyLine: Hashable, Sendable {
    public enum Standing: Hashable, Sendable {
        /// It is offered, and not in the CV.
        case offered
        /// The person chose it, and a gap waits for their value before it can enter the CV.
        case waiting
        /// It is in the CV, in this text.
        case taken(String)
        /// The person removed it from the list.
        case removed
    }

    public let proposal: LineProposal
    public let standing: Standing
}

extension CV {
    /// The lines `offered` for this CV now, in their order, each as the person left it, then the lines they took that
    /// are offered no more.
    ///
    /// - A line taken stays as the person has it, whatever the bank holds now.
    /// - Any other line is there only while it is offered, in the words offered now and with the answers the person
    ///   wrote in it: words the bank corrected never come back from the draft.
    /// - A line the person then changed or deleted in the CV is only offered: what they wrote is theirs, and no tick is
    ///   tied to it. One they had written themselves before they ticked it is in the CV (`DraftBlock.handled` has
    ///   both).
    /// - A line whose job is not in the CV is not offered.
    public func readyLines(offered: [LineProposal]) -> [ReadyLine] {
        var records = draft?.records ?? []
        var seen: Set<LineID> = []
        let lines = offered.compactMap { line -> ReadyLine? in
            guard seen.insert(line.line.id).inserted else { return nil }
            if let index = records.firstIndex(where: { $0.line.id == line.line.id }) {
                return ReadyLine(records.remove(at: index))
            }
            guard line.place.isInside(sections) else { return nil }
            if let own = ownText(of: line) { return ReadyLine(proposal: line, standing: .taken(own)) }
            guard let kept = kept(line.line.id) else { return ReadyLine(proposal: line, standing: .offered) }
            let proposal = line.keeping(whatThePersonDidIn: kept)
            return ReadyLine(proposal: proposal, standing: proposal.state == .removed ? .removed
                : proposal.hasEmptyGap ? .waiting : .offered)
        }
        return lines + records.map(ReadyLine.init)
    }

    /// Keeps the offered line in the draft, where the operations on a line find it (`confirm`, `fillGap`, `remove`,
    /// `rewrite`), with what the person did in it before: a line with a gap is chosen, and waits for its value. A line
    /// in the CV is left as it is.
    public mutating func keep(_ offered: LineProposal) throws(ProposalError) {
        let block = draft ?? DraftBlock(origins: [:], notPlaced: []), id = offered.line.id
        guard !block.records.contains(where: { $0.line.id == id }) else { return }
        guard offered.place.isInside(sections) else { throw .placeMissing }
        guard ownText(of: offered) == nil else { return }
        let line = kept(id).map(offered.keeping) ?? offered
        var proposals = block.proposals
        if let index = proposals.firstIndex(where: { $0.line.id == id }) {
            proposals[index] = line
        } else {
            proposals.append(line)
        }
        draft = block.changing(proposals: proposals, records: block.records, handled: block.handled.filter { $0 != id })
    }

    /// Lets go of the line `id`, which the person chose or had written themselves: the draft keeps nothing of it, the
    /// content stays as it is, and the line is only offered again. A ticked line is taken back first (`unconfirm`).
    public mutating func letGo(line id: LineID) throws(ProposalError) {
        guard let block = draft else { throw .unknownLine }
        guard !block.records.contains(where: { $0.line.id == id }) else { throw .confirmed }
        guard kept(id)?.state != .removed else { throw .removed }
        guard kept(id) != nil || block.handled.contains(id) else { throw .unknownLine }
        settle(id, handled: false)
    }

    private func kept(_ id: LineID) -> LineProposal? { draft?.proposals.first { $0.line.id == id } }

    /// The text of `line` when the person ticked it and the CV had it already, written by them (`confirm`).
    private func ownText(of line: LineProposal) -> String? {
        guard draft?.handled.contains(line.line.id) == true, let text = line.text,
              line.place.holds(text, personal, sections) else { return nil }
        return text
    }
}

private extension ReadyLine {
    init(_ record: ConfirmedLine) {
        self.init(proposal: record.proposal, standing: .taken(record.text))
    }
}

/// How many ready lines there are, for the card and the notice of the export.
public struct ReadyLineCounts: Hashable, Sendable {
    /// The lines of the list, those in the CV included.
    public let offered: Int
    public let taken: Int
    /// The lines the person chose that wait for a value. A line they never chose is an offer, not something left
    /// undone.
    public let waiting: Int

    public init(_ lines: [ReadyLine]) {
        var taken = 0, waiting = 0, removed = 0
        for line in lines {
            switch line.standing {
            case .offered: break
            case .waiting: waiting += 1
            case .taken: taken += 1
            case .removed: removed += 1
            }
        }
        self.taken = taken; self.waiting = waiting
        offered = lines.count - removed
    }
}

private extension LineProposal {
    /// This line with the state of `kept`, the same line as the draft keeps it, and its answers in the slots both have.
    /// A slot the person emptied stays empty while the line comes from the same file.
    func keeping(whatThePersonDidIn kept: LineProposal) -> LineProposal {
        var answers: [String: String?] = [:]
        for piece in kept.pieces {
            switch piece {
            case .answer(let slot, let answer): answers[slot.token] = .some(answer)
            case .gap(let slot) where kept.form == form: answers[slot.token] = .some(nil)
            case .gap, .text: break
            }
        }
        let pieces = pieces.map { piece -> ProposalPiece in
            guard let slot = piece.slot, let answer = answers[slot.token] else { return piece }
            return answer.map { .answer(slot, $0) } ?? .gap(slot)
        }
        return LineProposal(line: line, form: form, place: place, pieces: pieces, label: label, state: kept.state)
            ?? self
    }
}

// MARK: - The person's own words

/// A line the person put in their own words (`CV.rewrite`), with what it was, so that it can be undone (`CV.undo`).
public struct RewrittenLine: Hashable, Sendable {
    let proposal: LineProposal
    /// The record of the line when the person had ticked it before.
    let record: ConfirmedLine?
    let text: String
    /// False when the CV had these words already, so nothing was written.
    let wasWritten: Bool

    public var line: LineID { proposal.line.id }
}

extension CV {
    /// Puts the person's own `words` in the CV for the line `id`: in place of the line when they had ticked it, else as
    /// a new one, gaps or no gaps. The text is the person's from then on, so it leaves no record, and no tick is
    /// tied to it. The line's own words change nothing in a ticked line and tick one that waits.
    ///
    /// - Returns: What to undo, or nil when the words are the line's own.
    @discardableResult
    public mutating func rewrite(line id: LineID, as words: String) throws(ProposalError) -> RewrittenLine? {
        guard let block = draft else { throw .unknownLine }
        let text = LineID.trimmedLine(words)
        guard !text.isEmpty else { throw .emptyText }
        guard CVLimits.fits(text) else { throw .lineTooLong }
        if let record = block.records.first(where: { $0.line.id == id }) {
            guard text != record.text else { return nil }
            var changed = self
            changed.replace(record.text, with: text, at: record.place)
            guard changed.lines(at: record.place).map(CVLimits.fits) ?? true else { throw .lineTooLong }
            changed.settle(id, handled: true)
            self = changed
            return RewrittenLine(proposal: record.proposal, record: record, text: text, wasWritten: true)
        }
        guard let proposal = block.proposals.first(where: { $0.line.id == id }) else { throw .unknownLine }
        guard proposal.state == .open else { throw .removed }
        guard text != proposal.text else {
            try confirm(line: id)
            return nil
        }
        let isNew = !proposal.place.holds(text, personal, sections)
        if isNew {
            guard canTake(text, at: proposal.place) else { throw .lineTooLong }
            try write(text, at: proposal.place)
        }
        settle(id, handled: true)
        return RewrittenLine(proposal: proposal, record: nil, text: text, wasWritten: isNew)
    }

    /// Takes the person's words of `rewritten` out of the CV, and puts the line back as it was: ticked, in its own
    /// words, or waiting. `unknownLine` when the CV holds those words no more, or the line was chosen again since.
    public mutating func undo(_ rewritten: RewrittenLine) throws(ProposalError) {
        let id = rewritten.proposal.line.id, place = rewritten.proposal.place
        guard draft?.handled.contains(id) == true, place.isInside(sections),
              !rewritten.wasWritten || place.holds(rewritten.text, personal, sections) else { throw .unknownLine }
        var changed = self
        if let record = rewritten.record {
            changed.replace(rewritten.text, with: record.text, at: place)
            guard changed.lines(at: place).map(CVLimits.fits) ?? true else { throw .lineTooLong }
        } else if rewritten.wasWritten {
            changed.erase(rewritten.text, at: place)
        }
        changed.settle(id, handled: false)
        let block = changed.draft ?? DraftBlock(origins: [:], notPlaced: [])
        changed.draft = rewritten.record
            .map { block.changing(proposals: block.proposals, records: block.records + [$0]) }
            ?? block.changing(proposals: block.proposals + [rewritten.proposal], records: block.records)
        self = changed
    }

    /// Takes the line `id` out of the proposals and the records, and among the handled lines or out of them.
    private mutating func settle(_ id: LineID, handled: Bool) {
        let block = draft ?? DraftBlock(origins: [:], notPlaced: [])
        let others = block.handled.filter { $0 != id }
        let settled = block.changing(
            proposals: block.proposals.filter { $0.line.id != id }, records: block.records.filter { $0.line.id != id },
            handled: handled ? others + [id] : others)
        draft = settled.isEmpty ? nil : settled
    }
}

// MARK: - The job the duties go to

extension CVSections {
    /// The latest job: one still running, else the one that ended last, by its start when its end is not known; the
    /// first of those that tie. With no dates, the first.
    public var latestJob: EntryID? {
        func rank(_ period: Period?) -> (Int, Int, Int) {
            guard let period else { return (0, 0, 0) }
            return switch period.end {
            case .current: (2, period.start.year, period.start.month ?? 0)
            case .date(let end): (1, end.year, end.month ?? 0)
            case .unknown: (1, period.start.year, period.start.month ?? 0)
            }
        }
        var latest: Experience?
        for job in experiences where latest.map({ rank($0.period) < rank(job.period) }) ?? true { latest = job }
        return latest?.id
    }
}
