import Testing
import Foundation
import PrestoCVDomain
@testable import PrestoCVPersistence
import PrestoCVCoreTestSupport

private func date(_ year: Int, _ month: Int? = nil) -> PartialDate { PartialDate(year: year, month: month)! }

/// A CV with two jobs and three projects: one with every value, one with a name only, and one whose period ended on a
/// date nobody gave.
private func withProjects(id: CVID = id1) -> CV {
    let tides = Project(name: "Tide Tables", link: WebLink("https://example.org/tides"),
                        period: Period(start: date(2024, 2), end: .current),
                        description: "An app for sailors.\nOffline.", technologies: ["Swift", "SwiftUI"])
    let charts = Project(name: "Charts", period: Period(start: date(2019), end: .unknown), technologies: ["Kotlin"])
    return CV(id: id, personal: PersonalDetails(fullName: "Ada"),
              sections: CVSections(experiences: [Experience(role: "Engineer", company: "Analytical"),
                                                 Experience(role: "Tutor", company: "Home")],
                                   projects: [tides, Project(name: "Notes"), charts]))
}

/// A schema-2 file with one job of id 1, `projects` as the JSON of its projects, and `extra` after them.
private func fileWith(projects: String, extra: String = "") -> String {
    let job = #"[{"id":1,"role":"r","company":"c","location":"","description":"","current":false}]"#
    return fileJSON(version: 2, sections: ["experiences": job], extra: #","projects":\#(projects)"# + extra)
}

/// A project of a schema-2 file: `id`, then the values of a project with a name only, each replaced by `values`.
private func project(_ id: Int, _ values: [String: String] = [:]) -> String {
    var fields = ["name": #""Tides""#, "description": #""""#, "current": "false", "technologies": "[]"]
    fields.merge(values) { $1 }
    let body = fields.sorted { $0.key < $1.key }.filter { !$0.value.isEmpty }.map { #""\#($0.key)":\#($0.value)"# }
    return "{" + ([#""id":\#(id)"#] + body).joined(separator: ",") + "}"
}

/// A JSON list of `count` technologies.
private func many(_ count: Int) -> String { "[" + (0..<count).map { #""t\#($0)""# }.joined(separator: ",") + "]" }

/// Schema-2 files whose projects are damaged, each with what reading it gives. A project is read as strictly as an
/// entry of every other section: its keys required, its values in their canonical form, its id its own. No projects
/// has one stored form, the key left out: an empty list or a null is damaged.
let damagedProjects: [(projects: String, reason: String)] = [
    ("[]", "projects empty"),
    ("null", "not a CV file"),
    ("[" + project(2).replacingOccurrences(of: #""id":2,"#, with: "") + "]", "not a CV file"),
    ("[\(project(0))]", "entry id"),
    ("[\(project(1))]", "entry id taken"),
    ("[\(project(2)),\(project(2))]", "entry id taken"),
    ("[\(project(2, ["name": ""]))]", "not a CV file"),
    ("[\(project(2, ["technologies": ""]))]", "not a CV file"),
    ("[\(project(2, ["current": ""]))]", "not a CV file"),
    ("[\(project(2, ["description": ""]))]", "not a CV file"),
    ("[\(project(2, ["link": #""ftp:\/\/example.org""#]))]", "project link"),
    ("[\(project(2, ["link": #"" https:\/\/example.org""#]))]", "project link"),
    ("[\(project(2, ["end": #"{"year":2020}"#]))]", "project period: endWithoutStart"),
    ("[\(project(2, ["start": #"{"year":2020,"month":13}"#]))]", "project period: invalidDate"),
    ("[\(project(2, ["technologies": #"[" Swift"]"#]))]", "project technologies"),
    ("[\(project(2, ["technologies": #"["Swift","swift"]"#]))]", "project technologies"),
    ("[\(project(2, ["technologies": #"[""]"#]))]", "project technologies"),
    ("[\(project(2, ["name": "\"" + String(repeating: "a", count: 10_001) + "\""]))]", "size limits"),
    ("[\(project(2, ["technologies": "[\"" + String(repeating: "a", count: 10_001) + "\"]"]))]", "size limits"),
    ("[\(project(2, ["technologies": many(501)]))]", "size limits"),
    ("[" + (2...502).map { project($0) }.joined(separator: ",") + "]", "size limits"),
]

@Suite("#851, ADR 0045 · the projects in the stored file")
struct ProjectsStoreTests {
    @Test("a CV with projects keeps every value of each through a save and a load, and through the next save")
    func roundTrip() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let r = repo(dir)
        let saved = try await r.create(withProjects())
        let loaded = try await r.load(saved.id)
        #expect(loaded == saved && loaded.sections.projects == withProjects().sections.projects)
        var renamed = loaded
        renamed.rename("Apps")
        _ = try await r.update(renamed)
        #expect(try await r.load(saved.id).sections == withProjects().sections)
    }

    @Test("a project is stored beside its id as an object of its own keys, after the profiles' key")
    func storedForm() throws {
        let cv = withProjects().stored(revision: 1, at: Date(timeIntervalSince1970: 0))
        let file = String(decoding: try CVFileV2(cv, createdAt: Date(timeIntervalSince1970: 0),
                                                 updatedAt: Date(timeIntervalSince1970: 0)).encoded(), as: UTF8.self)
        let projects = #""projects":[{"current":true,"description":"An app for sailors.\nOffline.","id":3,"#
            + #""link":"https:\/\/example.org\/tides","name":"Tide Tables","start":{"month":2,"year":2024},"#
            + #""technologies":["Swift","SwiftUI"]},{"current":false,"description":"","id":4,"name":"Notes","#
            + #""technologies":[]},{"current":false,"description":"","id":5,"name":"Charts","start":{"year":2019},"#
            + #""technologies":["Kotlin"]}],"revision":1"#
        #expect(file.contains(projects))
    }

    @Test("the ids of the projects stay as they were through a save and an open, after a move, a deletion and a copy")
    func idsStayThroughSaveAndOpen() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let r = repo(dir)
        var cv = try await r.create(withProjects())
        var sections = cv.sections
        sections.projects.swapAt(0, 2)
        sections.projects.remove(at: 1)
        sections.projects.append(sections.projects[0])
        cv.setSections(sections)
        let ids = cv.sections.projects.map(\.id?.number)
        #expect(ids == [5, 3, 6])
        _ = try await r.update(cv)
        #expect(try await r.load(cv.id).sections.projects.map(\.id?.number) == ids)
        #expect(try await repo(dir).list().cvs.first?.sections.projects.map(\.id?.number) == ids)
    }

    @Test("a schema-2 file with no projects key opens with no projects")
    func noKeyNoProjects() throws {
        #expect(try read(fileJSON(version: 2)).map(\.sections.projects) == .success([]))
    }

    @Test("a schema-2 file whose projects are damaged is corrupt, with its reason", arguments: damagedProjects)
    func damagedProjectsAreCorrupt(projects: String, reason: String) throws {
        #expect(try read(fileWith(projects: projects)) == .failure(.corrupt(reason)))
    }

    @Test("a project of a file opens with its id and every value it holds, its period ended on a date included")
    func wellFormedOpens() throws {
        let values = ["link": #""https:\/\/example.org""#, "start": #"{"year":2020}"#,
                      "end": #"{"month":4,"year":2021}"#, "technologies": #"["Swift","Go"]"#]
        let opened = try read(fileWith(projects: "[\(project(7, values)),\(project(3))]")).get().sections.projects
        let ended = Period(start: date(2020), end: .date(date(2021, 4)))
        #expect(opened == [Project(id: EntryID(7), name: "Tides", link: WebLink("https://example.org"), period: ended,
                                   technologies: ["Swift", "Go"]),
                           Project(id: EntryID(3), name: "Tides")])
    }

    @Test("a mark of the draft that names a project's id is corrupt: no mark can name a project")
    func markOnAProjectIsCorrupt() throws {
        func marking(_ entry: Int) -> String {
            #","draft":{"version":1,"origins":[{"field":"experiences.role","entry":\#(entry),"#
                + #""origin":{"kind":"imported"}}],"notPlaced":[]}"#
        }
        let projects = "[\(project(2))]"
        #expect(try read(fileWith(projects: projects, extra: marking(1))).map(\.draft?.origins.count) == .success(1))
        #expect(try read(fileWith(projects: projects, extra: marking(2))) == .failure(.corrupt("draft place")))
    }

    /// A build that does not know a key reads past it and does not write it again: this is what a build of schema 2
    /// from before projects does with them (ADR 0045, amended for #851). Refusing such a key is a change of its own.
    @Test("a key this build does not know, at the top or in a project, is read past, and the next save drops it")
    func unknownKeysAreReadPast() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let json = fileWith(projects: "[\(project(2, ["stars": "5"]))]", extra: #","future":1"#)
        try Data(json.utf8).write(to: dir.appendingPathComponent(fileName(id1)))
        let r = repo(dir)
        var cv = try await r.load(id1)
        #expect(cv.sections.projects == [Project(id: EntryID(2), name: "Tides")])
        cv.rename("Renamed")
        _ = try await r.update(cv)
        let written = try String(contentsOf: dir.appendingPathComponent(fileName(id1)), encoding: .utf8)
        #expect(!written.contains("future") && !written.contains("stars") && written.contains(#""projects":[{"#))
    }
}
