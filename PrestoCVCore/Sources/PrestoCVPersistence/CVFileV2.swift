import Foundation
import PrestoCVDomain

/// The stored form of a CV, schema 2: schema 1 (`CVFileV1`) with an id on every entry of a section, and the marks of
/// the draft naming an entry by its id (ADR 0045, R12). It is what the app writes. Its values are stored and checked as
/// in schema 1; an id must lie between 1 and `EntryID.maxNumber`, and no two entries of the CV share one.
///
/// The projects (#851) joined schema 2 as an optional key, as the draft block joined schema 1: absent when the CV has
/// none, so a CV without projects is written as before, and a file written before them is read as it is. An empty
/// list and a null are refused, so that each CV has one stored form (ADR 0045, amended).
///
/// Schema 3 is schema 2 in which a language may have no `proficiency` key: the person did not state its level
/// (ADR 0052). It is written only for a CV that holds such a language, so that a build that knows schema 2 at most
/// still opens every other CV, and one it cannot read is to it a file of a newer build, never a damaged one.
///
/// The envelope stays frozen: `schemaVersion` is a top-level integer, and so is the draft's `version`, which every
/// later addition to the draft raises. The draft is written in version 2, with the coach's proposals, the records of
/// confirmed lines and the handled lines (#871); a draft of version 1, as 1.1, 1.1.1 and the test builds before it
/// wrote, is read and written back as version 2 at the next save.
struct CVFileV2: Codable, Equatable {
    static let version = 2
    /// The version written where a language has no level.
    static let supportedVersion = 3
    typealias Invalid = CVFileV1.Invalid

    let schemaVersion: Int
    let id: UUID
    let revision: Int
    let createdAt: Date, updatedAt: Date
    let title: String
    let personal: CVFileV1.PersonalV1
    let experiences: [Identified<CVFileV1.ExperienceV1>]
    let education: [Identified<CVFileV1.EducationV1>]
    let skills: [Identified<CVFileV1.SkillV1>]
    let languages: [Identified<LanguageV3>]
    let certifications: [Identified<CVFileV1.CertificationV1>]
    let profiles: [Identified<CVFileV1.ProfileV1>]
    /// Absent when the CV has no projects; never empty, never null.
    let projects: [Identified<ProjectV2>]?
    let interests: [String]
    let design: CVFileV1.DesignV1?
    let language: String?
    /// Absent when the CV has no draft.
    let draft: DraftV2?

    /// An entry of a section and its id, stored as one object: `id` beside the entry's values.
    struct Identified<Body: Codable & Equatable>: Codable, Equatable {
        let id: Int
        let body: Body

        init(id: Int, body: Body) { self.id = id; self.body = body }

        private enum Key: String, CodingKey { case id }

        init(from decoder: any Decoder) throws {
            id = try decoder.container(keyedBy: Key.self).decode(Int.self, forKey: .id)
            body = try Body(from: decoder)
        }

        func encode(to encoder: any Encoder) throws {
            try body.encode(to: encoder)
            var container = encoder.container(keyedBy: Key.self)
            try container.encode(id, forKey: .id)
        }
    }

    /// A language (`LanguageSkill`), stored as in schema 1; with no level, which schema 3 alone allows, the key is
    /// absent. A present key must hold a level: a null is not a second form of none, as with `projects`.
    struct LanguageV3: Codable, Equatable {
        let language: String, proficiency: String?

