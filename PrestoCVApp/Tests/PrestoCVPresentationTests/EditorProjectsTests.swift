import Foundation
import Testing
import PrestoCVCoreTestSupport
import PrestoCVDomain
@testable import PrestoCVPresentation

/// Two projects, as a CV holds them before any screen shows them (#851).
private let projects = [
    Project(name: "Tide Tables", link: WebLink("https://example.org/tides"), description: "An app for sailors.",
            technologies: ["Swift"]),
    Project(name: "Notes"),
]

/// The CV the autosave took to the store last.
@MainActor
private func lastWritten(_ world: Editing) throws -> CV { try #require(world.editing.writes.withLock { $0.last }) }

/// The form shows no project yet: it keeps the projects of the CV it stands on as they are, with their ids, through
/// every write, a copy and an export, until the editor learns them (#819).
@MainActor
@Suite("#851 · the editor keeps the projects it does not show")
struct EditorProjectsTests {
    /// A CV in the store with a job and the two projects.
    private func stored(_ world: Editing) async throws -> CV {
        try await world.editing.store.create(CV(
            id: world.editing.ids.next(), personal: PersonalDetails(fullName: "Mara Ellison"),
            sections: CVSections(experiences: [Experience(role: "Engineer", company: "Acme")], projects: projects)))
    }

    @Test("the form's text applied to a CV keeps the CV's projects, with their ids, whatever the form's rows became")
    func appliedKeepsTheProjects() throws {
        let cv = CV(id: SequentialIDGenerator().next(),
                    sections: CVSections(skills: [Skill(name: "Swift")], projects: projects))
        var content = EditorContent(cv)
        content.skills.removeAll()
        content.fullName = "Mara Ellison"
        let applied = content.applied(to: cv)
        #expect(applied.sections.projects == cv.sections.projects)
        #expect(applied.sections.projects.map(\.id?.number) == [2, 3])
        #expect(applied.sections.skills.isEmpty && applied.personal.fullName == "Mara Ellison")
    }

    @Test("an edit of the form writes the CV with its projects as they were, and the store keeps them")
    func editKeepsTheProjects() async throws {
        let world = Editing()
        let cv = try await stored(world)
        let editor = await world.editor(on: cv)

        editor.content.experiences[0].role = "Senior Engineer"
        await world.passThePause(thenWrites: 1)

        #expect(try lastWritten(world).sections.projects == cv.sections.projects)
        await waitUntil("the write stored") { (try? await world.editing.inStore(cv.id).revision) == 2 }
        let inStore = try await world.editing.inStore(cv.id)
        #expect(inStore.sections.projects == cv.sections.projects)
        #expect(inStore.sections.experiences[0].role == "Senior Engineer")
    }

    @Test("a row added to the form gets an id no project has, so every project keeps its id through the write")
    func aNewRowTakesNoProjectsID() async throws {
        let world = Editing()
        let cv = try await stored(world)
        #expect(cv.sections.experiences.map(\.id?.number) == [1] && cv.sections.projects.map(\.id?.number) == [2, 3])
        let editor = await world.editor(on: cv)

        editor.addRow(to: .skills)
        editor.content.skills[0].name = "Swift"
        await world.passThePause(thenWrites: 1)

        let written = try lastWritten(world)
        #expect(written.sections.projects.map(\.id?.number) == [2, 3])
        #expect(written.sections.skills.map(\.id?.number) == [4])
    }

    @Test("rows taken from another editor never take a project's id: the project keeps it through every autosave")
    func rowsFromAnotherCVTakeNoProjectsID() async throws {
        let world = Editing()
        let onlyProject = try await world.editing.store.create(CV(id: world.editing.ids.next(),
                                                                  sections: CVSections(projects: [projects[0]])))
        let withSkill = try await world.editing.store.create(CV(id: world.editing.ids.next(),
                                                                sections: CVSections(skills: [Skill(name: "Swift")])))
        #expect(onlyProject.sections.projects.map(\.id?.number) == [1])
        #expect(withSkill.sections.skills.map(\.id?.number) == [1])
        let source = await world.editor(on: withSkill)
        let destination = await world.editor(on: onlyProject)

        destination.content.skills = source.content.skills
        await world.passThePause(thenWrites: 1)
        #expect(try lastWritten(world).sections.projects.map(\.id?.number) == [1])
        #expect(try lastWritten(world).sections.skills.map(\.id?.number) == [2])

        destination.addRow(to: .skills)
        destination.content.skills[1].name = "Kotlin"
        await world.passThePause(thenWrites: 2)
        #expect(try lastWritten(world).sections.projects.map(\.id?.number) == [1])
        #expect(try lastWritten(world).sections.skills.map(\.id?.number) == [2, 3])
        await waitUntil("both writes stored") { (try? await world.editing.inStore(onlyProject.id).revision) == 3 }
        #expect(try await world.editing.inStore(onlyProject.id).sections.projects == onlyProject.sections.projects)
    }

    @Test("a copy saved after a conflict carries the projects, and so does the CV the editor gives the export")
    func copyAndExportCarryTheProjects() async throws {
        let world = Editing()
        let cv = try await stored(world)
        let editor = await world.editor(on: cv)
        #expect(editor.exportSnapshot()?.cv.sections.projects == cv.sections.projects)

        try await world.editing.otherWindowSaves(cv, fullName: "Tobias Renn")
        editor.type(\.fullName, "Mara Ellison-Renn")
        await editor.saveNow()
        #expect(editor.saveStatus == .conflict)
        await editor.saveAsCopy()

        let copies = try await world.editing.store.list().cvs.filter { $0.id != cv.id }
        #expect(copies.count == 1 && copies.first?.sections.projects == cv.sections.projects)
    }
}
