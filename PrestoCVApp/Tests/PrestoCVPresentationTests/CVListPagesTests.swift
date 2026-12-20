import Testing
import PrestoCVApplication
import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// The list shows each CV's page (#694): a row carries the look its CV is printed in, the list says how its CVs are
/// arranged (the latest as a card over the others, one CV on a page of its own, or rows alone beside the editor), a copy
/// says which CV it made, and the haptics hear of a copy or a removal only once the store took it.
@MainActor
@Suite("CV list pages")
struct CVListPagesTests {

    // MARK: The look of a row

    @Test("a row carries the look its CV keeps: the design, its name's code, its sketch and the palette's two colours")
    func aRowCarriesItsLook() async throws {
        let world = Browsing()
        _ = try await world.stored(title: "Backend", design: DesignChoice(design: "modern", palette: "ocean"))

        let list = await world.loadedList()

        let look = try #require(list.rows.first?.look)
        #expect(look.design == "modern")
        #expect(look.designName == "design.modern")
        #expect(look.palette == "ocean")
        #expect(look.sketch == .modern)
        guard case .colors(let primary, let background) = LookOptionsFake.ocean else { return }
        #expect(look.primary == LookChoice.RGB(primary))
        #expect(look.background == LookChoice.RGB(background))
    }

    @Test("a CV that keeps no palette takes its design's own; a CV that keeps no look takes the default design's")
    func aRowFallsBackToTheDesignsOwnLook() async throws {
        let world = Browsing()
        _ = try await world.stored(title: "No look")
        _ = try await world.stored(title: "Modern", design: DesignChoice(design: "modern"))

        let list = await world.loadedList()

        let looks = list.rows.map(\.look)
        #expect(looks.map { $0?.design } == ["modern", "classic"])
        #expect(looks.map { $0?.palette } == ["forest", "ocean"])
        #expect(looks.map { $0?.sketch } == [.modern, .plain])
    }

    @Test("a CV whose design the app does not offer takes the default design and its palette")
    func anUnknownDesignTakesTheDefault() async throws {
        let world = Browsing()
        _ = try await world.stored(title: "Gone", design: DesignChoice(design: "retired"))

        let list = await world.loadedList()

        let look = try #require(list.rows.first?.look)
        #expect(look.design == "classic")
        #expect(look.palette == "ocean")
    }

    @Test("while the options cannot give the palette's colours the row has no look, and it gets one when they change")
    func theLookFollowsTheOptions() async throws {
        let world = Browsing()
        let full = LookOptionsFake().options()
        let options = DrivenLookOptions(LookOptions(
            designs: full.designs, palettes: [], fontSchemes: full.fontSchemes, defaultDesign: full.defaultDesign,
            ownLooks: full.ownLooks, status: .checking
        ))
        _ = try await world.stored(title: "Backend")
        let list = world.list(looks: options)
        await list.load()
        #expect(list.rows.first?.look == nil, "no palette is known yet")

        let watch = Task { await list.watchLooks() }
        defer { watch.cancel() }
        await waitUntil("the list watches the options") { options.watching == 1 }
        options.tell(full)
        await waitUntil("the row gets its look") { list.rows.first?.look != nil }

        #expect(list.rows.first?.look?.palette == "ocean")
    }

    @Test("each bundled design has a sketch of its own; any other design is drawn plain",
          arguments: [("professional", CVPageSketch.professional), ("modern", .modern), ("minimal", .minimal),
                      ("compact", .compact), ("classic", .plain), ("", .plain)])
    func sketchOfEachDesign(design: String, sketch: CVPageSketch) {
        #expect(CVPageSketch(design: design) == sketch)
    }

    // MARK: Arrangement

    @Test("with two CVs or more the latest is a card over the others on a phone; one CV has a page of its own")
    func arrangementOnAPhone() async throws {
        let world = Browsing()
        let list = await world.loadedList()
        #expect(list.arrangement(on: .phone) == .empty)

        let first = try await world.stored(title: "First")
        await list.load()
        #expect(list.arrangement(on: .phone) == .oneCV)
        #expect(list.latest?.reference == world.reference(first))
        #expect(list.others.isEmpty)

        let second = try await world.stored(title: "Second")
        let third = try await world.stored(title: "Third")
        await list.load()
        #expect(list.arrangement(on: .phone) == .cardAndOthers)
        #expect(list.latest?.reference == world.reference(third), "the store lists the newest first")
        #expect(list.others.map(\.reference) == [second, first].map(world.reference))
    }

    @Test("a sidebar beside the editor shows rows alone, whatever the count", arguments: [ListDevice.pad, .mac])
    func arrangementBesideTheEditor(device: ListDevice) async throws {
        let world = Browsing()
        _ = try await world.stored(title: "First")
        let list = await world.loadedList()
        #expect(list.arrangement(on: device) == .rows)

        _ = try await world.stored(title: "Second")
        await list.load()
        #expect(list.arrangement(on: device) == .rows)
    }

    // MARK: Copies and removals

    @Test("a copy names the CV it made, which the list shows first; a copy that failed names none")
    func duplicateNamesTheCopy() async throws {
        let world = Browsing()
        let cv = try await world.stored(title: "Backend")
        let list = await world.loadedList()

        let copy = try #require(await list.duplicate(world.reference(cv), title: "Copy of Backend"))

        #expect(list.rows.first?.reference == copy)
        #expect(copy != world.reference(cv))
        world.editing.duplicateErrors.withLock { $0 = [.unavailable] }
        #expect(await list.duplicate(world.reference(cv), title: "Copy of Backend") == nil)
    }

    @Test("a copy or a removal the store took is told once each; the tap, a failure and a rename tell nothing")
    func completedChangesAreTold() async throws {
        let world = Browsing()
        let cv = try await world.stored(title: "Backend")
        let list = await world.loadedList()
        #expect(list.completedChange == nil)

        await world.editing.duplicateGate.close()
        let copying = Task { await list.duplicate(world.reference(cv), title: "Copy") }
        await waitUntil("the copy waits at the gate") { await world.editing.duplicateGate.waiting == 1 }
        #expect(list.completedChange == nil, "the tap tells nothing")
        await world.editing.duplicateGate.open()
        _ = await copying.value
        let copied = try #require(list.completedChange)
        #expect(copied.kind == .duplicated)

        world.editing.duplicateErrors.withLock { $0 = [.unavailable] }
        await list.duplicate(world.reference(cv), title: "Copy")
        await list.rename(world.reference(cv), to: "Renamed")
        #expect(list.completedChange == copied, "a failure and a rename tell nothing")

        await list.delete(world.reference(cv))
        let removed = try #require(list.completedChange)
        #expect(removed.kind == .deleted)
        #expect(removed != copied)
    }
}
