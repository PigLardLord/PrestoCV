import Foundation
import Testing
import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// The look picker as the export sheet gives it to the view: the groups of choices, which one is chosen, and what a tap
/// on each item does (#407).
@MainActor
@Suite("Look picker of the export sheet")
struct LookPickerModelTests {

    private typealias Item = LookPickerModel.Item

    private static func sheet(
        design: String? = "modern", palette: String? = "ocean", fonts: String? = "serif"
    ) -> (SheetWorld, ExportSheetViewModel) {
        let world = SheetWorld()
        world.cv = SheetWorld.cv(design: design, palette: palette, fonts: fonts)
        return (world, world.sheet())
    }

    private static func group(_ part: LookPart, of sheet: ExportSheetViewModel) throws -> LookPickerModel.Group {
        try #require(sheet.lookPicker.groups.first { $0.part == part })
    }

    private static func item(_ id: Item.ID, of part: LookPart, in sheet: ExportSheetViewModel) throws -> Item {
        try #require(try group(part, of: sheet).items.first { $0.id == id })
    }

    private static func selected(in sheet: ExportSheetViewModel) -> [[Item.ID]] {
        sheet.lookPicker.groups.map { $0.items.filter(\.isSelected).map(\.id) }
    }

    /// A sheet that offers the designs `d0` to `d<count - 1>` in that order, with the CV in `design`.
    private static func sheet(designs count: Int, design: String) -> (SheetWorld, ExportSheetViewModel) {
        let fake = LookOptionsFake().options()
        let world = SheetWorld()
        world.lookOptions = DrivenLookOptions(LookOptions(
            designs: (0..<count).map { LookOption(id: "d\($0)", nameCode: "design.d\($0)") },
            palettes: fake.palettes, fontSchemes: fake.fontSchemes, defaultDesign: "d0", ownLooks: [:], status: .ready
        ))
        world.cv = SheetWorld.cv(design: design, palette: "ocean", fonts: "serif")
        return (world, world.sheet())
    }

    private static func ids(_ items: [Item]) -> [Item.ID] { items.map(\.id) }

    private static func offered(_ ids: String...) -> [Item.ID] { ids.map { .offered($0) } }

    // MARK: - The groups

    @Test("The picker shows the design first, then the colours, then the fonts, as the approved export sheet does")
    func groupsInOrder() {
        let (_, sheet) = Self.sheet()

        #expect(sheet.lookPicker.groups.map(\.part) == [.design, .palette, .fonts])
    }