        init(language: String, proficiency: String?) { self.language = language; self.proficiency = proficiency }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            language = try c.decode(String.self, forKey: .language)
            proficiency = try c.contains(.proficiency) ? c.decode(String.self, forKey: .proficiency) : nil
        }
    }

    /// A project (`Project`). Its period is stored as an experience's is, and its technologies as the interests are:
    /// each already in the form the list rule leaves it.
    struct ProjectV2: Codable, Equatable {
        let name: String
        let link: String?
        let description: String
        let start: CVFileV1.DateV1?, end: CVFileV1.DateV1?
        let current: Bool
        let technologies: [String]
    }

    /// The draft block (`DraftBlock`), version 2 since the coach's lines (#871). Version 3 (#993) is version 2 with
    /// what a composed profile leaves (`CV.draftIsOfAComposedProfile`): the origin `composed`, and a record whose line
    /// stands in the summary as a sentence. It is written only where the draft has one of them, so that a build that
    /// knows version 2 at most still opens every other CV. Version 4 (#993) is version 3 with what the person decided
    /// on their own texts: the list `decisions`, and the origin `corrected`. It too is written only where the draft has
    /// one of them (`CV.draftHoldsDecisions`). Its arrays are required; a key this version does not know is read past
    /// and not written again, so a new field needs a new version. Version 1 has no proposals, records or handled lines:
    /// keys of those names in it are read past, as the reader of 1.1.1 read them.
    struct DraftV2: Codable, Equatable {
        static let supportedVersion = 4
        /// The version written where the draft has a composed profile and no decision.
        static let profileVersion = 3
        /// The version written where the draft has neither.
        static let linesVersion = 2
        let version: Int
        let origins: [OriginV2]
        let notPlaced: [CVFileV1.NotPlacedV1]
        let proposals: [ProposalV2]
        let records: [RecordV2]
        /// The ids of the lines the coach never proposes again for this CV (`DraftBlock.handled`).
        let handled: [String]
        /// What the person decided on their texts (`DraftBlock.decisions`); nil, and no key, before version 4.
        let decisions: [DecisionV2]?

        init(version: Int, origins: [OriginV2], notPlaced: [CVFileV1.NotPlacedV1], proposals: [ProposalV2],
             records: [RecordV2], handled: [String], decisions: [DecisionV2]?) {
            self.version = version; self.origins = origins; self.notPlaced = notPlaced
            self.proposals = proposals; self.records = records; self.handled = handled
            self.decisions = decisions
        }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            version = try c.decode(Int.self, forKey: .version)
            origins = try c.decode([OriginV2].self, forKey: .origins)
            notPlaced = try c.decode([CVFileV1.NotPlacedV1].self, forKey: .notPlaced)
            let hasLines = version >= 2
            proposals = hasLines ? try c.decode([ProposalV2].self, forKey: .proposals) : []
            records = hasLines ? try c.decode([RecordV2].self, forKey: .records) : []
            handled = hasLines ? try c.decode([String].self, forKey: .handled) : []
            decisions = version >= 4 ? try c.decode([DecisionV2].self, forKey: .decisions) : nil
        }
    }
    /// A marked value: `field` names it (`personal.fullName`, `experiences.role`, `interests`). `entry` is the id of
    /// the entry for a value of a section, `index` the position of an interest in its list; a detail of the person has
    /// neither.
    struct OriginV2: Codable, Equatable { let field: String, entry: Int?, index: Int?, origin: KindV2 }
    /// An origin: `imported`, `answered`, `composed` and `corrected` alone, `trade` with the line's id and source.
    /// Version 2 has no `composed`, which marks the summary only, and version 3 no `corrected`, which marks the summary
    /// or a description. Version 1 knows `imported` only,
    /// and reads past any other key.
    struct KindV2: Codable, Equatable { let kind: String, line: String?, source: String? }

    /// A line the coach proposes (`LineProposal`): the line, its source and its form's hash, its place (`summary`,
    /// `skills`, or `experiences` with the job's `entry`), its pieces, its label (`answers`, `trade`) and its state
    /// (`open`, `removed`).
    struct ProposalV2: Codable, Equatable {
        let line: String, source: String, form: String, place: String, entry: Int?
        let pieces: [PieceV2]
        let label: String, state: String
    }
    /// A confirmed line (`ConfirmedLine`): the proposal as confirmed, without a state, and the text written.
    struct RecordV2: Codable, Equatable {
        let line: String, source: String, form: String, place: String, entry: Int?
        let pieces: [PieceV2]
        let label: String, text: String
    }
    /// A piece of a line: `text`, or a `slot` (with `one` and `other` for a number) that holds an `answer` or, without
    /// one, is a gap.
    struct PieceV2: Codable, Equatable { let text: String?, slot: String?, one: String?, other: String?, answer: String? }

    /// A decision (`TextDecision`): the `field` of the text and its `entry`, as in a mark, its `line` there from 0, the
    /// text as `written`, the `proposal` if one was decided on, the `text` in the CV, and whether its end is meant.
    struct DecisionV2: Codable, Equatable {
        let field: String, entry: Int?, line: Int
        let written: String, proposal: String?, text: String
        let endMeant: Bool
    }

    // MARK: Coding

    /// As the synthesized decoding, but for `projects`: the synthesized one reads a null as an absent key, which would
    /// give a CV without projects a second stored form. A present key must hold a list, so a null is not a CV file. Nor
    /// is a file of schema 2 with a language that has no level: only schema 3 may leave the key out.
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
        id = try c.decode(UUID.self, forKey: .id)
        revision = try c.decode(Int.self, forKey: .revision)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
        title = try c.decode(String.self, forKey: .title)
        personal = try c.decode(CVFileV1.PersonalV1.self, forKey: .personal)
        experiences = try c.decode([Identified<CVFileV1.ExperienceV1>].self, forKey: .experiences)
        education = try c.decode([Identified<CVFileV1.EducationV1>].self, forKey: .education)
        skills = try c.decode([Identified<CVFileV1.SkillV1>].self, forKey: .skills)
        languages = try c.decode([Identified<LanguageV3>].self, forKey: .languages)
        guard schemaVersion != Self.version || languages.allSatisfy({ $0.body.proficiency != nil }) else {
            throw DecodingError.dataCorruptedError(forKey: .languages, in: c,
                                                   debugDescription: "a language with no level in schema 2")
        }
        certifications = try c.decode([Identified<CVFileV1.CertificationV1>].self, forKey: .certifications)
        profiles = try c.decode([Identified<CVFileV1.ProfileV1>].self, forKey: .profiles)
        projects = try c.contains(.projects) ? c.decode([Identified<ProjectV2>].self, forKey: .projects) : nil
        interests = try c.decode([String].self, forKey: .interests)
        design = try c.decodeIfPresent(CVFileV1.DesignV1.self, forKey: .design)
        language = try c.decodeIfPresent(String.self, forKey: .language)
        draft = try c.decodeIfPresent(DraftV2.self, forKey: .draft)
    }

    static func decode(_ data: Data) throws -> CVFileV2 {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(CVFileV2.self, from: data)
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    // MARK: From the domain

    /// An entry with no id, which a CV never holds, is written with 0, which the read refuses: such a CV is never
    /// written (`FileCVRepository.write`).
    init(_ cv: CV, createdAt: Date, updatedAt: Date) {
        typealias V1 = CVFileV1
        let everyLevelIsGiven = cv.sections.languages.allSatisfy { $0.proficiency != nil }
        schemaVersion = everyLevelIsGiven ? Self.version : Self.supportedVersion
        id = cv.id.raw; revision = cv.revision
        self.createdAt = createdAt; self.updatedAt = updatedAt; title = cv.title
        let p = cv.personal
        personal = V1.PersonalV1(fullName: p.fullName, professionalTitle: p.professionalTitle, email: p.email?.value,
                                 phone: p.phone?.value, location: p.location, website: p.website?.value,
                                 summary: p.summary)
        let s = cv.sections
        func stored<Body>(_ id: EntryID?, _ body: Body) -> Identified<Body> {
            Identified(id: id?.number ?? 0, body: body)
        }
        experiences = s.experiences.map { e in
            let (start, end, current) = Self.stored(e.period)
            return stored(e.id, V1.ExperienceV1(role: e.role, company: e.company, location: e.location,
                                                description: e.description, start: start, end: end, current: current))
        }
        education = s.education.map { e in
            let (start, end, current) = Self.stored(e.period)
            return stored(e.id, V1.EducationV1(degree: e.degree, school: e.school, description: e.description,
                                               start: start, end: end, current: current))
        }
        skills = s.skills.map { stored($0.id, V1.SkillV1(name: $0.name, level: $0.level?.value)) }
        languages = s.languages.map {
            stored($0.id, LanguageV3(language: $0.language, proficiency: $0.proficiency?.rawValue))
        }
        certifications = s.certifications.map {
            stored($0.id, V1.CertificationV1(name: $0.name, issuer: $0.issuer, description: $0.description,
                                             issued: $0.issued.map(Self.stored), link: $0.link?.value))
        }
        profiles = s.profiles.map { stored($0.id, V1.ProfileV1(platform: $0.platform, link: $0.link.value)) }
        let projects = s.projects.map { p in
            let (start, end, current) = Self.stored(p.period)
            return stored(p.id, ProjectV2(name: p.name, link: p.link?.value, description: p.description, start: start,
                                          end: end, current: current, technologies: p.technologies))
        }
        self.projects = projects.isEmpty ? nil : projects
        interests = s.interests
        design = cv.design.map { V1.DesignV1(design: $0.design, palette: $0.palette, fonts: $0.fonts) }
        language = cv.language?.tag
        draft = cv.draft.map { block in
            let origins = block.origins.map { place, origin in
                let (field, entry, index) = Self.stored(place, interests: s.interests)
                return OriginV2(field: field, entry: entry, index: index, origin: Self.stored(origin))
            }
            func order(_ o: OriginV2) -> (String, Int, Int) { (o.field, o.entry ?? -1, o.index ?? -1) }
            let version = cv.draftHoldsDecisions ? DraftV2.supportedVersion
                : cv.draftIsOfAComposedProfile ? DraftV2.profileVersion : DraftV2.linesVersion
            let decisions = block.decisions.map { decision in
                let (field, entry, _) = Self.stored(decision.place, interests: s.interests)
                return DecisionV2(field: field, entry: entry, line: decision.line, written: decision.written,
                                  proposal: decision.proposal, text: decision.text, endMeant: decision.isEndMeant)
            }
            return DraftV2(version: version, origins: origins.sorted { order($0) < order($1) },
                           notPlaced: block.notPlaced.map { V1.NotPlacedV1(text: $0.text, heading: $0.heading) },
                           proposals: block.proposals.map(ProposalV2.init), records: block.records.map(RecordV2.init),
                           handled: block.handled.map(\.value),
                           decisions: version == DraftV2.supportedVersion ? decisions : nil)
        }
    }

    static func stored(_ origin: ValueOrigin) -> KindV2 {
        switch origin {
        case .imported: KindV2(kind: "imported", line: nil, source: nil)
        case .answered: KindV2(kind: "answered", line: nil, source: nil)
        case .trade(let line): KindV2(kind: "trade", line: line.id.value, source: line.source)
        case .composed: KindV2(kind: "composed", line: nil, source: nil)
        case .corrected: KindV2(kind: "corrected", line: nil, source: nil)
        }
    }

    static func stored(_ date: PartialDate) -> CVFileV1.DateV1 { CVFileV1.DateV1(year: date.year, month: date.month) }

    /// A period as its start, its end date and whether it is current. An ended period with no end date is stored with
    /// neither, and `current` false.
    static func stored(_ period: Period?) -> (CVFileV1.DateV1?, CVFileV1.DateV1?, Bool) {
        guard let period else { return (nil, nil, false) }
        switch period.end {
        case .current: return (stored(period.start), nil, true)
        case .date(let end): return (stored(period.start), stored(end), false)
        case .unknown: return (stored(period.start), nil, false)
        }
    }

    /// The stored name of a place's field, the id of its entry, and the position of its interest. An interest the list
    /// does not hold, which a CV's draft never marks, has no position, which the read refuses.
    static func stored(_ place: ValuePlace, interests: [String]) -> (field: String, entry: Int?, index: Int?) {
        switch place {
        case .personal(let field): ("personal." + CVFileV1.key(field), nil, nil)
        case .entry(let field, let id): (CVFileV1.key(field), id.number, nil)
        case .interest(let text): (CVFileV1.interestsKey, nil, interests.firstIndex(of: text))
        }
    }

    // MARK: To the domain

    func toDomain() throws(Invalid) -> CV {
        guard (Self.version...Self.supportedVersion).contains(schemaVersion) else { throw Invalid(reason: "version") }
        // The values are those of schema 1, checked the same way; the languages and the projects are read apart.
        let content = try CVFileV1(
            schemaVersion: CVFileV1.version, id: id, revision: revision, createdAt: createdAt, updatedAt: updatedAt,
            title: title, personal: personal, experiences: experiences.map(\.body), education: education.map(\.body),
            skills: skills.map(\.body), languages: [], certifications: certifications.map(\.body),
            profiles: profiles.map(\.body), interests: interests, design: design, language: language, draft: nil
        ).toDomain()
        var sections = content.sections
        sections.languages = try readLanguages()
        sections.projects = try readProjects()
        var seen = Set<EntryID>()
        try Self.identify(&sections.experiences, by: experiences, seen: &seen)
        try Self.identify(&sections.education, by: education, seen: &seen)
        try Self.identify(&sections.skills, by: skills, seen: &seen)
        try Self.identify(&sections.languages, by: languages, seen: &seen)
        try Self.identify(&sections.certifications, by: certifications, seen: &seen)
        try Self.identify(&sections.profiles, by: profiles, seen: &seen)
        try Self.identify(&sections.projects, by: projects ?? [], seen: &seen)
        var cv = CV(id: content.id, revision: content.revision, createdAt: content.createdAt,
                    updatedAt: content.updatedAt, title: content.title, personal: content.personal, sections: sections,
                    design: content.design, language: content.language)
        if let draft {
            let block = try draft.toDomain(interests: interests)
            // The caps of every text and list of the file, on the very texts and lists the save rule counts, so that
            // every draft saved within the save limits reads back
            try CVFileV1.checkCaps(texts: block.storedTexts, counts: block.storedCounts)
            try CVFileV1.setDraft(block, of: &cv)
            // The mark is checked with the origins, so what is left to refuse is a record that stands as a sentence
            guard draft.version >= DraftV2.profileVersion || !cv.draftIsOfAComposedProfile
            else { throw Invalid(reason: "draft record") }
        }
        return cv
    }

    /// Gives each entry the id stored with it: a number out of bounds, or one another entry of the CV has, is corrupt.
    private static func identify<Entry: IdentifiedEntry, Body>(_ entries: inout [Entry], by stored: [Identified<Body>],
                                                                seen: inout Set<EntryID>) throws(Invalid) {
        for index in entries.indices {
            guard let id = EntryID(stored[index].id) else { throw Invalid(reason: "entry id") }
            guard seen.insert(id).inserted else { throw Invalid(reason: "entry id taken") }
            entries[index].id = id
        }
    }

    /// The languages of the file, within the caps of every text and list of the file, each level one the domain knows
    /// or none. Their ids are given by `identify`.
    private func readLanguages() throws(Invalid) -> [LanguageSkill] {
        let bodies = languages.map(\.body)
        try CVFileV1.checkCaps(texts: bodies.flatMap { [$0.language] + [$0.proficiency].compactMap { $0 } },
                               counts: [bodies.count])
        return try bodies.map { stored throws(Invalid) in
            LanguageSkill(language: stored.language, proficiency: try stored.proficiency.map(CVFileV1.proficiency))
        }
    }

    /// The projects of the file, each value in the form its value object gives it, within the caps of every text and
    /// list of the file; none when the key is absent. Their ids are given by `identify`.
    private func readProjects() throws(Invalid) -> [Project] {
        guard let projects else { return [] }
        guard !projects.isEmpty else { throw Invalid(reason: "projects empty") }
        let bodies = projects.map(\.body)
        try CVFileV1.checkCaps(
            texts: bodies.flatMap { [$0.name, $0.description] + [$0.link].compactMap { $0 } + $0.technologies },
            counts: [bodies.count] + bodies.map(\.technologies.count))
        return try bodies.map { p throws(Invalid) in
            let link = try CVFileV1.canonical(p.link, WebLink.init, \.value, "project link")
            let period = try CVFileV1.period(p.start, p.end, p.current, "project")
            // A stored list must already follow the list rule, as the interests (`CVFileV1`)
            guard CVSections.canonicalInterests(p.technologies, cleaningText: false) == p.technologies else {
                throw Invalid(reason: "project technologies")
            }
            return Project(name: p.name, link: link, period: period, description: p.description,
                           technologies: p.technologies)
        }
    }
}

