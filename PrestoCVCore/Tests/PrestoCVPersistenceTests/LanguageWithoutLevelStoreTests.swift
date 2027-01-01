import Testing
import Foundation
import PrestoCVDomain
import PrestoCVApplication
@testable import PrestoCVPersistence
import PrestoCVCoreTestSupport

/// A CV with a language whose level the person did not give, as this build writes it in schema 3.
private let schema3 = #"{"certifications":[],"createdAt":"2024-01-01T00:00:00Z","education":[],"experiences":[],"#
    + #""id":"11111111-1111-1111-1111-111111111111","interests":[],"#
    + #""languages":[{"id":1,"language":"Italian","proficiency":"native"},{"id":2,"language":"English"}],"#
    + #""personal":{"fullName":"Ada","location":"","professionalTitle":"","summary":""},"profiles":[],"revision":1,"#
    + #""schemaVersion":3,"skills":[],"title":"","updatedAt":"2024-01-01T00:00:00Z"}"#

/// A stored file with one language, `entry` being the JSON of its values after its id.
private func file(version: Int, language entry: String) -> String {
    fileJSON(version: version, sections: ["languages": #"[{\#(version == 1 ? "" : #""id":1,"#)\#(entry)}]"#])
}

/// The bytes the store writes for `cv`.
private func bytes(_ cv: CV) throws -> String {
    let created = try #require(cv.createdAt), updated = try #require(cv.updatedAt)
    return String(decoding: try CVFileV2(cv, createdAt: created, updatedAt: updated).encoded(), as: UTF8.self)
}

private func schemaVersion(of file: URL) throws -> Int {
    struct Peek: Decodable { let schemaVersion: Int }
    return try JSONDecoder().decode(Peek.self, from: Data(contentsOf: file)).schemaVersion
}

private extension CV {
    /// The CV with its languages changed by `change`, as an editor changes them: through the sections.
    func changingLanguages(_ change: (inout [LanguageSkill]) -> Void) -> CV {
        var cv = self, sections = cv.sections
        change(&sections.languages)
        cv.setSections(sections)
        return cv
    }
}

@Suite("ADR 0052 · a CV with a language without a level is stored in schema 3, every other in schema 2 (#1043)")
struct LanguageWithoutLevelStoreTests {
    @Test("the file of schema 3 opens, and is written byte for byte as it was: the level has no key")
    func schema3IsKept() throws {
        let cv = try read(schema3).get()
        #expect(cv.sections.languages.map(\.language) == ["Italian", "English"])
        #expect(cv.sections.languages.map(\.proficiency) == [.native, nil])
        #expect(try bytes(cv) == schema3)
    }

    /// From a file of each released form, with a draft and without, through the store: what is on the disk, then what
    /// is read from it.
    @Test("taking a level away writes schema 3; giving it back, or deleting the language, writes schema 2 as it was",
          arguments: [ReleasedFixtures.withoutDraft, ReleasedFixtures.withDraft,
                      ReleasedFixtures.schema2BeforeProjects])
    func schemaFollowsTheLevel(released: String) async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let original = try read(released).get()
        let name = dir.appendingPathComponent(fileName(original.id))
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(released.utf8).write(to: name)
        let r = repo(dir)

        let without = try await r.update(try await r.load(original.id).changingLanguages { $0[1].proficiency = nil })
        #expect(try schemaVersion(of: name) == 3)
        #expect(try await r.load(original.id) == without)
        #expect(try await r.list() == CVListing(cvs: [without], issues: []))
        #expect(without.sections.languages.map(\.proficiency) == [.native, nil])

        let given = try await r.update(without.changingLanguages { $0[1].proficiency = .c1 })
        #expect(try schemaVersion(of: name) == 2)
        #expect(try await r.load(original.id) == given)
        #expect(given.sections == original.sections)

        let again = try await r.update(given.changingLanguages { $0[1].proficiency = nil })
        #expect(try schemaVersion(of: name) == 3)
        let deleted = try await r.update(again.changingLanguages { $0.remove(at: 1) })
        #expect(try schemaVersion(of: name) == 2)
        #expect(try await r.load(original.id) == deleted)
        #expect(deleted.sections.languages.map(\.language) == ["Italian"])
    }

    @Test("a level taken away takes its mark with it and no other, and the draft of schema 3 reads back")
    func markOfTheLevel() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let r = repo(dir)
        let marked = try await r.create(try read(ReleasedFixtures.withDraft).get())
        let english = try #require(marked.sections.languages.last?.id)
        let before = try #require(marked.draft)
        #expect(before.origins[.entry(.languageProficiency, english)] == .imported)

        _ = try await r.update(marked.changingLanguages { $0[1].proficiency = nil })

        let after = try #require(try await r.load(marked.id).draft)
        var expected = before.origins
        expected[.entry(.languageProficiency, english)] = nil
        #expect(after.origins == expected)
        #expect(after.notPlaced == before.notPlaced)
    }

    @Test("no level in schema 1 or 2 is refused as before, and in schema 3 the absent key is the only form of none",
          arguments: [
              (1, #""language":"English""#, "not a CV file"),
              (2, #""language":"English""#, "not a CV file"),
              (2, #""language":"English","proficiency":null"#, "not a CV file"),
              (2, #""language":"English","proficiency":"""#, "proficiency"),
              (3, #""language":"English","proficiency":null"#, "not a CV file"),
              (3, #""language":"English","proficiency":"""#, "proficiency"),
              (3, #""language":"English","proficiency":"z9""#, "proficiency"),
              (3, #""language":"English","proficiency":3"#, "not a CV file"),
              (3, #""proficiency":"c1""#, "not a CV file"),
          ])
    func damagedLevels(version: Int, language: String, reason: String) throws {
        #expect(try read(file(version: version, language: language)) == .failure(.corrupt(reason)))
    }

    @Test("schema 3 reads the ids, the caps and the draft's version as schema 2 does")
    func schema3IsStrict() throws {
        let noID = fileJSON(version: 3, sections: ["languages": #"[{"language":"English"}]"#])
        #expect(try read(noID) == .failure(.corrupt("not a CV file")))
        let long = String(repeating: "x", count: CVFileV1.maxText + 1)
        #expect(try read(file(version: 3, language: #""language":"\#(long)""#)) == .failure(.corrupt("size limits")))
        let many = (1...CVFileV1.maxItems + 1).map { #"{"id":\#($0),"language":"English"}"# }.joined(separator: ",")
        let tooMany = fileJSON(version: 3, sections: ["languages": "[\(many)]"])
        #expect(try read(tooMany) == .failure(.corrupt("size limits")))
        let draft = #","draft":{"version":5,"origins":[],"notPlaced":[]}"#
        #expect(try read(fileJSON(version: 3, extra: draft)) == .failure(.newer(5)))
    }

    @Test("a duplicate keeps the language with no level, in a file of schema 3 of its own")
    func duplicateKeepsIt() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let r = repo(dir)
        let original = try await r.create(try read(schema3).get())

        let copy = try await DuplicateCV(repository: r, ids: SequentialIDGenerator())(original, title: "Copy")

        #expect(copy.id != original.id)
        #expect(copy.sections.languages.map(\.language) == ["Italian", "English"])
        #expect(copy.sections.languages.map(\.proficiency) == [.native, nil])
        #expect(try schemaVersion(of: dir.appendingPathComponent(fileName(copy.id))) == 3)
        #expect(try await r.load(copy.id) == copy)
        #expect(try await r.load(original.id) == original)
    }

    @Test("a ready line taken back and then undone leaves the language with no level, on the disk too")
    func undoKeepsIt() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let r = repo(dir)
        let stored = try await r.create(FixtureCV.full().changingLanguages { $0[1].proficiency = nil })
        let line = try #require(stored.draft?.records.first?.line.id)

        var cv = stored
        let change = try #require(try cv.changeLine(line, offered: nil) { cv throws(ProposalError) in
            try cv.unconfirm(line: line)
        })
        cv = try await r.update(cv)
        #expect(cv.sections != stored.sections && cv.sections.languages == stored.sections.languages)
        try cv.undo(change)
        let undone = try await r.update(cv)

        #expect(undone.sections == stored.sections && undone.draft == stored.draft)
        #expect(try await r.load(stored.id) == undone)
        #expect(try schemaVersion(of: dir.appendingPathComponent(fileName(stored.id))) == 3)
    }

    @Test("a save that would not read back is refused, and the file of schema 3 stays as it was")
    func refusedSaveKeepsTheFile() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let r = repo(dir)
        let stored = try await r.create(try read(schema3).get())
        let url = dir.appendingPathComponent(fileName(id1))
        let before = try Data(contentsOf: url)
        let long = stored.changingLanguages { $0[1].language = String(repeating: "x", count: CVFileV1.maxText + 1) }

        await #expect(throws: RepositoryError.wouldNotReadBack(file: fileName(id1))) { _ = try await r.update(long) }

        #expect(try Data(contentsOf: url) == before)
        #expect(try await r.load(id1) == stored)
    }
}
