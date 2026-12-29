import Testing
import Foundation
import PrestoCVDomain
import PrestoCVApplication
@testable import PrestoCVPersistence
import PrestoCVCoreTestSupport

/// A schema-1 file with one experience and two interests, and `draft` as its draft block.
private func fileWithDraft(_ draft: String, id: String = id1.raw.uuidString) -> String {
    fileJSON(id: id, sections: ["experiences": #"[{"role":"r","company":"c","location":"","description":"","current":false}]"#,
                                "interests": #"["Chess","Running"]"#],
             extra: #","draft":\#(draft)"#)
}

/// The same file in schema 2: its experience has the id 7.
private func fileV2WithDraft(_ draft: String, id: String = id1.raw.uuidString) -> String {
    let job = #"{"id":7,"role":"r","company":"c","location":"","description":"","current":false}"#
    return fileJSON(id: id, version: 2, sections: ["experiences": "[\(job)]", "interests": #"["Chess","Running"]"#],
                    extra: #","draft":\#(draft)"#)
}

private let imported = #"{"kind":"imported"}"#

/// The bytes the store writes for `cv`, which the store gave its dates.
private func written(_ cv: CV) throws -> Data {
    try CVFileV2(cv, createdAt: try #require(cv.createdAt), updatedAt: try #require(cv.updatedAt)).encoded()
}

/// Draft blocks of schema 1 that must make the file corrupt, each with the reason it is quarantined with: the reasons
/// of the reader of 1.1.1, which the migration keeps, in its order: a mark outside the sections is found last.
let corruptDrafts: [(draft: String, reason: String)] = [
    (#"{"version":1,"origins":[{"field":"experiences.role","entry":1,"origin":{"kind":"cloud"}}],"notPlaced":[]}"#,
     "draft origin"),
    (#"{"version":1,"origins":[{"field":"interests","entry":2,"origin":{"kind":"cloud"}}],"notPlaced":[]}"#,
     "draft origin"),
    (marks(origin("experiences.role", entry: 1), origin("experiences.role", entry: 1)), "draft duplicate place"),
    (#"{"version":1,"origins":[\#(origin("experiences.role", entry: 1))],"notPlaced":[{"text":"One\r\ntwo"}]}"#,
     "draft not-placed text"),
    (#"{"version":0,"origins":[],"notPlaced":[{"text":"Chess"}]}"#, "draft version"),
    (#"{"version":1,"origins":[],"notPlaced":[]}"#, "draft empty"),
    (#"{"version":1,"origins":[{"field":"personal.age","origin":\#(imported)}],"notPlaced":[]}"#, "draft field"),
    (#"{"version":1,"origins":[{"field":"certifications.url","entry":0,"origin":\#(imported)}],"notPlaced":[]}"#, "draft field"),
    (#"{"version":1,"origins":[{"field":"personal.fullName","origin":{"kind":"cloud"}}],"notPlaced":[]}"#, "draft origin"),
    (#"{"version":1,"origins":[{"field":"personal.fullName","entry":0,"origin":\#(imported)}],"notPlaced":[]}"#, "draft place"),
    (#"{"version":1,"origins":[{"field":"experiences.role","origin":\#(imported)}],"notPlaced":[]}"#, "draft place"),
    (#"{"version":1,"origins":[{"field":"experiences.role","entry":1,"origin":\#(imported)}],"notPlaced":[]}"#, "draft place"),
    (#"{"version":1,"origins":[{"field":"interests","entry":-1,"origin":\#(imported)}],"notPlaced":[]}"#, "draft place"),
    (#"{"version":1,"origins":[{"field":"skills.name","entry":0,"origin":\#(imported)}],"notPlaced":[]}"#, "draft place"),
    (#"{"version":1,"origins":[{"field":"interests","entry":1,"origin":\#(imported)},{"field":"interests","entry":1,"origin":\#(imported)}],"notPlaced":[]}"#,
     "draft duplicate place"),
    (#"{"version":1,"origins":[],"notPlaced":[{"text":"One\r\ntwo"}]}"#, "draft not-placed text"),
    (#"{"version":1,"origins":[],"notPlaced":[{"text":" \n "}]}"#, "draft not-placed text"),
    (#"{"version":1,"origins":[],"notPlaced":[{"text":"Chess","heading":"Other\nnotes"}]}"#, "draft not-placed text"),
    (#"{"version":1,"origins":[],"notPlaced":[{"text":"Chess","heading":""}]}"#, "draft not-placed text"),
    (#"{"version":1,"origins":[],"notPlaced":[{"text":"\#(String(repeating: "x", count: 10_001))"}]}"#, "size limits"),
    (#"{"version":1,"origins":[],"notPlaced":[{"text":"Chess","heading":"\#(String(repeating: "x", count: 10_001))"}]}"#, "size limits"),
    (#"{"version":1,"origins":[],"notPlaced":[\#((0...500).map { #"{"text":"t\#($0)"}"# }.joined(separator: ","))]}"#, "size limits"),
]

/// One mark of a draft: its field, and the id of its entry or the position of its interest.
private func origin(_ field: String, entry: Int? = nil, index: Int? = nil) -> String {
    let entry = entry.map { #","entry":\#($0)"# } ?? "", index = index.map { #","index":\#($0)"# } ?? ""
    return #"{"field":"\#(field)"\#(entry)\#(index),"origin":\#(imported)}"#
}

/// A draft of version 1 with `origins` and no text not placed.
private func marks(_ origins: String...) -> String {
    #"{"version":1,"origins":[\#(origins.joined(separator: ","))],"notPlaced":[]}"#
}

private func mark(_ field: String, entry: Int? = nil, index: Int? = nil) -> String {
    marks(origin(field, entry: entry, index: index))
}

/// A draft of version 1 with no marks and `texts`, the JSON of its texts not placed.
private func notPlaced(_ texts: String) -> String { #"{"version":1,"origins":[],"notPlaced":[\#(texts)]}"# }

/// Draft blocks of schema 2 that must make the file corrupt, each with its reason. A mark names an entry by its id and
/// an interest by its position, and nothing else.
let corruptDraftsV2: [(draft: String, reason: String)] = [
    (#"{"version":0,"origins":[],"notPlaced":[{"text":"Chess"}]}"#, "draft version"),
    (marks(), "draft empty"),
    (mark("personal.age"), "draft field"),
    (mark("certifications.url", entry: 7), "draft field"),
    (mark("interest", index: 0), "draft field"),
    (marks(#"{"field":"personal.fullName","origin":{"kind":"cloud"}}"#), "draft origin"),
    (mark("personal.fullName", entry: 7), "draft place"),
    (mark("personal.fullName", index: 0), "draft place"),
    (mark("experiences.role"), "draft place"),
    (mark("experiences.role", index: 0), "draft place"),
    (mark("experiences.role", entry: 7, index: 0), "draft place"),
    (mark("experiences.role", entry: 8), "draft place"),
    (mark("experiences.role", entry: 0), "draft place"),
    (mark("experiences.role", entry: -7), "draft place"),
    (mark("skills.name", entry: 7), "draft place"),
    (mark("interests"), "draft place"),
    (mark("interests", entry: 1), "draft place"),
    (mark("interests", entry: 1, index: 1), "draft place"),
    (mark("interests", index: 2), "draft place"),
    (mark("interests", index: -1), "draft place"),
    (marks(origin("experiences.role", entry: 7), origin("experiences.role", entry: 7)), "draft duplicate place"),
    (notPlaced(#"{"text":"One\r\ntwo"}"#), "draft not-placed text"),
    (notPlaced(#"{"text":"Chess","heading":""}"#), "draft not-placed text"),
    (notPlaced(#"{"text":"\#(String(repeating: "x", count: 10_001))"}"#), "size limits"),
    (notPlaced(#"{"text":"Chess","heading":"\#(String(repeating: "x", count: 10_001))"}"#), "size limits"),
    (notPlaced((0...500).map { #"{"text":"t\#($0)"}"# }.joined(separator: ",")), "size limits"),
]

@Suite("ADR 0009, ADR 0045 · the draft block in the stored file")
struct DraftStoreTests {
    @Test("a schema-2 file without a draft reads, and is written again byte for byte, with no draft key")
    func noDraftUnchanged() throws {
        let golden = #"{"certifications":[],"createdAt":"2024-01-01T00:00:00Z","education":[],"experiences":[],"#
            + #""id":"11111111-1111-1111-1111-111111111111","interests":["Chess"],"languages":[],"#
            + #""personal":{"fullName":"Ada","location":"","professionalTitle":"","summary":""},"profiles":[],"revision":1,"#
            + #""schemaVersion":2,"skills":[{"id":4,"level":3,"name":"Swift"}],"title":"","#
            + #""updatedAt":"2024-01-01T00:00:00Z"}"#
        let cv = try decodeV2(golden)
        #expect(cv.sections.skills.map(\.id?.number) == [4])
        let written = try written(cv)
        #expect(String(decoding: written, as: UTF8.self) == golden)
    }

    @Test("marks in every kind of place and a text without a heading survive a save and a load")
    func roundTrip() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        var cv = FixtureCV.full()
        let s = cv.sections
        let places = [.personal(.website), .interest("Running"), s.place(.profileLink, at: 0),
                      s.place(.certificationIssued, at: 0), s.place(.certificationLink, at: 0),
                      s.place(.certificationDescription, at: 0)]
        let origins = Dictionary(uniqueKeysWithValues: places.map { ($0, ValueOrigin.imported) })
        try cv.setDraft(DraftBlock(origins: origins, notPlaced: [try #require(NotPlacedText(text: "Plays the organ.", heading: nil))]))
        let saved = try await repo(dir).create(cv)
        #expect(try await repo(dir).load(saved.id).draft == cv.draft)
    }

    @Test("update keeps the draft: the repository rebuilds the CV it writes, and must not leave the draft behind")
    func updateKeepsTheDraft() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let r = repo(dir)
        var cv = try await r.create(FixtureCV.full())
        cv.rename("Renamed")
        let updated = try await r.update(cv)
        #expect(updated.draft == FixtureCV.full().draft)
        #expect(try await r.load(cv.id).draft == FixtureCV.full().draft)
    }

    @Test("every invalid value of a schema-1 draft is corrupt, with its reason, never defaulted or normalised",
          arguments: corruptDrafts)
    func corruptDraft(draft: String, reason: String) {
        #expect(throws: CVFileV1.Invalid(reason: reason)) { try decode(fileWithDraft(draft)) }
    }

    @Test("every invalid value of a schema-2 draft is corrupt, with its reason, never defaulted or normalised",
          arguments: corruptDraftsV2)
    func corruptDraftV2(draft: String, reason: String) {
        #expect(throws: CVFileV1.Invalid(reason: reason)) { try decodeV2(fileV2WithDraft(draft)) }
    }

    @Test("a schema-2 draft names the entry by its id and the interest by its position")
    func draftV2Places() throws {
        let draft = #"{"version":1,"origins":[{"field":"experiences.company","entry":7,"origin":\#(imported)},"#
            + #"{"field":"interests","index":1,"origin":\#(imported)}],"notPlaced":[]}"#
        let cv = try decodeV2(fileV2WithDraft(draft))
        let id = try #require(EntryID(7))
        #expect(cv.sections.experiences.map(\.id) == [id])
        let marks: [ValuePlace: ValueOrigin] = [.entry(.experienceCompany, id): .imported, .interest("Running"): .imported]
        #expect(cv.draft == DraftBlock(origins: marks, notPlaced: []))
    }

    @Test("a corrupt draft quarantines its file with the reason; a draft without its arrays or its version is corrupt too")
    func quarantined() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let third = CVID(UUID(uuidString: "33333333-3333-3333-3333-333333333333")!)
        let files: [(CVID, String)] = [
            (id1, fileWithDraft(#"{"version":1,"origins":[{"field":"skills.name","entry":0,"origin":\#(imported)}],"notPlaced":[]}"#, id: id1.raw.uuidString)),
            (id2, fileWithDraft(#"{"version":1,"origins":[]}"#, id: id2.raw.uuidString)),
            (third, fileWithDraft(#"{"origins":[],"notPlaced":[{"text":"Chess"}]}"#, id: third.raw.uuidString)),
        ]
        for (id, json) in files { try Data(json.utf8).write(to: dir.appendingPathComponent(fileName(id))) }
        let listing = try await repo(dir).list()
        #expect(listing.cvs.isEmpty)
        #expect(listing.issues == [.corrupt(file: fileName(id1), reason: "draft place"), .corrupt(file: fileName(id2), reason: "not a CV file"),
                                   .corrupt(file: fileName(third), reason: "no draft version envelope")])
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent("Quarantine").path).count == 3)
    }

    @Test("a newer draft version is upgradeRequired: listed, never decoded, the file the same after list, update and delete")
    func newerDraft() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let r = repo(dir)
        let name = fileName(id1), file = dir.appendingPathComponent(fileName(id1))
        // Schema 1 knows the draft of version 1 only; schema 2 knows versions 1 to 3 (#871, #993).
        for (schema, version) in [(1, 2), (2, 4)] {
            let newer = fileJSON(version: schema, extra: #","draft":{"version":\#(version),"slots":5}"#)
            try Data(newer.utf8).write(to: file)
            #expect(try await r.list() == CVListing(cvs: [], issues: [.upgradeRequired(file: name, version: version)]))
            let stored = named("A").stored(revision: 1, at: Date(timeIntervalSince1970: 0))
            let upgrade = RepositoryError.upgradeRequired(file: name, version: version)
            await #expect(throws: upgrade) { _ = try await r.update(stored) }
            await #expect(throws: upgrade) { try await r.delete(id1, revision: 1) }
            await #expect(throws: upgrade) { _ = try await r.load(id1) }
            #expect(try String(contentsOf: file, encoding: .utf8) == newer)
        }
    }

    @Test("erase and erase-everything reach a CV with a draft, whatever the draft's version")
    func erased() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let r = repo(dir)
        _ = try await r.create(FixtureCV.full())
        try await r.erase(id1)
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent(fileName(id1)).path))
        try Data(fileJSON(extra: #","draft":{"version":2}"#).utf8).write(to: dir.appendingPathComponent(fileName(id1)))
        try await r.erase(id1)
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent(fileName(id1)).path))
        _ = try await r.create(FixtureCV.full(id: id2))
        try Data(fileJSON(extra: #","draft":{"version":2}"#).utf8).write(to: dir.appendingPathComponent(fileName(id1)))
        let report = try await r.eraseAll(keepingLedger: false)
        #expect(report.remaining.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".cv.json") }.isEmpty)
    }

    @Test("a key the supported draft version does not know is read past, and a rewrite drops it: a new field needs a new version",
          arguments: [1, 2])
    func unknownKeysDropped(schema: Int) async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // Schema 1 holds a draft of version 1; schema 2 the version this build writes, with the coach's lists.
        let place = schema == 1 ? #""entry":1"# : #""index":1"#
        let lists = schema == 1 ? "" : #""proposals":[],"records":[],"handled":[],"#
        let draft = #"{"version":\#(schema),"origins":[{"field":"interests",\#(place),"#
            + #""origin":{"kind":"imported","fitted":true}}],"#
            + #""notPlaced":[],\#(lists)"slots":[{"kind":"employer"}]}"#
        let file = schema == 1 ? fileWithDraft(draft + #","future":1"#) : fileV2WithDraft(draft + #","future":1"#)
        try Data(file.utf8).write(to: dir.appendingPathComponent(fileName(id1)))
        let r = repo(dir)
        var cv = try await r.load(id1)
        #expect(cv.draft == DraftBlock(origins: [.interest("Running"): .imported], notPlaced: []))
        cv.rename("Renamed")
        _ = try await r.update(cv)
        let written = try String(contentsOf: dir.appendingPathComponent(fileName(id1)), encoding: .utf8)
        #expect(!written.contains("slots") && !written.contains("future") && !written.contains("fitted"))
        let rewritten = #""draft":{"handled":[],"notPlaced":[],"origins":[{"field":"interests","index":1,"#
            + #""origin":{"kind":"imported"}}],"proposals":[],"records":[],"version":2}"#
        #expect(written.contains(rewritten))
    }

    @Test("the marks are written sorted by field, entry and position, so the same draft is always the same bytes")
    func sortedOrigins() throws {
        let cv = FixtureCV.full().stored(revision: 1, at: Date(timeIntervalSince1970: 0))
        let file = try CVFileV2.decode(try written(cv))
        func number(_ n: Int?) -> String { n.map(String.init) ?? "-" }
        let written = try #require(file.draft).origins.map { "\($0.field) \(number($0.entry)) \(number($0.index))" }
        #expect(written == ["experiences.company 1 -", "experiences.role 1 -", "interests - 1", "personal.email - -",
                            "personal.fullName - -", "personal.professionalTitle - -", "personal.summary - -",
                            "skills.name 3 -", "skills.name 4 -"])
    }

    @Test("a draft too large to read back is refused, and the previous version stays")
    func oversizedDraft() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let small = repo(dir, clock: SteppingClock(), maxFileBytes: 4096), roomy = repo(dir)
        let v1 = try await small.create(named("Ada"))
        func with(_ text: String) throws -> CV {
            var cv = v1
            try cv.setDraft(DraftBlock(origins: [:], notPlaced: [try #require(NotPlacedText(text: text, heading: nil))]))
            return cv
        }
        await #expect(throws: RepositoryError.wouldNotReadBack(file: fileName(id1))) { _ = try await small.update(try with(String(repeating: "𝒜", count: 2000))) }
        await #expect(throws: RepositoryError.wouldNotReadBack(file: fileName(id1))) { _ = try await roomy.update(try with(String(repeating: "x", count: 10_001))) }
        #expect(try await roomy.load(id1) == v1)
    }
}