extension CVFileV2.DraftV2 {
    /// The block as the domain holds it, checked value by value: the marks and the texts not placed as version 1 checks
    /// them, then each proposal, each record, each handled line and each decision. Whether each entry it names is in
    /// the CV, each line once and the text of each record and decision in the content is the domain's check
    /// (`CV.setDraft`).
    func toDomain(interests: [String]) throws(CVFileV1.Invalid) -> DraftBlock {
        let version = version
        let block = try CVFileV1.block(
            version: version, supported: 1...Self.supportedVersion, origins: origins, notPlaced: notPlaced,
            holdsLines: !proposals.isEmpty || !records.isEmpty || !handled.isEmpty || decisions?.isEmpty == false,
            origin: { record throws(CVFileV1.Invalid) in try Self.origin(record, version: version) },
            place: { record throws(CVFileV1.Invalid) in try Self.place(record, interests: interests) })
        var lines: [LineProposal] = []
        for stored in proposals {
            guard let state = Self.states[stored.state] else { throw CVFileV1.Invalid(reason: "draft proposal") }
            lines.append(try Self.proposal(line: stored.line, source: stored.source, form: stored.form, place: stored.place,
                                           entry: stored.entry, pieces: stored.pieces, label: stored.label, state: state))
        }
        var confirmed: [ConfirmedLine] = []
        for stored in records {
            let proposal = try Self.proposal(line: stored.line, source: stored.source, form: stored.form, place: stored.place,
                                             entry: stored.entry, pieces: stored.pieces, label: stored.label, state: .open)
            // The stored text is what was written: one line, its gaps answered, never compared with what it prints now
            guard let record = ConfirmedLine(proposal: proposal, written: stored.text) else {
                throw CVFileV1.Invalid(reason: "draft record")
            }
            confirmed.append(record)
        }
        var handledLines: [LineID] = []
        for stored in handled {
            guard let id = LineID(stored) else { throw CVFileV1.Invalid(reason: "draft handled line") }
            handledLines.append(id)
        }
        var decided: [TextDecision] = []
        for stored in decisions ?? [] {
            let place = try Self.place(CVFileV2.OriginV2(field: stored.field, entry: stored.entry, index: nil,
                                                         origin: CVFileV2.stored(.corrected)), interests: interests)
            guard let decision = TextDecision(place: place, line: stored.line, written: stored.written,
                                              proposal: stored.proposal, text: stored.text,
                                              isEndMeant: stored.endMeant) else {
                throw CVFileV1.Invalid(reason: "draft decision")
            }
            decided.append(decision)
        }
        return DraftBlock(origins: block.marks, notPlaced: block.notPlaced, proposals: lines, records: confirmed,
                          handled: handledLines, decisions: decided)
    }

