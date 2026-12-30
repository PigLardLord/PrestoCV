/// What a CV keeps of the way its values were made, beside the values themselves (ADR 0036, #196, #522): which values
/// the import or the coach wrote, the text the import could not place, the lines the coach proposes, the records of
/// those the person confirmed (`LineProposal`, `ConfirmedLine`), the lines the coach no longer proposes, and what the
/// person decided on their own texts (`TextDecision`). It is saved with the CV and never printed, and it is not
/// content: a CV with a draft and nothing else has nothing to save (`SaveRule`).
///
/// A mark names its value by the entry's id and the field (ADR 0045), so nothing moves when the entries change
/// (`CV.setSections`, `CV.setPersonalDetails`): a value the person changed loses its mark, a value left as it was
/// keeps it wherever its entry goes, and a mark goes with its entry when the entry goes. A proposal under a job goes
/// with the job too, and a record goes when its line is no longer in the content, its line then handled. A block with
/// nothing left is no draft at all.
public struct DraftBlock: Hashable, Sendable {
    /// The origin of each marked value. A value with no mark was written by the person.
    public let origins: [ValuePlace: ValueOrigin]
    /// The texts the import could not place, in the order it found them.
    public let notPlaced: [NotPlacedText]
    /// The lines the coach proposes that wait for the person, open or removed, in the order the coach gave them; a line
    /// whose confirmation was taken back comes last.
    public let proposals: [LineProposal]
    /// The lines the person confirmed, in the order they did.
    public let records: [ConfirmedLine]
    /// The lines the coach never proposes again by itself for this CV (`CV.readyLines` offers them unticked), in the
    /// order they were handled: a confirmed line the person then edited or deleted, whose record went, and a line the
    /// person already had when they confirmed it, which wrote nothing (`CV.confirm`). A line is proposed, recorded or
    /// handled, never two of them.
    public let handled: [LineID]
    /// What the person decided on their own texts, in the order they did (`TextDecision`).
    public let decisions: [TextDecision]

    public init(origins: [ValuePlace: ValueOrigin], notPlaced: [NotPlacedText], proposals: [LineProposal] = [],
                records: [ConfirmedLine] = [], handled: [LineID] = [], decisions: [TextDecision] = []) {
        self.origins = origins; self.notPlaced = notPlaced; self.proposals = proposals; self.records = records
        self.handled = handled; self.decisions = decisions
    }

    var isEmpty: Bool {
        origins.isEmpty && notPlaced.isEmpty && proposals.isEmpty && records.isEmpty && handled.isEmpty
            && decisions.isEmpty
    }

    /// The block with nothing left as none.
    private func orNone(_ origins: [ValuePlace: ValueOrigin]) -> DraftBlock? {
        let block = DraftBlock(origins: origins, notPlaced: notPlaced, proposals: proposals, records: records,
                               handled: handled, decisions: decisions)
        return block.isEmpty ? nil : block
    }

    /// The block with other proposals and records, the rest as it is.
    func changing(proposals: [LineProposal], records: [ConfirmedLine]) -> DraftBlock {
        changing(proposals: proposals, records: records, handled: handled)
    }

    /// The block with other proposals, records and handled lines, the rest as it is.
    func changing(proposals: [LineProposal], records: [ConfirmedLine], handled: [LineID]) -> DraftBlock {
        DraftBlock(origins: origins, notPlaced: notPlaced, proposals: proposals, records: records, handled: handled,
                   decisions: decisions)
    }

    /// The block with other decisions on the person's texts, the rest as it is.
    func changing(decisions: [TextDecision]) -> DraftBlock {
        DraftBlock(origins: origins, notPlaced: notPlaced, proposals: proposals, records: records, handled: handled,
                   decisions: decisions)
    }

    /// The marks that `other` holds too, with the texts this block did not place, and the coach's lines and the
    /// decisions as `other` has them: a mark goes away with either side. The mark of a composed profile and that of a
    /// correction are `other`'s, with the text they belong to: the person uses both in the editor (`CV.use(_:)`,
    /// `CV.answer(_:to:isCutOff:)`).
    func keeping(marksAndLinesOf other: DraftBlock?) -> DraftBlock? {
        var kept = origins.filter { place, origin in other?.origins[place] == origin }
        for (place, origin) in other?.origins ?? [:] where origin == .composed || origin == .corrected {
            kept[place] = origin
        }
        return changing(proposals: other?.proposals ?? [], records: other?.records ?? [], handled: other?.handled ?? [])
            .changing(decisions: other?.decisions ?? []).orNone(kept)
    }

