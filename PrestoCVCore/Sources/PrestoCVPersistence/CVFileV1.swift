import Foundation
import PrestoCVDomain

/// The stored form of a CV, schema 1: a DTO separate from the domain (ADR 0009, R12), written by the app up to 1.1.1.
/// It is only read now: schema 2 (`CVFileV2`) is written, and a file of schema 1 becomes one at its next save
/// (ADR 0045). Its entries have no ids, so reading one numbers them, and moves the marks of its draft from positions to
/// those ids.
///
/// Decoding is strict: required fields are required, sizes are capped, and every value must be in the canonical, valid
/// form its value object produces. A file is never normalised or defaulted on read. The envelope is frozen:
/// `schemaVersion` is a top-level integer in every version, and so is the `version` of the draft block, which every
/// later addition to the draft raises (`StoredCVFile` reads both before decoding).
struct CVFileV1: Decodable, Equatable {
    static let version = 1
    /// The caps of every file, in either schema: a text within the characters of one text of a CV, the save rule's
    /// own number (`CVLimits.maxTextCharacters`), and a list within 500 items, above every limit of a section or of a
    /// list of the draft (`CVLimits.maxEntriesPerSection`). So every CV the save rule takes reads back, and a file
    /// above the save limits but within these still opens (R6).
    static let maxText = CVLimits.maxTextCharacters, maxItems = 500

    let schemaVersion: Int
    let id: UUID
    let revision: Int
    let createdAt: Date, updatedAt: Date
    let title: String
    let personal: PersonalV1
    let experiences: [ExperienceV1]
    let education: [EducationV1]
    let skills: [SkillV1]
    let languages: [LanguageV1]
    let certifications: [CertificationV1]
    let profiles: [ProfileV1]
    let interests: [String]
    let design: DesignV1?
    let language: String?
    /// Absent when the CV has no draft.
    let draft: DraftV1?

    struct PersonalV1: Codable, Equatable {
        let fullName: String, professionalTitle: String, email: String?, phone: String?, location: String, website: String?, summary: String
    }
    struct DateV1: Codable, Equatable { let year: Int, month: Int? }
    struct ExperienceV1: Codable, Equatable {
        let role: String, company: String, location: String, description: String, start: DateV1?, end: DateV1?, current: Bool
    }
    struct EducationV1: Codable, Equatable {
        let degree: String, school: String, description: String, start: DateV1?, end: DateV1?, current: Bool
    }
    struct SkillV1: Codable, Equatable { let name: String, level: Int? }
    struct LanguageV1: Decodable, Equatable { let language: String, proficiency: String }
    struct CertificationV1: Codable, Equatable { let name: String, issuer: String, description: String, issued: DateV1?, link: String? }
    struct ProfileV1: Codable, Equatable { let platform: String, link: String }
    struct DesignV1: Codable, Equatable { let design: String, palette: String?, fonts: String? }

    /// The draft block (`DraftBlock`). Its arrays are required; a key this version does not know is read past and not
    /// written again, so a new field needs a new version.
    struct DraftV1: Decodable, Equatable {
        static let supportedVersion = 1
        let version: Int
        let origins: [OriginV1]
        let notPlaced: [NotPlacedV1]
    }
    /// A marked value: `field` names it (`personal.fullName`, `experiences.role`, `interests`), `entry` is its position
    /// in its section and absent for a detail of the person.
    struct OriginV1: Decodable, Equatable { let field: String, entry: Int?, origin: KindV1 }
    /// An origin, an object with a `kind` so that a later origin adds its own values beside it.
    struct KindV1: Codable, Equatable { let kind: String }
    struct NotPlacedV1: Codable, Equatable { let text: String, heading: String? }

    struct Invalid: Error, Equatable { let reason: String }

    // MARK: Coding

    static func decode(_ data: Data) throws -> CVFileV1 {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(CVFileV1.self, from: data)
    }

    // MARK: To the domain

