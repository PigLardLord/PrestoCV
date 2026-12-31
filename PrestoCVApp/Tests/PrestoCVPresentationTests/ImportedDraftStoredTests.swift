import Observation
import Testing
import PrestoCVDomain
import PrestoCVWorkflowPorts
@testable import PrestoCVPresentation

/// An imported CV is stored by itself, as it was read, a pause after it opened (#278, #985): the app may be stopped at
/// any moment, and the file it came from may be gone. A blank CV and an example wait for the person's first change.
@MainActor
@Suite("An imported draft stores itself")
struct ImportedDraftStoredTests {

    /// The shell on a store, with an imported draft open in the editor, which has read it.
    @MainActor
    struct World {
        let editing = Editing()
        let shell: ShellNavigationModel
        let editor: EditorViewModel
        let review: ImportReviewViewModel
        let cv = ImportValues.cv("Ada Ferro")

        init(from source: ImportSource = .pasted, saving: SaveVerdict = .ok, cv: CV? = nil) async throws {
            shell = editing.shell()
            let item = ImportReviewItem(field: .name, reason: .nameByPosition, text: "Ada Ferro")
            let outcome = ImportOutcome(cv: cv ?? self.cv, review: [item], saving: saving,
                                        notImported: "Hobbies: chess", isScanned: source == .scan)
            shell.open(ImportedDraft(outcome, from: source))
            editor = try #require(shell.editor)
            review = try #require(shell.review)
            await editor.load()
        }

        /// Ends the pause that waits, and waits for the write it starts to end. With no pause waiting nothing is
        /// written.
        func endThePause() async {
            let write = editor.autosave?.scheduledWrite
            editing.clock.advance(by: .seconds(1))
            await write?.value
        }

        /// Ends the pause that waits, and holds the write it starts at the store's door.
        /// - Returns: The write, to wait for once the door is open.
        func holdTheFirstWrite() async throws -> Task<Void, Never> {
            let write = try #require(editor.autosave?.scheduledWrite, "the import waits to be stored")
            await editing.editing.gate.close()
            editing.clock.advance(by: .seconds(1))
            await untilTheWriteRuns()
            return write
        }

        /// Waits for the status to say that a write runs, at each change of it.
        private func untilTheWriteRuns() async {
            while editor.saveStatus != .saving {
                await withCheckedContinuation { changed in
                    withObservationTracking { _ = editor.saveStatus } onChange: { changed.resume() }
                }
            }
        }

        /// The rows of a list that reads the store now.
        func listed() async -> [CVRow] {
            await Browsing(editing: editing.editing).loadedList().rows
        }

        /// Deletes the imported CV from the store, as the list does.
        func deleteFromTheStore() async throws {
            try await editing.editing.delete(try await editing.editing.inStore(cv.id))
        }

        /// The CVs the store holds.
        func stored() async throws -> [CV] {
            var cvs: [CV] = []
            for listed in try await editing.editing.store.list().cvs {
                cvs.append(try await editing.editing.inStore(listed.id))
            }
            return cvs
        }
    }

    @Test("it is stored once, as it was read, a pause after it opened, whatever it was imported from",
          arguments: [ImportSource.pasted, .file, .scan, .linkedIn])
    func storedWithoutATouch(from source: ImportSource) async throws {
        let world = try await World(from: source)
        #expect(world.editor.saveStatus == .pending)
        #expect(world.editing.editing.writeCount == 0, "opening it stores nothing yet")

        await world.endThePause()

        let stored = try await world.stored()
        #expect(stored.map(\.personal.fullName) == ["Ada Ferro"])
        #expect(world.editor.saveStatus == .saved)
        #expect(world.editing.storesTold.count == 1, "the list is told")
        #expect(world.review.isShown, "the person changed nothing yet")
        #expect(world.shell.review === world.review)
        #expect(world.editor.announcement == nil, "a save that went well is told by the status line only")
    }

    @Test("once stored, leaving it unchanged writes nothing more and leaves one CV")
    func leavingAfterTheWriteStoresNoCopy() async throws {
        let world = try await World()
        await world.endThePause()

        #expect(world.shell.deselect() == .left)
        await world.shell.flushAll()

        #expect(world.editing.editing.writeCount == 1)
        let stored = try await world.stored()
        #expect(stored.map(\.id) == [world.cv.id])
    }

    /// What the person may do while the first write runs.
    enum Meanwhile: CaseIterable {
        case edits, goesBack, leavesTheApp
    }