    /// The block with the value at `place` marked with `origin`, or with no mark.
    func marking(_ place: ValuePlace, as origin: ValueOrigin?) -> DraftBlock {
        var marks = origins
        marks[place] = origin
        return DraftBlock(origins: marks, notPlaced: notPlaced, proposals: proposals, records: records,
                          handled: handled, decisions: decisions)
    }

    // MARK: Edits of the person

    /// The marks left after the personal details change from `old` to `new`: a detail with another value loses its mark.
    func keeping(_ old: PersonalDetails, changedTo new: PersonalDetails) -> DraftBlock? {
        orNone(origins.filter { place, _ in
            switch place {
            case .personal(let field): field.value(of: old) == field.value(of: new)
            case .entry, .interest: true
            }
        })
    }

    /// The marks left when the sections change from `old` to `new`: a mark stays while its value is still there with
    /// the value it had, in the entry with the same id or the interest with the same text. An entry edited keeps the
    /// marks of the fields the person left alone; an entry gone takes its marks with it; a new entry has an id no mark
    /// names.
    func anchored(from old: CVSections, to new: CVSections) -> DraftBlock? {
        orNone(origins.filter { place, _ in place.holdsItsValue(from: old, to: new) })
    }
}

/// Where a value came from, for a value that the person did not write.
public enum ValueOrigin: Hashable, Sendable {
    /// Read from a CV the person imported, and not changed since.
    case imported
    /// Written by the coach word for word from the person's answer to one of its questions (ADR 0036).
    case answered
    /// A line of a trade's CV that the person confirmed: it keeps its id and its source (ADR 0036).
    case trade(TradeLine)
    /// The profile the app composed from the person's lines, answers and text, which they used and did not change since
    /// (#993).
    case composed
    /// A text of the person's with at least one correction they accepted, as proposed or changed by them (ADR 0047).
    /// The text as they wrote it is in the decision (`TextDecision`).
    case corrected
}

/// The place of one value of a CV.
public enum ValuePlace: Hashable, Sendable {
    case personal(PersonalField)
    /// A value of the entry with this id.
    case entry(EntryField, EntryID)
    /// An interest, by its text: the list keeps no two equal.
    case interest(String)

    /// Whether the place names a value the sections have.
    func isInside(_ sections: CVSections) -> Bool {
        switch self {
        case .personal: true
        case .entry(let field, let id): field.value(in: sections, id: id) != nil
        case .interest(let text): sections.interests.contains(text)
        }
    }

    /// Whether the value at this place is still there, unchanged, when the sections change from `old` to `new`.
    func holdsItsValue(from old: CVSections, to new: CVSections) -> Bool {
        switch self {
        case .personal: return true
        case .entry(let field, let id):
            guard let value = field.value(in: new, id: id) else { return false }
            return field.value(in: old, id: id) == value
        case .interest(let text): return new.interests.contains(text)
        }
    }
}

/// A detail of the person that can carry a mark.
public enum PersonalField: Hashable, Sendable, CaseIterable {
    case fullName, professionalTitle, email, phone, location, website, summary

    func value(of details: PersonalDetails) -> AnyHashable {
        switch self {
        case .fullName: details.fullName
        case .professionalTitle: details.professionalTitle
        case .email: details.email
        case .phone: details.phone
        case .location: details.location
        case .website: details.website
        case .summary: details.summary
        }
    }
}

/// A value of an entry that can carry a mark: the values the import writes (R14).
public enum EntryField: Hashable, Sendable, CaseIterable {
    case experienceRole, experienceCompany, experienceLocation, experiencePeriod, experienceDescription
    case educationDegree, educationSchool, educationPeriod, educationDescription
    case skillName
    case languageName, languageProficiency
    case certificationName, certificationIssuer, certificationIssued, certificationLink, certificationDescription
    case profilePlatform, profileLink

    /// The section the value belongs to.
    package var section: CVSection {
        switch self {
        case .experienceRole, .experienceCompany, .experienceLocation, .experiencePeriod, .experienceDescription: .experiences
        case .educationDegree, .educationSchool, .educationPeriod, .educationDescription: .education
        case .skillName: .skills
        case .languageName, .languageProficiency: .languages
        case .certificationName, .certificationIssuer, .certificationIssued, .certificationLink, .certificationDescription: .certifications
        case .profilePlatform, .profileLink: .profiles
        }
    }

