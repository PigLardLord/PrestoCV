import Foundation

/// Aggregate root: state changes go through methods (R6). Revision and timestamps belong to the
/// repository: they can only be set from inside the package (`package` access).
public struct CV: Hashable, Sendable {
    public let id: CVID
    public let revision: Int                 // 0 = never saved
    public let createdAt: Date?, updatedAt: Date?
    /// The user's name for this CV in the list, such as "iOS roles". Not printed.
    public private(set) var title: String
    public private(set) var personal: PersonalDetails
    public private(set) var sections: CVSections
    public private(set) var design: DesignChoice?
    public private(set) var language: DocumentLanguage?
    /// What the CV keeps of the way its values were made: never printed, not content (`DraftBlock`). Nil: no draft.
    public internal(set) var draft: DraftBlock?

    public init(id: CVID, title: String = "", personal: PersonalDetails = PersonalDetails(), sections: CVSections = CVSections(),
                design: DesignChoice? = nil, language: DocumentLanguage? = nil) {
        self.init(id: id, revision: 0, createdAt: nil, updatedAt: nil, title: title, personal: personal, sections: sections,
                  design: design, language: language)
    }

    /// `draft` is taken as it is: a caller that reads one from outside checks it with `setDraft(_:)`. An entry of
    /// `sections` with no id, or with one an entry before it has, gets a new one, as in `setSections(_:)`.
    package init(id: CVID, revision: Int, createdAt: Date?, updatedAt: Date?, title: String, personal: PersonalDetails,
                 sections: CVSections, design: DesignChoice?, language: DocumentLanguage?, draft: DraftBlock? = nil) {
        self.id = id; self.revision = revision; self.createdAt = createdAt; self.updatedAt = updatedAt
        self.title = TextRules.singleLine(title); self.personal = personal
        self.sections = sections.numbered(after: CVSections()); self.design = design; self.language = language
        self.draft = draft
    }

    /// The same content as stored by a repository at `revision`, at time `now`.
    package func stored(revision: Int, at now: Date) -> CV {
        CV(id: id, revision: revision, createdAt: createdAt ?? now, updatedAt: now, title: title, personal: personal,
           sections: sections, design: design, language: language, draft: draft)
    }

    /// "Has enough content to be saved", as `SaveRule` defines it. The size limits are not part of it: `saveCheck()` has both.
    var hasEnoughContent: Bool {
        let p = personal, s = sections
        return SaveRule.allowsSaving(
            personalDetails: [p.fullName, p.professionalTitle, p.email?.value ?? "", p.phone?.value ?? "", p.location,
                              p.website?.value ?? "", p.summary],
            sectionSizes: [s.experiences.count, s.education.count, s.skills.count, s.languages.count, s.certifications.count,
                           s.profiles.count, s.projects.count, s.interests.count]
        )
    }

    /// Whether the CV can be saved: enough content, and within `CVLimits`. `saveCheck()` says why not.
    public var canBeSaved: Bool { saveCheck() == .ok }

    public mutating func rename(_ newTitle: String) { title = TextRules.singleLine(newTitle) }
    /// A detail with another value loses its draft mark, and a record of the coach whose line the summary no longer
    /// holds goes (`DraftBlock.held(by:_:from:_:)`).
    public mutating func setPersonalDetails(_ details: PersonalDetails) {
        draft = draft?.keeping(personal, changedTo: details)?.held(by: details, sections, from: personal, sections)
        personal = details
    }
    /// Every edit of the entries goes through here; the order is the one the user chose. An entry keeps its id; an
    /// entry with none (a new one), or with one that an entry before it has (a copy), gets one that no entry of the CV
    /// has or had before this edit. The draft's marks and the coach's proposals follow the ids
    /// (`DraftBlock.anchored(from:to:)`, `DraftBlock.held(by:_:from:_:)`).
    public mutating func setSections(_ newSections: CVSections) {
        let numbered = newSections.numbered(after: sections)
        draft = draft?.anchored(from: sections, to: numbered)?.held(by: personal, numbered, from: personal, sections)
        sections = numbered
    }
    public mutating func choose(design: DesignChoice?) { self.design = design }
    public mutating func setLanguage(_ language: DocumentLanguage?) { self.language = language }

    /// Sets the draft block; an empty block is no draft. A mark, a proposal or a record that names an entry the sections
    /// do not have, a line proposed or confirmed twice, or a record whose line the content does not hold refuses the whole
    /// block, and the CV keeps the draft it had.
    public mutating func setDraft(_ block: DraftBlock) throws(DraftError) {
        try block.check(in: personal, sections)
        draft = block.isEmpty ? nil : block
    }

    // MARK: The coach's lines (ADR 0036)

    /// The counts of the coach's lines: open, waiting for an answer, confirmed, removed.
    public var openProposals: ProposalCounts { draft?.openProposals ?? .none }

