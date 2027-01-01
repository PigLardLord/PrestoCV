import Testing
import Foundation
import PrestoCVDomain
import PrestoCVApplication
@testable import PrestoCVPersistence
import PrestoCVCoreTestSupport

private let releasedID = CVID(UUID(uuidString: "5EED0001-0000-4000-8000-000000000001")!)

private func id(_ number: Int) -> EntryID { EntryID(number)! }

/// The CV of `ReleasedFixtures` as this build reads it: every value as the released writer was given it, and the
/// entries numbered from 1, section by section in order. With `draft`, each mark sits on the id of the entry at the
/// position the file gave it, or on the text of the interest there.
private func released(draft: Bool) -> CV {
    func link(_ s: String) -> WebLink { WebLink(s)! }
    func date(_ y: Int, _ m: Int?) -> PartialDate { PartialDate(year: y, month: m)! }
    let current = Period(start: date(2019, 3), end: .current)!
    let ended = Period(start: date(2012, 9), end: .date(date(2015, 7)))!
    let unknownEnd = Period(start: date(2010, nil), end: .unknown)!
    let sections = CVSections(
        experiences: [Experience(id: id(1), role: "Engineer", company: "Example Labs", location: "Turin", period: current,
                                 description: "Runs assays."),
                      Experience(id: id(2), role: "Technician", company: "Example Works", location: "Milan", period: ended,
                                 description: "• Built rigs\n• Wrote reports")],
        education: [Education(id: id(3), degree: "MSc Physics", school: "Example University", period: ended,
                              description: "Thesis on optics"),
                    Education(id: id(4), degree: "BSc Physics", school: "Example College", period: unknownEnd,
                              description: "")],
        skills: [Skill(id: id(5), name: "Swift", level: SkillLevel(5)), Skill(id: id(6), name: "Soldering"),
                 Skill(id: id(7), name: "Git", level: SkillLevel(3))],
        languages: [LanguageSkill(id: id(8), language: "Italian", proficiency: .native),
                    LanguageSkill(id: id(9), language: "English", proficiency: .c1)],
        certifications: [Certification(id: id(10), name: "First Aid", issuer: "Example Institute", issued: date(2021, 6),
                                       link: link("https://example.org/aid"), description: "Basic course"),
                         Certification(id: id(11), name: "Forklift", issuer: "", issued: nil, link: nil, description: "")],
        profiles: [ProfileLink(id: id(12), platform: "GitHub", link: link("https://example.org/ada-code")),
                   ProfileLink(id: id(13), platform: "LinkedIn", link: link("https://example.org/ada-in"))],
        interests: ["Chess", "Running", "Organ"]
    )
    let job: [EntryField] = [.experienceRole, .experienceCompany, .experienceLocation, .experiencePeriod,
                             .experienceDescription]
    let certification: [EntryField] = [.certificationName, .certificationIssuer, .certificationIssued, .certificationLink,
                                       .certificationDescription]
    let marked: [ValuePlace] = PersonalField.allCases.map { .personal($0) }
        + [.entry(.experienceRole, id(1))]
        + job.map { .entry($0, id(2)) }
        + [.entry(.educationDegree, id(3))]
        + [.educationDegree, .educationSchool, .educationPeriod].map { .entry($0, id(4)) }
        + [.entry(.skillName, id(5)), .entry(.skillName, id(7))]
        + [.entry(.languageName, id(9)), .entry(.languageProficiency, id(9))]
        + certification.map { .entry($0, id(10)) }
        + [.entry(.certificationName, id(11))]
        + [.entry(.profilePlatform, id(13)), .entry(.profileLink, id(13))]
        + [.interest("Chess"), .interest("Organ")]
    let block = DraftBlock(origins: Dictionary(uniqueKeysWithValues: marked.map { ($0, .imported) }),
                           notPlaced: [NotPlacedText(text: "Volunteer at the chess club\nevery Sunday", heading: "Other")!,
                                       NotPlacedText(text: "Driving licence B", heading: nil)!])
    return CV(id: releasedID, revision: 3, createdAt: Date(timeIntervalSince1970: 1_764_000_000),
              updatedAt: Date(timeIntervalSince1970: 1_765_000_000), title: "Released file",
              personal: PersonalDetails(fullName: "Ada Example", professionalTitle: "Engineer",
                                        email: EmailAddress("ada@example.org"), phone: PhoneNumber("+39 011 555 0100"),
                                        location: "Turin", website: link("https://example.org/ada"),
                                        summary: "Careful and curious.\nSecond line."),
              sections: sections, design: DesignChoice(design: "modern", palette: "ocean", fonts: "classic"),
              language: DocumentLanguage("it"), draft: draft ? block : nil)
}