    func toDomain() throws(Invalid) -> CV {
        guard schemaVersion == Self.version else { throw Invalid(reason: "version") }
        guard (1...Int(Int32.max)).contains(revision) else { throw Invalid(reason: "revision") }   // no overflow on +1
        try checkSizes()
        let details = PersonalDetails(
            fullName: personal.fullName, professionalTitle: personal.professionalTitle,
            email: try Self.canonical(personal.email, EmailAddress.init, \.value, "email"),
            phone: try Self.canonical(personal.phone, PhoneNumber.init, \.value, "phone"),
            location: personal.location,
            website: try Self.canonical(personal.website, WebLink.init, \.value, "website"),
            summary: personal.summary)
        var sections = CVSections()
        for e in experiences {
            sections.experiences.append(Experience(role: e.role, company: e.company, location: e.location,
                                                   period: try Self.period(e.start, e.end, e.current, "experience"), description: e.description))
        }
        for e in education {
            sections.education.append(Education(degree: e.degree, school: e.school,
                                                 period: try Self.period(e.start, e.end, e.current, "education"), description: e.description))
        }
        for s in skills {
            var level: SkillLevel?
            if let raw = s.level {
                guard let valid = SkillLevel(raw) else { throw Invalid(reason: "skill level \(raw)") }
                level = valid
            }
            sections.skills.append(Skill(name: s.name, level: level))
        }
        for l in languages {
            sections.languages.append(LanguageSkill(language: l.language,
                                                    proficiency: try Self.proficiency(l.proficiency)))
        }
        for c in certifications {
            var issued: PartialDate?
            if let date = c.issued {
                guard let valid = PartialDate(year: date.year, month: date.month) else { throw Invalid(reason: "certification date") }
                issued = valid
            }
            sections.certifications.append(Certification(name: c.name, issuer: c.issuer, issued: issued,
                                                         link: try Self.canonical(c.link, WebLink.init, \.value, "certification link"),
                                                         description: c.description))
        }
        for p in profiles {
            guard let link = try Self.canonical(p.link, WebLink.init, \.value, "profile link") else { throw Invalid(reason: "profile link") }
            sections.profiles.append(ProfileLink(platform: p.platform, link: link))
        }
        // A stored list must already follow the list rule; the text rule then cleans, merges or drops entries without a word.
        guard CVSections.canonicalInterests(interests, cleaningText: false) == interests else { throw Invalid(reason: "interests") }
        sections.setInterests(interests)
        var choice: DesignChoice?
        if let d = design {
            guard let valid = DesignChoice(design: d.design, palette: d.palette, fonts: d.fonts) else { throw Invalid(reason: "design") }
            choice = valid
        }
        var cv = CV(id: CVID(id), revision: revision, createdAt: createdAt, updatedAt: updatedAt, title: title, personal: details,
                    sections: sections, design: choice,
                    language: try Self.canonical(language, DocumentLanguage.init, \.tag, "language"))
        if let draft {
            // The CV has numbered the entries, section by section in order: each mark moves to the id at its position.
            try Self.setDraft(try draft.toDomain(in: cv.sections), of: &cv)
        }
        return cv
    }

    /// Sets the draft read from a file on `cv`; a place the CV does not have, a line twice or a record of a line the
    /// content does not hold is corrupt.
    static func setDraft(_ block: DraftBlock, of cv: inout CV) throws(Invalid) {
        do throws(DraftError) { try cv.setDraft(block) } catch {
            switch error {
            case .placeOutsideSections: throw Invalid(reason: "draft place")
            case .lineTwice: throw Invalid(reason: "draft duplicate line")
            case .recordNotHeld: throw Invalid(reason: "draft record")
            case .decisionNotHeld: throw Invalid(reason: "draft decision")
            }
        }
    }

    /// A stored value is exactly what its value object produces from it. Schema 2 reads its projects with it too.
    static func canonical<T>(_ raw: String?, _ make: (String) -> T?, _ value: (T) -> String,
                             _ field: String) throws(Invalid) -> T? {
        guard let raw else { return nil }
        guard let parsed = make(raw), value(parsed) == raw else { throw Invalid(reason: field) }
        return parsed
    }

    /// A stored level is one the domain knows. Schemas 2 and 3 read theirs with it too.
    static func proficiency(_ raw: String) throws(Invalid) -> LanguageProficiency {
        guard let level = LanguageProficiency(rawValue: raw) else { throw Invalid(reason: "proficiency") }
        return level
    }

