import Testing
import PrestoCVPresentation

/// The sections of the editor's form (#696): the summary, then the seven sections of rows in the order the form has
/// always shown them, each with the code of its tile's colour and the count its header shows; and the counters of the
/// rows added and removed, which play the haptics.
@MainActor
@Suite("Editor sections")
struct EditorSectionsTests {

    @Test("the form shows the summary first, then the sections of rows in today's order, interests last")
    func order() {
        let editor = Editing().editor(.blank)

        #expect(editor.formSections == [
            .summary, .experiences, .education, .skills, .languages, .certifications, .profiles, .interests,
        ])
        #expect(editor.formSections.map(\.rows) == [nil] + EditorSection.allCases.map(Optional.some))
    }

    @Test("each section of rows is the form section of its rows")
    func rowsSections() {
        for section in EditorSection.allCases {
            #expect(EditorFormSection(section).rows == section)
        }
    }

    @Test("each section has the tile the design review decided, and no two share one")
    func tiles() {
        let tiles: [EditorFormSection: SectionHue] = Dictionary(
            uniqueKeysWithValues: EditorFormSection.allCases.map { ($0, $0.hue) })

        #expect(tiles == [
            .summary: .iris, .experiences: .azure, .education: .orange, .skills: .violet, .languages: .green,
            .certifications: .mint, .interests: .pink, .profiles: .cyan,
        ])
        #expect(Set(tiles.values).count == EditorFormSection.allCases.count)
    }

    @Test("a header counts the rows of its section, shows no count at none, and the summary never has one")
    func counts() {
        let editor = Editing().editor(.blank)
        for section in editor.formSections {
            #expect(editor.count(of: section) == nil, "\(section) has no row")
        }

        editor.addRow(to: .skills)
        editor.addRow(to: .skills)
        editor.addRow(to: .experiences)
        editor.content.summary = "Nine years in pharmacies."

        #expect(editor.count(of: .skills) == 2)
        #expect(editor.count(of: .experiences) == 1)
        #expect(editor.count(of: .interests) == nil)
        #expect(editor.count(of: .summary) == nil, "the summary is a field, not rows")
    }

    @Test("each row added counts once, wherever it is added")
    func additionsCount() {
        let editor = Editing().editor(.blank)
        #expect(editor.rowsAdded == 0)

        editor.addRow(to: .skills)
        editor.addRow(to: .interests)
        editor.addRow(to: .experiences)

        #expect(editor.rowsAdded == 3)
        #expect(editor.rowsRemoved == 0)
    }

    @Test("a blank row that goes at once counts as removed")
    func blankRemovalCounts() throws {
        let editor = Editing().editor(.blank)
        editor.addRow(to: .skills)
        let row = try #require(editor.addedRow)

        editor.removeRow(in: .skills, id: row)

        #expect(editor.rowsRemoved == 1)
    }

    @Test("a row with text counts as removed only once the person confirms; a cancelled removal counts nothing")
    func confirmedRemovalCounts() throws {
        let editor = Editing().editor(.blank)
        editor.addRow(to: .skills)
        let row = try #require(editor.addedRow)
        editor.content.skills[0].name = "Galenics"

        editor.removeRow(in: .skills, id: row)
        #expect(editor.rowsRemoved == 0, "the removal waits for the person")
        editor.cancelRemoval()
        #expect(editor.rowsRemoved == 0, "a cancelled removal plays nothing")

        editor.removeRow(in: .skills, id: row)
        editor.confirmRemoval()
        #expect(editor.rowsRemoved == 1)
        #expect(editor.content.skills.isEmpty)
    }

    @Test("a confirmation that finds its row gone counts nothing")
    func goneRowCountsNothing() throws {
        let editor = Editing().editor(.blank)
        editor.addRow(to: .skills)
        let row = try #require(editor.addedRow)
        editor.content.skills[0].name = "Galenics"
        editor.removeRow(in: .skills, id: row)

        editor.content.skills = []
        editor.confirmRemoval()

        #expect(editor.rowsRemoved == 0)
    }

    @Test("the rows of the edit mode's delete count one each as they go")
    func listDeleteCounts() {
        let editor = Editing().editor(.blank)
        editor.addRow(to: .interests)
        editor.addRow(to: .interests)

        editor.removeRows(in: .interests, at: [0, 1])

        #expect(editor.rowsRemoved == 2)
    }
}