    /// The value of this field in the entry of `sections` with `id`; nil when the field's section has no such entry.
    func value(in sections: CVSections, id: EntryID) -> AnyHashable? {
        func entry<Entry: IdentifiedEntry>(_ entries: [Entry]) -> Entry? { entries.first { $0.id == id } }
        let s = sections
        return switch self {
        case .experienceRole: entry(s.experiences).map { AnyHashable($0.role) }
        case .experienceCompany: entry(s.experiences).map { AnyHashable($0.company) }
        case .experienceLocation: entry(s.experiences).map { AnyHashable($0.location) }
        case .experiencePeriod: entry(s.experiences).map { AnyHashable($0.period) }
        case .experienceDescription: entry(s.experiences).map { AnyHashable($0.description) }
        case .educationDegree: entry(s.education).map { AnyHashable($0.degree) }
        case .educationSchool: entry(s.education).map { AnyHashable($0.school) }
        case .educationPeriod: entry(s.education).map { AnyHashable($0.period) }
        case .educationDescription: entry(s.education).map { AnyHashable($0.description) }
        case .skillName: entry(s.skills).map { AnyHashable($0.name) }
        case .languageName: entry(s.languages).map { AnyHashable($0.language) }
        case .languageProficiency: entry(s.languages).map { AnyHashable($0.proficiency) }
        case .certificationName: entry(s.certifications).map { AnyHashable($0.name) }
        case .certificationIssuer: entry(s.certifications).map { AnyHashable($0.issuer) }
        case .certificationIssued: entry(s.certifications).map { AnyHashable($0.issued) }
        case .certificationLink: entry(s.certifications).map { AnyHashable($0.link) }
        case .certificationDescription: entry(s.certifications).map { AnyHashable($0.description) }
        case .profilePlatform: entry(s.profiles).map { AnyHashable($0.platform) }
        case .profileLink: entry(s.profiles).map { AnyHashable($0.link) }
        }
    }
}

/// A text the import could not place, with the heading it stood under in the imported CV, if any. The text follows the
/// text rule of a multi-line field, the heading that of a single-line one (`TextRules`); nothing is trimmed.
public struct NotPlacedText: Hashable, Sendable {
    public let text: String
    public let heading: String?

    /// Nil for a text of white space only, which is nothing to keep. A heading of white space only is no heading.
    public init?(text: String, heading: String?) {
        let text = TextRules.multiLine(text)
        guard !text.allSatisfy(\.isWhitespace) else { return nil }
        self.text = text
        self.heading = heading.map(TextRules.singleLine).flatMap { $0.allSatisfy(\.isWhitespace) ? nil : $0 }
    }
}

// MARK: - What the draft stores

extension DraftBlock {
    /// Every text the block stores: the texts not placed and their headings, the line and source of a mark of the
    /// coach, every text of the coach's lines (a proposal's or a record's line, source, form and pieces, a record's
    /// written text), the handled lines and the decisions on the person's texts. The save rule counts them in the
    /// limits of one text and of the whole CV (`CV.saveCheck`), and the store's reader caps this same list, so a draft
    /// saved within the limits always reads back.
    package var storedTexts: [String] {
        var texts = notPlaced.flatMap { [$0.text] + [$0.heading].compactMap { $0 } }
        for case .trade(let line) in origins.values { texts += [line.id.value, line.source] }
        texts += proposals.flatMap(\.storedTexts) + records.flatMap { $0.proposal.storedTexts + [$0.text] }
        return texts + handled.map(\.value) + decisions.flatMap(\.storedTexts)
    }

    /// The length of every list the block stores, each counted as a section: the texts not placed, the proposals, the
    /// records, the handled lines, the decisions and the pieces of each line. The marks are not one: each names a value
    /// of the CV.
    package var storedCounts: [Int] {
        [notPlaced.count, proposals.count, records.count, handled.count, decisions.count]
            + proposals.map(\.pieces.count) + records.map(\.proposal.pieces.count)
    }
}

/// Why a draft block was refused.
public enum DraftError: Error, Equatable, Sendable {
    /// A mark, a proposal or a record names an entry the CV does not have.
    case placeOutsideSections
    /// Two of the coach's lines, proposed, recorded or handled, have the same line: a line is proposed, confirmed or
    /// handled once.
    case lineTwice
    /// A record's line is not in the content at its place.
    case recordNotHeld
    /// A decision's text is not one of the person's in the content at its place.
    case decisionNotHeld
}