    /// The stored origin of a mark: version 1 knows the import's only, version 2 also the coach's, version 3 also a
    /// composed profile's, on the summary alone, version 4 also a correction's, on a text of the person's; each with
    /// only its own values.
    private static func origin(_ record: CVFileV2.OriginV2, version: Int) throws(CVFileV1.Invalid) -> ValueOrigin {
        let stored = record.origin
        let invalid = CVFileV1.Invalid(reason: "draft origin")
        if version == 1 {
            guard let origin = CVFileV1.origin(stored.kind) else { throw invalid }
            return origin
        }
        switch (stored.kind, stored.line, stored.source) {
        case ("imported", nil, nil): return .imported
        case ("answered", nil, nil): return .answered
        case ("trade", let line?, let source?):
            guard let id = LineID(line), let tradeLine = TradeLine(id: id, source: source) else { throw invalid }
            return .trade(tradeLine)
        case ("composed", nil, nil) where version >= 3 && CVFileV1.personalFields[record.field] == .summary:
            return .composed
        case ("corrected", nil, nil) where version >= 4 && holdsOwnTexts(record.field):
            return .corrected
        default: throw invalid
        }
    }

    /// Whether `field` is one whose texts can be corrected.
    private static func holdsOwnTexts(_ field: String) -> Bool {
        if let personal = CVFileV1.personalFields[field] { return ValuePlace.personal(personal).holdsOwnTexts }
        guard let field = CVFileV1.entryFields[field], let any = EntryID(1) else { return false }
        return ValuePlace.entry(field, any).holdsOwnTexts
    }

