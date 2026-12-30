/// One change of a ready line, with what it takes to undo it exactly: how the draft kept the line before, which may be
/// not at all, and what the change did to the content.
public struct LineChange: Hashable, Sendable {
    /// How the draft kept the line, and where in its list.
    enum Kept: Hashable, Sendable {
        case nowhere
        case proposal(LineProposal, at: Int)
        case record(ConfirmedLine, at: Int)
        case handled(at: Int)
    }

    /// What the change did to the text or to the skills of the line's place.
    enum Edit: Hashable, Sendable {
        case nothing
        case addedLine(String)
        case removedLine(String, at: Int)
        case replacedLine(String, with: String)
        case addedSkill(Skill)
        case removedSkill(Skill, at: Int)
        case renamedSkill(Skill, to: String)
    }

    public let line: LineID
    let place: ProposalPlace
    let before: Kept
    let edit: Edit
    /// The composed profile the change was made in, whose mark went with it; nil when the summary was none.
    let composed: String?
}

extension CV {
    /// Runs `change`, one operation on the line `id`, on this CV with the line kept as it is offered now. A change that
    /// is refused leaves the CV as it was.
    /// - Parameter offered: The line as it is offered now, nil for one offered no more.
    /// - Returns: What to undo, or nil when the CV is as it was.
    @discardableResult
    public mutating func changeLine(
        _ id: LineID, offered: LineProposal?, by change: (inout CV) throws(ProposalError) -> Void
    ) throws(ProposalError) -> LineChange? {
        let before = keptNow(id)
        var changed = self
        if let offered { try changed.keep(offered) }
        let place: ProposalPlace? = switch before {
        case .record(let record, _): record.place
        case .proposal, .handled, .nowhere:
            changed.draft?.proposals.first { $0.line.id == id }?.place ?? offered?.place
        }
        guard let place else { throw .unknownLine }
        try change(&changed)
        guard changed != self else { return nil }
        let edit = edit(at: place, to: changed)
        let composed = draft?.origins[.personal(.summary)] == .composed ? personal.summary : nil
        self = changed
        return LineChange(line: id, place: place, before: before, edit: edit, composed: composed)
    }

    /// Undoes `change`: the content without it, and the line kept as it was before, or not at all. What the person
    /// wrote since stays: a skill they gave a level is theirs. `unknownLine` when the CV no longer holds what the
    /// change wrote, and `placeMissing` when the line's job is gone.
    public mutating func undo(_ change: LineChange) throws(ProposalError) {
        guard change.place.isInside(sections) else { throw .placeMissing }
        var restored = self
        try restored.undo(change.edit, of: change.line, at: change.place)
        guard restored.lines(at: change.place).map(CVLimits.fits) ?? true else { throw .lineTooLong }
        restored.keepTicked(draft?.records ?? [])
        restored.settle(change.line, handled: false)
        let block = restored.draft ?? DraftBlock(origins: [:], notPlaced: [])
        var proposals = block.proposals, records = block.records, handled = block.handled
        switch change.before {
        case .nowhere: break
        case .proposal(let proposal, let index): proposals.insert(proposal, at: min(index, proposals.count))
        case .record(let record, let index):
            if record.isUntouched(in: restored.personal, restored.sections) {
                records.insert(record, at: min(index, records.count))
            } else {
                handled.append(change.line)
            }
        case .handled(let index): handled.insert(change.line, at: min(index, handled.count))
        }
        var kept = block.changing(proposals: proposals, records: records, handled: handled)
        if change.composed == restored.personal.summary { kept = kept.marking(.personal(.summary), as: .composed) }
        restored.draft = kept.isEmpty ? nil : kept
        self = restored
    }

    /// Keeps the lines of `ticked` that the content still holds, also one that was alone on its line and stands in a
    /// composed profile again.
    mutating func keepTicked(_ ticked: [ConfirmedLine]) {
        guard let block = draft else { return }
        let kept = ticked.filter { $0.isUntouched(in: personal, sections) }
        draft = block.changing(proposals: block.proposals, records: kept,
                               handled: block.handled.filter { id in !kept.contains { $0.line.id == id } })
    }

    private func keptNow(_ id: LineID) -> LineChange.Kept {
        guard let draft else { return .nowhere }
        if let index = draft.records.firstIndex(where: { $0.line.id == id }) {
            return .record(draft.records[index], at: index)
        }
        if let index = draft.proposals.firstIndex(where: { $0.line.id == id }) {
            return .proposal(draft.proposals[index], at: index)
        }
        return draft.handled.firstIndex(of: id).map { .handled(at: $0) } ?? .nowhere
    }

    /// What one operation on a line did at `place`, from this CV to `after`: it adds, removes or replaces one line or
    /// one skill.
    private func edit(at place: ProposalPlace, to after: CV) -> LineChange.Edit {
        guard let old = lines(at: place), let new = after.lines(at: place) else {
            return skillEdit(to: after.sections.skills)
        }
        guard old != new else { return .nothing }
        let before = old.isEmpty ? [] : TextLines.lines(of: old), now = new.isEmpty ? [] : TextLines.lines(of: new)
        let index = zip(before, now).enumerated().first { $0.element.0 != $0.element.1 }?.offset
            ?? min(before.count, now.count)
        if now.count > before.count { return .addedLine(now[now.count - 1]) }
        if now.count < before.count { return .removedLine(before[index], at: index) }
        return .replacedLine(before[index], with: now[index])
    }

    private func skillEdit(to new: [Skill]) -> LineChange.Edit {
        let old = sections.skills
        if let index = old.firstIndex(where: { skill in !new.contains { $0.id == skill.id } }) {
            return .removedSkill(old[index], at: index)
        }
        if let added = new.first(where: { skill in !old.contains { $0.id == skill.id } }) { return .addedSkill(added) }
        for (before, now) in zip(old, new) where before != now { return .renamedSkill(before, to: now.name) }
        return .nothing
    }

    private mutating func undo(_ edit: LineChange.Edit, of id: LineID,
                               at place: ProposalPlace) throws(ProposalError) {
        switch edit {
        case .nothing: break
        case .addedLine(let text):
            // A line ticked before a composed profile was used is a sentence of it now
            let isTicked = draft?.records.contains { $0.line.id == id } == true
            guard isTicked || place.holds(text, personal, sections) else { throw .unknownLine }
            erase(text, at: place)
        case .replacedLine(let text, let words):
            guard place.holds(words, personal, sections) else { throw .unknownLine }
            replace(words, with: text, at: place)
        case .removedLine(let text, let index):
            changeLines(at: place, { TextLines.inserting(text, at: index, in: $0) }, skills: { _ in })
        case .addedSkill(let added):
            guard let skill = sections.skills.first(where: { $0.id == added.id }), skill.name == added.name
            else { throw .unknownLine }
            guard skill.level == added.level else { return }
            changeLines(at: place, { $0 }, skills: { $0.removeAll { $0.id == added.id } })
        case .removedSkill(let skill, let index):
            changeLines(at: place, { $0 }, skills: { $0.insert(skill, at: min(index, $0.count)) })
        case .renamedSkill(let skill, let words):
            guard let index = sections.skills.firstIndex(where: { $0.id == skill.id }),
                  sections.skills[index].name == words else { throw .unknownLine }
            changeLines(at: place, { $0 }, skills: { $0[index].name = skill.name })
        }
    }
}