    @Test("an edit, going back or leaving the app while the first write runs leaves one CV, with what was typed",
          arguments: Meanwhile.allCases)
    func oneCVWhateverHappensDuringTheFirstWrite(_ meanwhile: Meanwhile) async throws {
        let world = try await World()
        let write = try await world.holdTheFirstWrite()
        #expect(world.editor.saveStatus == .saving)

        switch meanwhile {
        case .edits: world.editor.type(\.fullName, "Ada Ferro-Renn")
        case .goesBack: #expect(world.shell.deselect() == .left)
        case .leavesTheApp: world.shell.sceneChanged(isActive: false)
        }
        await world.editing.editing.gate.open()
        await write.value
        await world.shell.flushAll()

        let edited = meanwhile == .edits
        let stored = try await world.stored()
        #expect(stored.map(\.personal.fullName) == [edited ? "Ada Ferro-Renn" : "Ada Ferro"])
        #expect(world.editing.editing.writeCount == (edited ? 2 : 1))
        #expect(world.editing.editing.mostWritesAtOnce.withLock { $0 } == 1)
        #expect(world.editor.saveStatus == .saved)
        #expect(world.review.isShown == !edited, "only a change the person made ends the review")
    }

    @Test("an edit before the pause ends is stored with the import, in one write")
    func anEditBeforeTheWriteGoesWithIt() async throws {
        let world = try await World()

        world.editor.type(\.fullName, "Ada Ferro-Renn")
        await world.endThePause()

        let stored = try await world.stored()
        #expect(stored.map(\.personal.fullName) == ["Ada Ferro-Renn"])
        #expect(world.editing.editing.writeCount == 1)
        #expect(!world.review.isShown)
    }

    @Test("a first write that fails says so, to VoiceOver too, keeps the review, and Try Again stores the CV")
    func aFailedFirstWriteIsLikeAnyOther() async throws {
        let world = try await World()
        world.editing.editing.writeErrors.withLock { $0 = [EditFailure.unavailable] }

        await world.endThePause()

        #expect(world.editor.saveStatus == .failed)
        #expect(world.editor.announcement?.status == .failed)
        #expect(world.review.isShown)
        let stored = try await world.stored()
        #expect(stored.isEmpty)

        await world.editor.saveNow()

        #expect(world.editor.saveStatus == .saved)
        #expect(world.editor.announcement?.status == .saved)
        let storedAgain = try await world.stored()
        #expect(storedAgain.map(\.id) == [world.cv.id])
        #expect(world.review.isShown)
    }

    @Test("a CV the store would refuse is not written, and the status says why")
    func aRefusedImportIsNotWritten() async throws {
        let long = CV(id: ImportValues.cv("").id, title: "",
                      personal: PersonalDetails(fullName: "Ada Ferro",
                                                summary: String(repeating: "a", count: CVLimits.maxTextCharacters + 1)))
        let world = try await World(saving: .textTooLong(.summary), cv: long)

        #expect(world.editor.autosave?.scheduledWrite == nil)
        await world.endThePause()

        #expect(world.editor.saveStatus == .textTooLong(.summary))
        #expect(world.editing.editing.writeCount == 0)
    }

    @Test("its own row, once the list shows it, keeps the editor and the review, and is then the row selected")
    func openingItsOwnRowKeepsTheReview() async throws {
        let world = try await World()
        await world.endThePause()
        let own = CVReference(id: world.cv.id)

        #expect(world.shell.open(.stored(own)) == .left)

        #expect(world.shell.editor === world.editor)
        #expect(world.shell.selection == own)
        #expect(world.shell.review === world.review)
        #expect(world.review.isShown)
    }

    // MARK: Deleted from the list beside it

    @Test("once the list showed it, it closes when it is deleted there, and is not stored again")
    func deletedOnceShownCloses() async throws {
        let world = try await World()
        await world.endThePause()
        let rows = await world.listed()
        world.shell.reconcile(with: rows)
        #expect(rows.map(\.reference) == [CVReference(id: world.cv.id)])
        #expect(world.shell.editor === world.editor, "its row coming changes nothing")
        #expect(world.shell.selection == nil, "nor does it select the row: the person may be typing in a page")
        #expect(world.shell.openRow(in: rows)?.reference == CVReference(id: world.cv.id), "the page has its picture")

        try await world.deleteFromTheStore()
        world.shell.reconcile(with: await world.listed())
        await world.shell.flushAll()

        #expect(world.shell.editor == nil)
        #expect(world.shell.detail == nil)
        #expect(world.shell.review == nil)
        #expect(world.shell.preferredColumn == .sidebar)
        #expect(world.shell.keptEditors.isEmpty)
        #expect(world.editing.editing.writeCount == 1, "only its first write")
        let stored = try await world.stored()
        #expect(stored.isEmpty)
    }

