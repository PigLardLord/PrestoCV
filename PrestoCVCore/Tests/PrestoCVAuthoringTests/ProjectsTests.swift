import Testing
import Foundation
import PrestoCVDomain
import PrestoCVCoreTestSupport

private let link = WebLink("https://example.org/tides")!

/// A project with a name only, and no id.
private func project(_ name: String) -> Project { Project(name: name) }

/// A CV with a name, so that only its projects can make a check fail.
private func named(projects: [Project]) -> CV {
    CV(id: id1, personal: PersonalDetails(fullName: "Ada"), sections: CVSections(projects: projects))
}

@Suite("#851 · a CV keeps its projects, which no screen shows yet")
struct ProjectsTests {
    @Test("a project holds a name, a link, a period, a description and the technologies it was built with")
    func values() throws {
        let start = try #require(PartialDate(year: 2024, month: 2))
        let period = try #require(Period(start: start, end: .current))
        let tides = Project(name: "Tide Tables", link: link, period: period, description: "An app for sailors.",
                            technologies: ["Swift", "SwiftUI"])
        #expect(tides.name == "Tide Tables" && tides.link == link && tides.period == period)
        #expect(tides.description == "An app for sailors." && tides.technologies == ["Swift", "SwiftUI"])
        #expect(tides.id == nil)
        #expect(Project(name: "Notes")
                    == Project(name: "Notes", link: nil, period: nil, description: "", technologies: []))
    }

    @Test("the technologies follow the list rule of the interests: one line each, trimmed, none empty, no two alike")
    func technologiesFollowTheListRule() {
        var tides = Project(name: "Tide Tables", technologies: [" Swift ", "swift", "", "Swift\tUI", "Kotlin", " \n"])
        #expect(tides.technologies == ["Swift", "Swift UI", "Kotlin"])
        tides.technologies = ["Go", "go ", "\u{202E}Rust"]
        #expect(tides.technologies == ["Go", "Rust"])
    }

    @Test("a CV numbers its projects after every other section, so a CV without projects keeps the ids it had")
    func numberedAfterEveryOtherSection() {
        let cv = CV(id: id1, sections: CVSections(experiences: [Experience(role: "Engineer", company: "Analytical")],
                                                  profiles: [ProfileLink(platform: "GitHub", link: link)],
                                                  projects: [project("Tide Tables"), project("Notes")],
                                                  interests: ["Chess"]))
        #expect(cv.sections.experiences.map(\.id?.number) == [1])
        #expect(cv.sections.profiles.map(\.id?.number) == [2])
        #expect(cv.sections.projects.map(\.id?.number) == [3, 4])
    }

    @Test("a project keeps its id through an edit and a move; a copy and a new project get ids no entry had")
    func projectIDsThroughEdits() {
        var cv = CV(id: id1, sections: CVSections(skills: [Skill(name: "Swift")],
                                                  projects: [project("Tide Tables"), project("Notes")]))
        var sections = cv.sections
        sections.projects[0].name = "Tides"
        sections.projects.swapAt(0, 1)
        sections.projects.append(sections.projects[0])
        sections.projects.append(project("Charts"))
        cv.setSections(sections)
        #expect(cv.sections.projects.map(\.name) == ["Notes", "Tides", "Notes", "Charts"])
        #expect(cv.sections.projects.map(\.id?.number) == [3, 2, 4, 5])
    }

    @Test("ids are unique across the projects and the other sections: no entry takes a project's id, nor the reverse")
    func idsAreUniqueWithTheOtherSections() throws {
        var cv = CV(id: id1, sections: CVSections(projects: [project("Tide Tables")]))
        #expect(cv.sections.projects.map(\.id?.number) == [1])
        var sections = cv.sections
        sections.skills = [Skill(name: "Swift")]
        cv.setSections(sections)
        #expect(cv.sections.skills.map(\.id?.number) == [2])
        sections = cv.sections
        sections.projects.append(Project(id: try #require(cv.sections.skills.first?.id), name: "Notes"))
        cv.setSections(sections)
        #expect(cv.sections.skills.map(\.id?.number) == [2] && cv.sections.projects.map(\.id?.number) == [1, 3])
    }

    @Test("a duplicate keeps the projects with their ids, and so does a text written onto the stored CV")
    func duplicateAndHoldingCarryTheProjects() throws {
        let cv = named(projects: [project("Tide Tables"), Project(name: "Notes", link: link)])
        let copy = cv.duplicated(as: CVID(UUID(uuidString: "22222222-2222-2222-2222-222222222222")!), title: "Copy")
        #expect(copy.sections.projects == cv.sections.projects && copy.sections.projects.map(\.id?.number) == [1, 2])
        let stored = CV(id: id1, personal: PersonalDetails(fullName: "Ada"))
        #expect(stored.holding(contentOf: cv).sections.projects == cv.sections.projects)
    }

    @Test("no mark of the draft can name a project: a mark of any field on a project's id is outside the sections")
    func noMarkNamesAProject() throws {
        var cv = named(projects: [project("Tide Tables")])
        let id = try #require(cv.sections.projects.first?.id)
        for field in EntryField.allCases {
            #expect(throws: DraftError.placeOutsideSections) {
                try cv.setDraft(DraftBlock(origins: [.entry(field, id): .imported], notPlaced: []))
            }
        }
        #expect(cv.draft == nil)
    }

    @Test("an edit, a move or a removal of the projects keeps every mark of the other entries")
    func projectEditsKeepTheMarks() throws {
        var cv = CV(id: id1, sections: CVSections(experiences: [Experience(role: "Engineer", company: "Analytical")],
                                                  projects: [project("Tide Tables"), project("Notes")]))
        let role = cv.sections.place(.experienceRole, at: 0)
        try cv.setDraft(DraftBlock(origins: [role: .imported], notPlaced: []))
        var sections = cv.sections
        sections.projects[0].description = "An app for sailors."
        sections.projects.reverse()
        sections.projects.removeLast()
        cv.setSections(sections)
        #expect(cv.draft?.origins == [role: .imported])
    }

    @Test("a project alone is enough to save, as an entry of any section is, even one with nothing written")
    func aProjectIsContent() {
        #expect(CV(id: id1, sections: CVSections(projects: [project("")])).saveCheck() == .ok)
    }

    @Test("a project above a limit is cvTooLarge, naming no field, since no screen shows projects yet")
    func projectLimits() {
        let long = String(repeating: "a", count: 10_001)
        let manyBytes = String(repeating: "é", count: 8_193)
        #expect(named(projects: [Project(name: long)]).saveCheck() == .cvTooLarge)
        #expect(named(projects: [Project(name: "Tides", description: long)]).saveCheck() == .cvTooLarge)
        #expect(named(projects: [Project(name: "Tides", description: manyBytes)]).saveCheck() == .cvTooLarge)
        #expect(named(projects: [Project(name: "Tides", technologies: [long])]).saveCheck() == .cvTooLarge)
        #expect(named(projects: (0..<200).map { project("p\($0)") }).saveCheck() == .ok)
        #expect(named(projects: (0..<201).map { project("p\($0)") }).saveCheck() == .cvTooLarge)
        func built(with count: Int) -> CV {
            named(projects: [Project(name: "Tides", technologies: (0..<count).map { "t\($0)" })])
        }
        #expect(built(with: 200).saveCheck() == .ok)
        #expect(built(with: 201).saveCheck() == .cvTooLarge)
    }

    @Test("the texts and links of the projects count in the total of the CV")
    func projectsCountInTheTotal() {
        let tools = ["Swift", "Kotlin"]
        let own = link.value.utf8.count + tools.reduce(0) { $0 + $1.utf8.count } + "Tides".utf8.count
        func big(extra: Int) -> CV {
            var projects = (0..<26).map { _ in Project(name: "", description: String(repeating: "a", count: 10_000)) }
            // 26 texts of 10,000 bytes leave 2,144 of the 262,144 a CV may hold
            let rest = String(repeating: "a", count: 2_144 - own + extra)
            projects.append(Project(name: "Tides", link: link, description: rest, technologies: tools))
            return CV(id: id1, sections: CVSections(projects: projects))
        }
        #expect(big(extra: 0).saveCheck() == .ok)
        #expect(big(extra: 1).saveCheck() == .cvTooLarge)
    }
}