    static let labels: [String: ProposalLabel] = ["answers": .fromAnswers, "trade": .typicalOfTheTrade]
    static let states: [String: ProposalState] = ["open": .open, "removed": .removed]

    /// A stored line of the coach, each value as its value object makes it: a line, a source or a hash it refuses, a
    /// label it does not know or a piece of no known shape is "draft proposal"; a place it does not know, or an entry
    /// where none is due or missing where one is, is "draft place".
    private static func proposal(line: String, source: String, form: String, place: String, entry: Int?,
                                 pieces: [CVFileV2.PieceV2], label: String, state: ProposalState) throws(CVFileV1.Invalid)
        -> LineProposal {
        let invalid = CVFileV1.Invalid(reason: "draft proposal")
        guard let id = LineID(line), let tradeLine = TradeLine(id: id, source: source), let hash = FormHash(form),
              let label = labels[label] else { throw invalid }
        var domainPieces: [ProposalPiece] = []
        for piece in pieces {
            guard let domainPiece = piece.toDomain() else { throw invalid }
            domainPieces.append(domainPiece)
        }
        let place = try Self.place(place, entry: entry)
        guard let proposal = LineProposal(line: tradeLine, form: hash, place: place, pieces: domainPieces, label: label,
                                          state: state) else { throw invalid }
        return proposal
    }