    @Test("rows read before its first write leave it open")
    func lateRowsLeaveItOpen() async throws {
        let world = try await World()
        let late = await world.listed()
        await world.endThePause()

        world.shell.reconcile(with: late)

        #expect(late.isEmpty)
        #expect(world.shell.editor === world.editor)
        #expect(world.shell.review === world.review)
    }

    @Test("a row the list shows before the editor hears that its first write ended counts as shown")
    func shownBeforeTheWriteIsHeardOf() async throws {
        let world = try await World()
        await world.endThePause()
        let rows = await world.listed()
        let early = try await World()
        let write = try await early.holdTheFirstWrite()

        early.shell.reconcile(with: rows)
        await early.editing.editing.gate.open()
        await write.value
        try await early.deleteFromTheStore()
        early.shell.reconcile(with: [])

        #expect(early.shell.editor == nil)
    }

    @Test("deleted before a change is stored, it closes, and the text is kept for the list's notice, not stored again")
    func deletedWithUnsavedTextKeepsTheText() async throws {
        let world = try await World()
        await world.endThePause()
        world.shell.reconcile(with: await world.listed())
        world.editor.type(\.fullName, "Ada Ferro-Renn")

        try await world.deleteFromTheStore()
        world.shell.reconcile(with: [])
        await world.shell.flushAll()

        #expect(world.shell.editor == nil)
        #expect(world.shell.keptEditors.map(\.status) == [.deletedElsewhere])
        #expect(world.editor.content.fullName == "Ada Ferro-Renn")
        let stored = try await world.stored()
        #expect(stored.isEmpty)
    }

    @Test("deleted with a change no write can store any more, it stays open, so the person can keep it as a copy")
    func deletedWithTextNoWriteStoredStaysOpen() async throws {
        let world = try await World()
        await world.endThePause()
        world.shell.reconcile(with: await world.listed())
        world.editor.type(\.fullName, "Ada Ferro-Renn")
        try await world.deleteFromTheStore()
        await world.editor.saveNow()
        let late = await world.listed()

        world.shell.reconcile(with: late)

        #expect(world.editor.saveStatus == .deletedElsewhere)
        #expect(world.shell.editor === world.editor)

        await world.editor.saveAsCopy()
        world.shell.reconcile(with: late)

        #expect(world.shell.editor === world.editor, "rows read before the copy was stored do not close it")
    }

    @Test("a new draft opened after one the list showed stays until the list showed it too")
    func aNewDraftStartsUnshown() async throws {
        let world = try await World()
        await world.endThePause()
        world.shell.reconcile(with: await world.listed())
        world.shell.open(.blank)
        let next = try #require(world.shell.editor)
        await next.load()
        next.type(\.fullName, "Tobias Renn")
        await next.saveNow()
        try await world.deleteFromTheStore()

        world.shell.reconcile(with: [])

        #expect(next.storedReference != nil)
        #expect(world.shell.editor === next)

        world.shell.reconcile(with: await world.listed())
        world.shell.reconcile(with: [])

        #expect(world.shell.editor == nil, "a blank CV closes as an import does")
    }

    @Test("a blank CV and an example opened from the ways to start wait for a change: no write is on its way")
    func otherDraftsWaitForAChange() async throws {
        let world = Browsing()
        world.browsing.sampleList.withLock {
            $0 = [CV(id: world.editing.ids.next(), title: "Nurse",
                     personal: PersonalDetails(fullName: "Example Person"))]
        }
        let firstRun = world.firstRun()
        await firstRun.load()
        let examples = firstRun.entries.compactMap { if case .examples(let found) = $0 { found } else { nil } }
        let example = try #require(examples.first?.first)

        for choice in [StartChoice.blank, .example(example)] {
            guard case .draft(let draft)? = firstRun.start(choice) else {
                Issue.record("no draft for \(choice)")
                return
            }
            let editor = Editing().editor(.draft(draft))
            await editor.load()
            #expect(editor.opening == .open)
            #expect(editor.autosave?.scheduledWrite == nil, "\(choice)")
        }
    }
}
