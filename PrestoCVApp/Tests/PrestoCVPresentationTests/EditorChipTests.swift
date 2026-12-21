import Testing
import PrestoCVPresentation

/// The skills and the interests as chips (#697): what each chip says, and the sheet that edits one.
@MainActor
@Suite("Editor chips")
struct EditorChipTests {

    /// An editor with the skills named `names`, each with the level of the same place in `levels`.
    private func editor(skills names: [String], levels: [Int?]) -> EditorViewModel {
        let editor = Editing().editor(.blank)
        for (name, level) in zip(names, levels) {
            editor.addRow(to: .skills)
            editor.content.skills[editor.content.skills.count - 1].name = name
            editor.content.skills[editor.content.skills.count - 1].level = level
        }
        editor.rowWasShown()
        return editor
    }

    // MARK: What a chip says

    @Test("a skill's chip carries its name and its level out of the editor's levels")
    func skillChipCarriesItsLevel() {
        let editor = editor(skills: ["Galenica", "Farmacovigilanza"], levels: [4, nil])

        let chips = editor.chips(in: .skills)

        #expect(chips.map(\.name) == [.text("Galenica"), .text("Farmacovigilanza")])
        #expect(chips.map(\.level) == [ChipLevel(value: 4, scale: 5), nil])
        #expect(chips.map(\.id) == editor.content.skills.map(\.id))
    }

    @Test("a level the editor does not offer shows no level, so the chip shows the name only", arguments: [0, 6, -1])
    func unreadableLevelShowsNone(_ level: Int) {
        let editor = editor(skills: ["Galenica"], levels: [level])

        #expect(editor.chips(in: .skills).map(\.level) == [nil])
    }

    @Test("a chip with no name takes the name a row of its section with none is given")
    func blankNameFallsBack() {
        let editor = editor(skills: ["  "], levels: [3])
        editor.addRow(to: .interests)

        #expect(editor.chips(in: .skills).map(\.name) == [.placeholder(.skills)])
        #expect(editor.chips(in: .skills).map(\.level) == [ChipLevel(value: 3, scale: 5)])
        #expect(editor.chips(in: .interests).map(\.name) == [.placeholder(.interests)])
    }

    @Test("an interest's chip carries its name and never a level")
    func interestChipHasNoLevel() {
        let editor = Editing().editor(.blank)
        editor.addRow(to: .interests)
        editor.content.interests[0].text = " Fotografia "

        #expect(editor.chips(in: .interests).map(\.name) == [.text("Fotografia")])
        #expect(editor.chips(in: .interests).map(\.level) == [nil])
    }

    @Test("only the skills and the interests show as chips")
    func onlyTwoSectionsShowAsChips() {
        let editor = Editing().editor(.blank)
        editor.addRow(to: .languages)

        #expect(EditorSection.allCases.filter(\.showsAsChips) == [.skills, .interests])
        #expect(editor.chips(in: .languages).isEmpty)
    }

    // MARK: The sheet

    @Test("Add adds a chip at the end, names it as the row just added and opens its sheet")
    func addOpensTheSheet() {
        let editor = editor(skills: ["Galenica"], levels: [4])

        editor.addChip(to: .skills)

        let added = editor.content.skills.last?.id
        #expect(editor.content.skills.count == 2)
        #expect(editor.addedRow == added)
        #expect(editor.openedChip?.section == .skills)
        #expect(editor.openedChip?.row == added)
    }

    @Test("a tap on a chip opens its sheet; a row that is not there, or not a chip, opens none")
    func openChipOpensItsSheet() throws {
        let editor = editor(skills: ["Galenica"], levels: [4])
        editor.addRow(to: .languages)
        let skill = try #require(editor.content.skills.first?.id)
        let language = try #require(editor.content.languages.first?.id)

        editor.openChip(in: .languages, id: language)
        #expect(editor.openedChip == nil)
        editor.openChip(in: .interests, id: skill)
        #expect(editor.openedChip == nil)

        editor.openChip(in: .skills, id: skill)
        #expect(editor.openedChip?.section == .skills)
        #expect(editor.openedChip?.row == skill)
    }

    @Test("closing the sheet of a blank chip with no level removes it; a name or a level keeps it")
    func closingABlankChipRemovesIt() throws {
        let editor = Editing().editor(.blank)
        editor.addChip(to: .skills)
        editor.closeChip()
        #expect(editor.content.skills.isEmpty)
        #expect(editor.openedChip == nil)
        #expect(editor.addedRow == nil)

        editor.addChip(to: .skills)
        editor.content.skills[0].level = 2
        editor.closeChip()
        editor.addChip(to: .interests)
        editor.content.interests[0].text = "Fotografia"
        editor.closeChip()

        #expect(editor.content.skills.map(\.level) == [2])
        #expect(editor.content.interests.map(\.text) == ["Fotografia"])
        #expect(editor.openedChip == nil)
    }

    @Test("Delete of a chip with text asks first, and the sheet closes once the chip is gone")
    func deleteAsksThenCloses() throws {
        let editor = editor(skills: ["Galenica"], levels: [4])
        let skill = try #require(editor.content.skills.first?.id)
        editor.openChip(in: .skills, id: skill)

        editor.removeChip(in: .skills, id: skill)
        #expect(editor.pendingRemoval?.row == skill)
        #expect(editor.asksToRemoveChip(skill, inItsSheet: true))
        #expect(!editor.asksToRemoveChip(skill, inItsSheet: false))
        #expect(editor.removedChips == 0)

        editor.confirmChipRemoval()

        #expect(editor.content.skills.isEmpty)
        #expect(editor.openedChip == nil)
        #expect(editor.removedChips == 1)
    }

    @Test("a cancelled Delete keeps the chip and counts no removal")
    func cancelledDeleteKeepsIt() throws {
        let editor = editor(skills: ["Galenica"], levels: [4])
        let skill = try #require(editor.content.skills.first?.id)

        editor.removeChip(in: .skills, id: skill)
        #expect(editor.asksToRemoveChip(skill, inItsSheet: false))
        editor.cancelRemoval()
        editor.confirmChipRemoval()

        #expect(editor.content.skills.map(\.id) == [skill])
        #expect(editor.removedChips == 0)
    }

    @Test("Delete of a blank chip removes it at once and counts it")
    func blankChipGoesAtOnce() throws {
        let editor = Editing().editor(.blank)
        editor.addRow(to: .interests)
        let interest = try #require(editor.content.interests.first?.id)

        editor.removeChip(in: .interests, id: interest)

        #expect(editor.content.interests.isEmpty)
        #expect(editor.pendingRemoval == nil)
        #expect(editor.removedChips == 1)
    }
}