private func releasedFile(draft: Bool) -> String { draft ? ReleasedFixtures.withDraft : ReleasedFixtures.withoutDraft }

/// A store holding the released file.
private func storeWithReleased(draft: Bool) throws -> URL { try store(holding: releasedFile(draft: draft)) }

/// A store holding `file` as the released CV's file.
private func store(holding file: String) throws -> URL {
    let dir = tempDir()
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try Data(file.utf8).write(to: dir.appendingPathComponent(fileName(releasedID)))
    return dir
}

/// The top-level `schemaVersion` of a stored file.
private func schemaVersion(of file: URL) throws -> Int? {
    try (JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])?["schemaVersion"] as? Int
}

/// The top-level keys of a stored file.
private func topLevelKeys(of file: URL) throws -> Set<String> {
    Set(try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]).keys)
}

/// What reading `json` as a stored file gives: the CV, or the reason it is corrupt.
func read(_ json: String) throws -> Result<CV, StoreFailure> {
    let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let file = dir.appendingPathComponent("file.cv.json")
    try Data(json.utf8).write(to: file)
    switch StoredCVFile.read(file, maxBytes: StoreOptions().maxFileBytes) {
    case .cv(let cv): return .success(cv)
    case .corrupt(let reason): return .failure(.corrupt(reason))
    case .newer(let version): return .failure(.newer(version))
    case .absent, .unreadable, .tooLarge: return .failure(.other)
    }
}

enum StoreFailure: Error, Equatable { case corrupt(String), newer(Int), other }

/// An experience of a schema-2 file, with `id` as the JSON of its id.
private func experience(_ id: String) -> String {
    #"{"id":\#(id),"role":"r","company":"c","location":"","description":"","current":false}"#
}