    /// A stored place of a line: the summary and the skills have no entry, a job has its id.
    private static func place(_ name: String, entry: Int?) throws(CVFileV1.Invalid) -> ProposalPlace {
        switch (name, entry) {
        case ("summary", nil): return .summary
        case ("skills", nil): return .skills
        case ("experiences", let number?):
            guard let id = EntryID(number) else { throw CVFileV1.Invalid(reason: "draft place") }
            return .experience(id)
        default: throw CVFileV1.Invalid(reason: "draft place")
        }
    }

    /// A stored mark as a place: a detail of the person has neither an entry nor a position, a value of an entry has
    /// the entry's id only, an interest its position only.
    private static func place(_ record: CVFileV2.OriginV2, interests: [String]) throws(CVFileV1.Invalid) -> ValuePlace {
        typealias Invalid = CVFileV1.Invalid
        if let personal = CVFileV1.personalFields[record.field] {
            guard record.entry == nil, record.index == nil else { throw Invalid(reason: "draft place") }
            return .personal(personal)
        }
        if let field = CVFileV1.entryFields[record.field] {
            guard record.index == nil, let number = record.entry, let id = EntryID(number) else {
                throw Invalid(reason: "draft place")
            }
            return .entry(field, id)
        }
        guard record.field == CVFileV1.interestsKey else { throw Invalid(reason: "draft field") }
        guard record.entry == nil, let index = record.index, interests.indices.contains(index) else {
            throw Invalid(reason: "draft place")
        }
        return .interest(interests[index])
    }
}