    @Test("The designs' row starts with the one in use; fonts and colours with the design's own; then the app's order")
    func itemsInOrder() {
        let (_, sheet) = Self.sheet()

        #expect(sheet.lookPicker.groups.map { $0.items.map(\.id) } == [
            [.offered("modern"), .offered("classic")],
            [.designsOwn, .offered("ocean"), .offered("forest")],
            [.designsOwn, .offered("sans"), .offered("serif")]
        ])
    }

    @Test("The choices are named by the codes the app gives them, in its order, and drawn with their samples")
    func namesAreTheCodes() {
        let (_, sheet) = Self.sheet()
        let offered = sheet.lookPicker.groups.map { group in
            group.all.compactMap { item -> LookChoice? in
                guard case .offered(let choice) = item.kind else { return nil }
                return choice
            }
        }

        #expect(offered == [sheet.lookChoices.designs, sheet.lookChoices.palettes, sheet.lookChoices.fontSchemes])
    }

    // MARK: - What is chosen

    @Test("The look the CV keeps is chosen in each group, and nothing else")
    func selectedByID() {
        let (_, sheet) = Self.sheet()

        #expect(Self.selected(in: sheet) == [[.offered("modern")], [.offered("ocean")], [.offered("serif")]])
    }

    @Test("A CV that keeps no colour and no fonts has the design's own chosen")
    func noValueSelectsTheDesignsOwn() {
        let (_, sheet) = Self.sheet(palette: nil, fonts: nil)

        #expect(Self.selected(in: sheet) == [[.offered("modern")], [.designsOwn], [.designsOwn]])
    }

    @Test("The design's own is drawn with the palette and fonts of the design shown, as the PDF sets them")
    func designsOwnShowsTheDesignsSample() throws {
        let (_, sheet) = Self.sheet(palette: nil, fonts: nil)

        #expect(try Self.item(.designsOwn, of: .palette, in: sheet).kind == .designsOwn(LookChoice.Sample(LookOptionsFake.forest)))
        #expect(try Self.item(.designsOwn, of: .fonts, in: sheet).kind == .designsOwn(.typeface(.serif)))

        sheet.choose(design: "classic")

        #expect(try Self.item(.designsOwn, of: .palette, in: sheet).kind == .designsOwn(LookChoice.Sample(LookOptionsFake.ocean)))
        #expect(try Self.item(.designsOwn, of: .fonts, in: sheet).kind == .designsOwn(.typeface(.system)))
    }

    // MARK: - A look from an earlier version

    @Test("A colour the app no longer offers is one more item, last and chosen, and only its group says so")
    func anUnknownIDAddsOneKeptItem() throws {
        let (_, sheet) = Self.sheet(palette: "sunset")
        let palettes = try Self.group(.palette, of: sheet)

        #expect(palettes.items.map(\.id) == [.designsOwn, .offered("ocean"), .offered("forest"), .kept])
        #expect(palettes.items.filter(\.isSelected).map(\.id) == [.kept])
        #expect(palettes.items.filter(\.isKept).count == 1)
        #expect(sheet.lookPicker.groups.map(\.keepsAnEarlierLook) == [false, true, false])
    }

    @Test("Each group names its chosen item, the one its row opens on, a kept one too")
    func eachGroupNamesItsChosenItem() {
        let (_, sheet) = Self.sheet(palette: "sunset", fonts: nil)

        #expect(sheet.lookPicker.groups.map(\.chosen) == [
            LookPickerModel.ChosenCard(id: .offered("modern"), place: 0),
            LookPickerModel.ChosenCard(id: .kept, place: 3),
            LookPickerModel.ChosenCard(id: .designsOwn, place: 0)
        ])
    }

    @Test("A design no longer offered is kept, first in the row, last of all; the design's own follows the PDF's design")
    func anUnknownDesignIsKept() throws {
        let (_, sheet) = Self.sheet(design: "retro", palette: nil, fonts: nil)

        #expect(try Self.group(.design, of: sheet).items.map(\.id) == [.kept, .offered("classic"), .offered("modern")])
        #expect(try Self.group(.design, of: sheet).all.map(\.id) == [.offered("classic"), .offered("modern"), .kept])
        #expect(Self.selected(in: sheet) == [[.kept], [.designsOwn], [.designsOwn]])
        #expect(try Self.item(.designsOwn, of: .palette, in: sheet).kind == .designsOwn(LookChoice.Sample(LookOptionsFake.ocean)),
                "the PDF of a design the app does not have is made with the default one, classic")
    }

    @Test("Another choice replaces the kept item: it goes at once, and the choice goes to the CV")
    func theKeptItemGoesAfterAChoice() async throws {
        let (world, sheet) = Self.sheet(palette: "sunset")
        sheet.start()
        await world.passThePause(thenExports: 1)

        sheet.pick(try Self.item(.offered("ocean"), of: .palette, in: sheet))

        #expect(try Self.group(.palette, of: sheet).items.map(\.id) == [.designsOwn, .offered("ocean"), .offered("forest")])
        #expect(Self.selected(in: sheet)[1] == [.offered("ocean")])
        #expect(world.looks == [ChosenLook(look: EditorLook(design: "modern", palette: "ocean", fonts: "serif"), parts: [.palette])])
    }

    // MARK: - A tap

    @Test("A tap on a choice of each group chooses that part of the look")
    func aTapChoosesThePart() async throws {
        let (world, sheet) = Self.sheet()
        sheet.start()
        await world.passThePause(thenExports: 1)

        sheet.pick(try Self.item(.offered("classic"), of: .design, in: sheet))
        sheet.pick(try Self.item(.offered("sans"), of: .fonts, in: sheet))
        sheet.pick(try Self.item(.offered("forest"), of: .palette, in: sheet))

        #expect(world.looks == [
            ChosenLook(look: EditorLook(design: "classic", palette: "ocean", fonts: "serif"), parts: [.design]),
            ChosenLook(look: EditorLook(design: "classic", palette: "ocean", fonts: "sans"), parts: [.fonts]),
            ChosenLook(look: EditorLook(design: "classic", palette: "forest", fonts: "sans"), parts: [.palette])
        ])
        #expect(Self.selected(in: sheet) == [[.offered("classic")], [.offered("forest")], [.offered("sans")]])
    }

    @Test("A tap on the design's own leaves the colour or the fonts to the design")
    func aTapOnTheDesignsOwnSendsNone() async throws {
        let (world, sheet) = Self.sheet()
        sheet.start()
        await world.passThePause(thenExports: 1)

        sheet.pick(try Self.item(.designsOwn, of: .palette, in: sheet))
        sheet.pick(try Self.item(.designsOwn, of: .fonts, in: sheet))

        #expect(world.looks == [
            ChosenLook(look: EditorLook(design: "modern", palette: nil, fonts: "serif"), parts: [.palette]),
            ChosenLook(look: EditorLook(design: "modern", palette: nil, fonts: nil), parts: [.fonts])
        ])
        #expect(Self.selected(in: sheet) == [[.offered("modern")], [.designsOwn], [.designsOwn]])
    }

    @Test("A tap on the kept item does nothing: it is already the look of the PDF")
    func aTapOnTheKeptItemDoesNothing() async throws {
        let (world, sheet) = Self.sheet(palette: "sunset")
        sheet.start()
        await world.passThePause(thenExports: 1)
        await settle()

        sheet.pick(try Self.item(.kept, of: .palette, in: sheet))
        world.passThePause()
        await settle()

        #expect(world.looks.isEmpty)
        #expect(world.exporter.calls == 1)
        #expect(sheet.shownLook == EditorLook(design: "modern", palette: "sunset", fonts: "serif"))
    }

    // MARK: - The row of designs and all of them

    @Test("The row holds the design in use, then the app's order, up to six; all the designs hold every one, in order")
    func theRowHoldsSixAndAllHoldEvery() throws {
        let (_, sheet) = Self.sheet(designs: 8, design: "d6")
        let designs = try Self.group(.design, of: sheet)

        #expect(Self.ids(designs.items) == Self.offered("d6", "d0", "d1", "d2", "d3", "d4"))
        #expect(Self.ids(designs.all) == Self.offered("d0", "d1", "d2", "d3", "d4", "d5", "d6", "d7"))
        #expect(designs.all.filter(\.isSelected).map(\.id) == Self.offered("d6"))
    }

    @Test("Only the designs open a page of all of them; the colours and the fonts show every choice in their row")
    func onlyTheDesignsOpenAll() throws {
        let (_, sheet) = Self.sheet(designs: 8, design: "d0")

        #expect(sheet.lookPicker.groups.map(\.opensAll) == [true, false, false])
        #expect(try Self.group(.palette, of: sheet).all == Self.group(.palette, of: sheet).items)
    }

    @Test("A design picked in the row moves no card of the row: the one picked is chosen where it stands")
    func aPickInTheRowMovesNothing() async throws {
        let (world, sheet) = Self.sheet(designs: 8, design: "d3")
        sheet.start()
        await world.passThePause(thenExports: 1)

        sheet.pick(try Self.item(.offered("d1"), of: .design, in: sheet))

        let designs = try Self.group(.design, of: sheet)
        #expect(Self.ids(designs.items) == Self.offered("d3", "d0", "d1", "d2", "d4", "d5"))
        #expect(designs.chosen == LookPickerModel.ChosenCard(id: .offered("d1"), place: 2))
    }

    @Test("A pick in the row after a kept design moves no card: the next design takes the kept one's place")
    func aPickAfterAKeptDesignMovesNothing() async throws {
        let (world, sheet) = Self.sheet(designs: 8, design: "retro")
        sheet.start()
        await world.passThePause(thenExports: 1)
        #expect(Self.ids(try Self.group(.design, of: sheet).items) == [.kept] + Self.offered("d0", "d1", "d2", "d3", "d4"))

        sheet.pick(try Self.item(.offered("d2"), of: .design, in: sheet))

        let designs = try Self.group(.design, of: sheet)
        #expect(Self.ids(designs.items) == Self.offered("d5", "d0", "d1", "d2", "d3", "d4"))
        #expect(designs.chosen == LookPickerModel.ChosenCard(id: .offered("d2"), place: 3))
    }

    @Test("When the row holds every design, a pick after a kept design leaves the row one card shorter")
    func aPickAfterAKeptDesignInAFullRowShortensIt() async throws {
        let (world, sheet) = Self.sheet(designs: 3, design: "retro")
        sheet.start()
        await world.passThePause(thenExports: 1)

        sheet.pick(try Self.item(.offered("d1"), of: .design, in: sheet))

        #expect(Self.ids(try Self.group(.design, of: sheet).items) == Self.offered("d0", "d1", "d2"),
                "with every design in the row, no other can take the kept design's place")
    }

    @Test("A design chosen among all of them that the row does not show starts the row, and applies at once")
    func aDesignChosenAmongAllStartsTheRow() async throws {
        let (world, sheet) = Self.sheet(designs: 8, design: "d0")
        sheet.start()
        await world.passThePause(thenExports: 1)
        let seventh = try #require(try Self.group(.design, of: sheet).all.first { $0.id == .offered("d7") })

        sheet.pick(seventh)

        #expect(Self.ids(try Self.group(.design, of: sheet).items) == Self.offered("d7", "d0", "d1", "d2", "d3", "d4"))
        let chosen = EditorLook(design: "d7", palette: "ocean", fonts: "serif")
        #expect(world.looks == [ChosenLook(look: chosen, parts: [.design])])
        #expect(sheet.shownLook.design == "d7")
    }

    @Test("A design chosen among all of them that the row shows moves no card of the row")
    func aDesignInTheRowChosenAmongAllMovesNothing() async throws {
        let (world, sheet) = Self.sheet(designs: 8, design: "d0")
        sheet.start()
        await world.passThePause(thenExports: 1)

        sheet.pick(try #require(try Self.group(.design, of: sheet).all.first { $0.id == .offered("d4") }))

        #expect(Self.ids(try Self.group(.design, of: sheet).items) == Self.offered("d0", "d1", "d2", "d3", "d4", "d5"))
    }

    @Test("The page of all the designs opens and closes, and the sheet's end closes it")
    func allTheDesignsOpenAndClose() {
        let (_, sheet) = Self.sheet()
        #expect(!sheet.showsAllDesigns)

        sheet.openAllDesigns()
        #expect(sheet.showsAllDesigns)
        sheet.closeAllDesigns()
        #expect(!sheet.showsAllDesigns)

        sheet.openAllDesigns()
        sheet.stop()
        #expect(!sheet.showsAllDesigns)
    }
}