/// Schema-2 files whose entry ids are damaged, each with what reading it gives.
let damagedIDs: [(sections: [String: String], reason: String)] = [
    (["experiences": #"[{"role":"r","company":"c","location":"","description":"","current":false}]"#], "not a CV file"),
    (["experiences": "[\(experience(#""1""#))]"], "not a CV file"),
    (["experiences": "[\(experience("1.5"))]"], "not a CV file"),
    (["experiences": "[\(experience("0"))]"], "entry id"),
    (["experiences": "[\(experience("-1"))]"], "entry id"),
    (["experiences": "[\(experience("2147483648"))]"], "entry id"),
    (["experiences": "[\(experience("1")),\(experience("1"))]"], "entry id taken"),
    (["experiences": "[\(experience("1"))]", "skills": #"[{"id":1,"name":"Swift"}]"#], "entry id taken"),
    (["experiences": "[\(experience("1"))]", "skills": #"[{"id":2,"name":"Swift","level":9}]"#], "skill level 9"),
]

@Suite("ADR 0045 · the files of every released version open with every value as it was")
struct MigrationTests {
    @Test("a file of 1.1 and 1.1.1 opens with every value as it was, its entries numbered from 1, section by section",
          arguments: [false, true])
    func releasedFileOpens(draft: Bool) async throws {
        let dir = try storeWithReleased(draft: draft); defer { try? FileManager.default.removeItem(at: dir) }
        let r = repo(dir)
        #expect(try await r.load(releasedID) == released(draft: draft))
        #expect(try await r.list() == CVListing(cvs: [released(draft: draft)], issues: []))
    }

    @Test("reading a file of schema 1 never writes it: it stays as it was until the person saves the CV",
          arguments: [false, true])
    func readingNeverWrites(draft: Bool) async throws {
        let dir = try storeWithReleased(draft: draft); defer { try? FileManager.default.removeItem(at: dir) }
        let r = repo(dir)
        _ = try await r.list()
        _ = try await r.load(releasedID)
        let file = dir.appendingPathComponent(fileName(releasedID))
        #expect(try String(contentsOf: file, encoding: .utf8) == releasedFile(draft: draft))
    }

    @Test("the next save writes the file in schema 2, and it reads back with every value, id and mark as it was",
          arguments: [false, true])
    func nextSaveWritesSchema2(draft: Bool) async throws {
        let dir = try storeWithReleased(draft: draft); defer { try? FileManager.default.removeItem(at: dir) }
        let r = repo(dir)
        var cv = try await r.load(releasedID)
        cv.choose(design: DesignChoice(design: "classic", palette: nil, fonts: nil))
        let saved = try await r.update(cv)
        let file = dir.appendingPathComponent(fileName(releasedID))
        #expect(try schemaVersion(of: file) == 2)
        let back = try await r.load(releasedID)
        #expect(back == saved)
        #expect(back.sections == released(draft: draft).sections && back.draft == released(draft: draft).draft)
        #expect(back.personal == released(draft: draft).personal && back.title == "Released file" && back.revision == 4)
    }

    @Test("two reads of the same file give the same ids, so an editor's copy written onto the stored CV keeps every mark")
    func readsAgree() throws {
        let first = try decode(ReleasedFixtures.withDraft), second = try decode(ReleasedFixtures.withDraft)
        #expect(first == second)
        #expect(first.holding(contentOf: second) == first)
    }

    @Test("an edit of one value of a job read from a released file keeps the marks of the job's other values (#535)")
    func editKeepsTheOtherMarks() async throws {
        let dir = try storeWithReleased(draft: true); defer { try? FileManager.default.removeItem(at: dir) }
        let r = repo(dir)
        var cv = try await r.load(releasedID)
        var sections = cv.sections
        sections.experiences[1].role = "Senior Technician"
        cv.setSections(sections)
        var expected = released(draft: true).draft?.origins ?? [:]
        expected[.entry(.experienceRole, id(2))] = nil
        #expect(cv.draft?.origins == expected)
        _ = try await r.update(cv)
        #expect(try await r.load(releasedID).draft?.origins == expected)
    }

    /// The readers of 1.1 and 1.1.1 read the envelope first: a schema above 1 is upgradeRequired, and the file is left
    /// alone (checked once by running the reader of 1.1.1 on a file this build wrote, ADR 0045).
    @Test("a written file keeps the frozen envelope: schemaVersion is a top-level integer, 2")
    func frozenEnvelope() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        _ = try await repo(dir).create(FixtureCV.full())
        let data = try Data(contentsOf: dir.appendingPathComponent(fileName(FixtureCV.full().id)))
        struct Peek: Decodable { let schemaVersion: Int; struct Block: Decodable { let version: Int }; let draft: Block? }
        let peek = try JSONDecoder().decode(Peek.self, from: data)
        #expect(peek.schemaVersion == 2 && peek.schemaVersion > CVFileV1.version)
        #expect(peek.draft?.version == 4)
    }

    @Test("a schema-2 file whose entry ids are damaged is corrupt, with its reason; its values are checked as in schema 1",
          arguments: damagedIDs)
    func damagedIDsAreCorrupt(sections: [String: String], reason: String) throws {
        #expect(try read(fileJSON(version: 2, sections: sections)) == .failure(.corrupt(reason)))
    }

    @Test("versions 0 and 4 are refused, 4 as upgradeRequired and 0 as corrupt, while 2 and 3 are read with their ids")
    func otherVersions() throws {
        #expect(try read(fileJSON(version: 4)) == .failure(.newer(4)))
        #expect(try read(fileJSON(version: 0)) == .failure(.corrupt("version")))
        for version in [2, 3] {
            let file = fileJSON(version: version, sections: ["experiences": "[\(experience("4"))]"])
            #expect(try read(file).map(\.sections.experiences.first?.id) == .success(EntryID(4)), "schema \(version)")
        }
    }

    // MARK: Projects (#851)

    @Test("a file of 1.1 and 1.1.1 opens with no projects, and its next save writes schema 2 with no projects key",
          arguments: [false, true])
    func releasedFileHasNoProjects(draft: Bool) async throws {
        let dir = try storeWithReleased(draft: draft); defer { try? FileManager.default.removeItem(at: dir) }
        let r = repo(dir)
        var cv = try await r.load(releasedID)
        #expect(cv.sections.projects.isEmpty)
        cv.rename("Saved again")
        _ = try await r.update(cv)
        let file = dir.appendingPathComponent(fileName(releasedID))
        #expect(try schemaVersion(of: file) == 2 && !topLevelKeys(of: file).contains("projects"))
        let back = try await r.load(releasedID)
        #expect(back.sections == released(draft: draft).sections && back.draft == released(draft: draft).draft)
    }

    @Test("a schema-2 file written before projects joined it opens with every value, id and mark, and is not rewritten")
    func schema2BeforeProjectsOpens() async throws {
        let before = ReleasedFixtures.schema2BeforeProjects
        let dir = try store(holding: before); defer { try? FileManager.default.removeItem(at: dir) }
        let r = repo(dir)
        #expect(try await r.list() == CVListing(cvs: [released(draft: true)], issues: []))
        #expect(try await r.load(releasedID) == released(draft: true))
        #expect(try String(contentsOf: dir.appendingPathComponent(fileName(releasedID)), encoding: .utf8) == before)
    }

    @Test("a CV with no projects is written byte for byte as the builds before projects wrote it: the key is left out")
    func noProjectsNoKey() throws {
        let cv = released(draft: true)
        let created = try #require(cv.createdAt), updated = try #require(cv.updatedAt)
        let data = try CVFileV2(cv, createdAt: created, updatedAt: updated).encoded()
        // The draft is written in its version 2 since #871, its marks and texts byte for byte as before.
        let before = ReleasedFixtures.schema2BeforeProjects
        let old = #""version":1},"education""#, start = #""draft":{"notPlaced""#
        #expect(before.components(separatedBy: old).count == 2 && before.components(separatedBy: start).count == 2)
        let expected = before.replacingOccurrences(of: old, with: #""proposals":[],"records":[],"version":2},"education""#)
            .replacingOccurrences(of: start, with: #""draft":{"handled":[],"notPlaced""#)
        #expect(String(decoding: data, as: UTF8.self) == expected)
    }

    // MARK: The draft of version 2 (#871)

    @Test("a draft of version 1, in a file of 1.1 and 1.1.1 or of schema 2, opens with every mark and text, and the next save writes version 2 with nothing lost",
          arguments: [ReleasedFixtures.withDraft, ReleasedFixtures.schema2BeforeProjects])
    func draftVersion1Upgrades(file: String) async throws {
        let dir = try store(holding: file); defer { try? FileManager.default.removeItem(at: dir) }
        let r = repo(dir)
        var cv = try await r.load(releasedID)
        #expect(cv.draft == released(draft: true).draft)
        cv.rename("Saved again")
        _ = try await r.update(cv)
        let url = dir.appendingPathComponent(fileName(releasedID))
        let written = try #require(try draftObject(Data(contentsOf: url)))
        let before = try #require(try draftObject(Data(ReleasedFixtures.schema2BeforeProjects.utf8)))
        #expect(written["version"] as? Int == 2)
        #expect((written["proposals"] as? [Any])?.isEmpty == true && (written["records"] as? [Any])?.isEmpty == true)
        #expect(written["origins"] as? NSArray == before["origins"] as? NSArray)
        #expect(written["notPlaced"] as? NSArray == before["notPlaced"] as? NSArray)
        #expect(try await r.load(releasedID).draft == released(draft: true).draft)
    }

    // MARK: The draft of version 3 (#993)

    @Test("a draft of version 2 opens with every mark, proposal and record, and is written byte for byte as it was")
    func draftVersion2IsKept() async throws {
        let before = ReleasedFixtures.draftVersion2
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent(fileName(id1))
        try Data(before.utf8).write(to: file)
        let r = repo(dir)
        let cv = try await r.load(id1)
        let draft = try #require(cv.draft)
        #expect(Array(draft.origins.values) == [.answered])
        #expect(draft.proposals.map(\.line.id.value) == ["r1"] && draft.proposals.first?.hasEmptyGap == true)
        #expect(draft.records.map(\.text) == ["Lavoro in cucina da 10 anni."])
        #expect(try String(contentsOf: file, encoding: .utf8) == before)
        let created = try #require(cv.createdAt), updated = try #require(cv.updatedAt)
        let bytes = try CVFileV2(cv, createdAt: created, updatedAt: updated).encoded()
        #expect(String(decoding: bytes, as: UTF8.self) == before)
        _ = try await r.update(cv)
        let was = try #require(try draftObject(Data(before.utf8)))
        let written = try #require(try draftObject(Data(contentsOf: file)))
        #expect(written as NSDictionary == was as NSDictionary)
    }

    @Test("a draft of version 3 opens with its profile and the line inside it, and is written byte for byte as it was")
    func draftVersion3IsKept() throws {
        let before = ReleasedFixtures.draftVersion3
        let cv = try decodeV2(before), draft = try #require(cv.draft)
        #expect(draft.origins == [.personal(.summary): .composed] && draft.decisions.isEmpty)
        #expect(draft.records.map(\.text) == ["Lavoro in cucina."] && draft.handled.map(\.value) == ["r7"])
        let created = try #require(cv.createdAt), updated = try #require(cv.updatedAt)
        let bytes = try CVFileV2(cv, createdAt: created, updatedAt: updated).encoded()
        #expect(String(decoding: bytes, as: UTF8.self) == before)
    }
}

/// The draft object of a stored file.
private func draftObject(_ data: Data) throws -> [String: Any]? {
    (try JSONSerialization.jsonObject(with: data) as? [String: Any])?["draft"] as? [String: Any]
}