// MARK: The coach's lines

extension CVFileV2.ProposalV2 {
    init(_ proposal: LineProposal) {
        let (place, entry) = CVFileV2.stored(proposal.place)
        self.init(line: proposal.line.id.value, source: proposal.line.source, form: proposal.form.hex, place: place,
                  entry: entry, pieces: proposal.pieces.map(CVFileV2.PieceV2.init), label: CVFileV2.stored(proposal.label),
                  state: proposal.state == .open ? "open" : "removed")
    }
}

extension CVFileV2.RecordV2 {
    init(_ record: ConfirmedLine) {
        let proposal = record.proposal
        let (place, entry) = CVFileV2.stored(proposal.place)
        self.init(line: proposal.line.id.value, source: proposal.line.source, form: proposal.form.hex, place: place,
                  entry: entry, pieces: proposal.pieces.map(CVFileV2.PieceV2.init), label: CVFileV2.stored(proposal.label),
                  text: record.text)
    }
}

extension CVFileV2.PieceV2 {
    init(_ piece: ProposalPiece) {
        switch piece {
        case .text(let words): self.init(text: words, slot: nil, one: nil, other: nil, answer: nil)
        case .gap(let slot): self.init(slot, answer: nil)
        case .answer(let slot, let value): self.init(slot, answer: value)
        }
    }

    private init(_ slot: LineSlot, answer: String?) {
        switch slot {
        case .plain(let token): self.init(text: nil, slot: token, one: nil, other: nil, answer: answer)
        case .counted(let token, let one, let other): self.init(text: nil, slot: token, one: one, other: other, answer: answer)
        }
    }

    /// The piece: words alone, or a slot with both nouns or neither and an answer or none; nil for any other shape.
    func toDomain() -> ProposalPiece? {
        switch (text, slot) {
        case (let words?, nil):
            guard one == nil, other == nil, answer == nil else { return nil }
            return .text(words)
        case (nil, let token?):
            let slot: LineSlot
            switch (one, other) {
            case (nil, nil): slot = .plain(token)
            case (let one?, let other?): slot = .counted(token, one: one, other: other)
            default: return nil
            }
            return answer.map { .answer(slot, $0) } ?? .gap(slot)
        default:
            return nil
        }
    }
}

extension CVFileV2 {
    /// A place of a line as stored: its name, and the job's id for a line of a job.
    static func stored(_ place: ProposalPlace) -> (place: String, entry: Int?) {
        switch place {
        case .summary: ("summary", nil)
        case .experience(let id): ("experiences", id.number)
        case .skills: ("skills", nil)
        }
    }

    static func stored(_ label: ProposalLabel) -> String {
        switch label {
        case .fromAnswers: "answers"
        case .typicalOfTheTrade: "trade"
        }
    }
}