    /// `Period.make` is the one period rule; every stored combination is a period, no period, or corrupt. Schema 2
    /// reads its projects with it too.
    static func period(_ start: DateV1?, _ end: DateV1?, _ current: Bool, _ field: String) throws(Invalid) -> Period? {
        do throws(PeriodError) {
            return try Period.make(start: start.map { ($0.year, $0.month) }, end: end.map { ($0.year, $0.month) }, current: current)
        } catch {
            throw Invalid(reason: "\(field) period: \(error)")
        }
    }

    private func checkSizes() throws(Invalid) {
        var texts: [String] = [title, personal.fullName, personal.professionalTitle, personal.location, personal.summary]
        texts += [personal.email, personal.phone, personal.website, language, design?.design, design?.palette, design?.fonts].compactMap { $0 }
        texts += experiences.flatMap { [$0.role, $0.company, $0.location, $0.description] }
        texts += education.flatMap { [$0.degree, $0.school, $0.description] }
        texts += skills.map(\.name)
        texts += languages.flatMap { [$0.language, $0.proficiency] }
        texts += certifications.flatMap { [$0.name, $0.issuer, $0.description] } + certifications.compactMap(\.link)
        texts += profiles.flatMap { [$0.platform, $0.link] }
        texts += interests
        texts += (draft?.notPlaced ?? []).flatMap { [$0.text] + [$0.heading].compactMap { $0 } }
        let counts = [experiences.count, education.count, skills.count, languages.count, certifications.count, profiles.count, interests.count,
                      draft?.notPlaced.count ?? 0]
        try Self.checkCaps(texts: texts, counts: counts)
    }

    /// Every text within `maxText` characters and every list within `maxItems` items, or the file is corrupt: the
    /// caps of every file, in either schema.
    static func checkCaps(texts: [String], counts: [Int]) throws(Invalid) {
        guard texts.allSatisfy({ $0.count <= maxText }), counts.allSatisfy({ $0 <= maxItems }) else {
            throw Invalid(reason: "size limits")
        }
    }
}

// MARK: The draft block

extension CVFileV1 {
    /// The stored name of an entry's field is named after the section's key in the file, and so is that of an
    /// interest; a detail of the person is named after `personal`.
    static let interestsKey = "interests"

    static func key(_ field: PersonalField) -> String {
        switch field {
        case .fullName: "fullName"
        case .professionalTitle: "professionalTitle"
        case .email: "email"
        case .phone: "phone"
        case .location: "location"
        case .website: "website"
        case .summary: "summary"
        }
    }

    static func key(_ field: EntryField) -> String {
        switch field {
        case .experienceRole: "experiences.role"
        case .experienceCompany: "experiences.company"
        case .experienceLocation: "experiences.location"
        case .experiencePeriod: "experiences.period"
        case .experienceDescription: "experiences.description"
        case .educationDegree: "education.degree"
        case .educationSchool: "education.school"
        case .educationPeriod: "education.period"
        case .educationDescription: "education.description"
        case .skillName: "skills.name"
        case .languageName: "languages.language"
        case .languageProficiency: "languages.proficiency"
        case .certificationName: "certifications.name"
        case .certificationIssuer: "certifications.issuer"
        case .certificationIssued: "certifications.issued"
        case .certificationLink: "certifications.link"
        case .certificationDescription: "certifications.description"
        case .profilePlatform: "profiles.platform"
        case .profileLink: "profiles.link"
        }
    }

    static let personalFields = Dictionary(
        uniqueKeysWithValues: PersonalField.allCases.map { ("personal." + key($0), $0) }
    )
    static let entryFields = Dictionary(uniqueKeysWithValues: EntryField.allCases.map { (key($0), $0) })

    /// The origin a draft block of version 1 stores as `kind`: version 1 knows only the import's.
    static func origin(_ kind: String) -> ValueOrigin? { kind == "imported" ? .imported : nil }