    /// Writes the proposed line `id` into the content (the last line of the summary or of its job's description, or a new
    /// skill) and records it. A line confirmed already is written once: confirming it again changes nothing. A line its
    /// place already holds, written by the person, is not written again and leaves no record: the line is handled, so
    /// taking a confirmation back never removes the person's own line. A line that would break the limits of one text,
    /// itself or the summary or description it would end, is refused (`lineTooLong`): the CV could not be saved.
    public mutating func confirm(line id: LineID) throws(ProposalError) {
        let block = try coachDraft()
        guard let record = try block.record(confirming: id) else { return }
        if says(record.text, at: record.place) {
            draft = block.handling(record)
            return
        }
        guard canTake(record.text, at: record.place) else { throw .lineTooLong }
        try write(record.text, at: record.place)
        draft = (draft ?? DraftBlock(origins: [:], notPlaced: [])).confirming(record)
    }

    /// Removes the confirmed line `id` from the content and proposes it again, as it was confirmed, and not handled. A
    /// record goes when the person edits or deletes its line, which is then handled, so after an edit there is nothing
    /// to take back (`unknownLine`); a line that waits is left as it is. Another record whose line went with this one,
    /// the same text at the same place, is handled. A skill the person gave a level is theirs: it stays, and its line
    /// is handled.
    public mutating func unconfirm(line id: LineID) throws(ProposalError) {
        guard let record = try coachDraft().record(takingBack: id) else { return }
        guard record.isUntouched(in: personal, sections) else {
            settle(id, handled: true)
            return
        }
        let before = self
        erase(record.text, at: record.place)
        let block = (draft ?? DraftBlock(origins: [:], notPlaced: [])).takingBack(record)
        // A line of the person's with the same words keeps its decision: the line that went is the ticked one
        let followed = before.draft?.followedDecisions(to: personal, sections, from: before.personal, before.sections)
        draft = block.changing(decisions: block.changing(decisions: followed ?? [])
            .heldDecisions(by: personal, sections))
    }

    /// Puts the person's `answer` in the slot `token` of the proposed line `id`, as one line without the white space
    /// around it; a blank answer, or a zero in a slot that counts, leaves a gap again, and one longer than any text of
    /// the CV, in characters or in bytes, is refused.
    public mutating func fillGap(_ token: String, inLine id: LineID, with answer: String) throws(ProposalError) {
        draft = try coachDraft().answering(token, ofLine: id, with: answer)
    }

    /// Removes the proposed line `id`: it stays removed, so it is never proposed again for this CV, until it is restored.
    public mutating func remove(line id: LineID) throws(ProposalError) {
        draft = try coachDraft().setting(.removed, ofLine: id)
    }

    /// Proposes the removed line `id` again.
    public mutating func restore(line id: LineID) throws(ProposalError) {
        draft = try coachDraft().setting(.open, ofLine: id)
    }

    private func coachDraft() throws(ProposalError) -> DraftBlock {
        guard let draft else { throw .unknownLine }
        return draft
    }

    /// This CV with the text of `other`: its title, details and sections. The identity, the revision, the times, the design,
    /// the language and the draft stay this CV's own, so that an editor's text can be written over the stored CV it started
    /// from without undoing a look or a language chosen since; the entries keep the ids `other` gives them, and the
    /// draft's marks follow the new text as in `setSections(_:)`. Marks only ever go away after the import, so a mark
    /// survives only when both keep it: this CV's marks moved to the new text, and the marks that `other`'s own draft
    /// still holds (an `other` with no draft holds none). Only the marks of a composed profile and of a correction
    /// are `other`'s alone.
    /// Comparing the two texts alone could give a mark back to a value the person edited and then changed back. The
    /// coach's lines are `other`'s, with the text they belong to: the person ticks, removes and answers them in the
    /// editor, whose copy says how they stand (#720); so are the decisions on their own texts (#993).
    public func holding(contentOf other: CV) -> CV {
        var result = self
        result.rename(other.title)
        result.setPersonalDetails(other.personal)
        result.setSections(other.sections)
        result.draft = (result.draft ?? DraftBlock(origins: [:], notPlaced: []))
            .keeping(marksAndLinesOf: other.draft)?
            .held(by: result.personal, result.sections, from: result.personal, result.sections)
        return result
    }

    /// Duplication rule: the copy keeps the content with its entries' ids, the design and the draft, not the identity
    /// or the history.
    /// The new title is composed by presentation, which knows the language (R13).
    public func duplicated(as newID: CVID, title: String) -> CV {
        CV(id: newID, revision: 0, createdAt: nil, updatedAt: nil, title: title, personal: personal, sections: sections,
           design: design, language: language, draft: draft)
    }
}