    /// The marks and texts of a stored draft block, checked in the order of the reader of 1.1.1, which both schemas
    /// keep: the version, then each mark (its place as `place` reads it, its origin as `origin` reads it, no place
    /// twice), then the texts not placed. `holdsLines` says whether the block also holds the coach's lines, so that it is
    /// not empty.
    static func block<Record, Place: Hashable>(
        version: Int, supported: ClosedRange<Int>, origins records: [Record], notPlaced: [NotPlacedV1], holdsLines: Bool,
        origin: (Record) throws(Invalid) -> ValueOrigin, place: (Record) throws(Invalid) -> Place
    ) throws(Invalid) -> (marks: [Place: ValueOrigin], notPlaced: [NotPlacedText]) {
        guard supported.contains(version) else { throw Invalid(reason: "draft version") }
        guard !records.isEmpty || !notPlaced.isEmpty || holdsLines else { throw Invalid(reason: "draft empty") }
        var marks: [Place: ValueOrigin] = [:]
        for record in records {
            let place = try place(record)
            let origin = try origin(record)
            guard marks.updateValue(origin, forKey: place) == nil else { throw Invalid(reason: "draft duplicate place") }
        }
        return (marks, try Self.notPlaced(notPlaced))
    }

    /// The texts the import could not place, checked one by one: each is stored as the text rule leaves it.
    static func notPlaced(_ stored: [NotPlacedV1]) throws(Invalid) -> [NotPlacedText] {
        var texts: [NotPlacedText] = []
        for stored in stored {
            guard let text = NotPlacedText(text: stored.text, heading: stored.heading), text.text == stored.text,
                  text.heading == stored.heading else {
                throw Invalid(reason: "draft not-placed text")
            }
            texts.append(text)
        }
        return texts
    }
}

extension CVFileV1.DraftV1 {
    /// A mark's place as schema 1 stores it: a detail of the person, or a field and a position in its section.
    private enum StoredPlace: Hashable {
        case personal(PersonalField)
        case entry(EntryField, Int)
        case interest(Int)
    }

    /// The block as the domain holds it, checked value by value, then each mark moved from its position in `sections`
    /// to the id of the entry there or to the interest's text. A position outside its section is "draft place", found
    /// after the rest of the block, as the reader of 1.1.1 found it.
    func toDomain(in sections: CVSections) throws(CVFileV1.Invalid) -> DraftBlock {
        let block = try CVFileV1.block(
            version: version, supported: Self.supportedVersion...Self.supportedVersion, origins: origins, notPlaced: notPlaced,
            holdsLines: false,
            origin: { record throws(CVFileV1.Invalid) in
                guard let origin = CVFileV1.origin(record.origin.kind) else { throw CVFileV1.Invalid(reason: "draft origin") }
                return origin
            },
            place: { record throws(CVFileV1.Invalid) in try Self.storedPlace(record.field, record.entry) })
        var marks: [ValuePlace: ValueOrigin] = [:]
        for (stored, origin) in block.marks { marks[try Self.place(stored, in: sections)] = origin }
        return DraftBlock(origins: marks, notPlaced: block.notPlaced)
    }

    /// A stored field and position: a detail of the person has no position, a value of a section has one.
    private static func storedPlace(_ field: String, _ entry: Int?) throws(CVFileV1.Invalid) -> StoredPlace {
        if let personal = CVFileV1.personalFields[field] {
            guard entry == nil else { throw CVFileV1.Invalid(reason: "draft place") }
            return .personal(personal)
        }
        let value = CVFileV1.entryFields[field]
        guard field == CVFileV1.interestsKey || value != nil else { throw CVFileV1.Invalid(reason: "draft field") }
        guard let entry else { throw CVFileV1.Invalid(reason: "draft place") }
        return value.map { .entry($0, entry) } ?? .interest(entry)
    }

    /// The place a stored position names in `sections`: the id of the entry there, or the interest's text.
    private static func place(_ stored: StoredPlace, in sections: CVSections) throws(CVFileV1.Invalid) -> ValuePlace {
        switch stored {
        case .personal(let field):
            return .personal(field)
        case .entry(let field, let index):
            let ids = sections.ids(of: field.section)
            guard ids.indices.contains(index), let id = ids[index] else {
                throw CVFileV1.Invalid(reason: "draft place")
            }
            return .entry(field, id)
        case .interest(let index):
            guard sections.interests.indices.contains(index) else { throw CVFileV1.Invalid(reason: "draft place") }
            return .interest(sections.interests[index])
        }
    }
}
