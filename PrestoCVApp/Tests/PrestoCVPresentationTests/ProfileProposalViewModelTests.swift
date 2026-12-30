import Foundation
import Synchronization
import Testing
import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// Composes with invented answers: 5 years, one quality and `aboutThem`. A text that ends with "e" is cut off. It keeps
/// what the person decided, unless it is told to fail.
final class ComposingFake: ProfileComposing {
    static let aboutThem = "Mi piace lavorare in squadra."
    private let asked = Mutex(0)
    let gate = Gate()
    /// Whether the CV was made with the coach.
    let isRecorded = Mutex(true)
    let choice = Mutex(ProfileChoice.none)
    let failsToKeep = Mutex(false)
    /// The tag of the language of each CV read, in order.
    let languages = Mutex<[String?]>([])
    var asks: Int { asked.withLock { $0 } }

    func keep(_ choice: ProfileChoice, for cv: CVID) async throws(CoachRecordFailure) {
        if failsToKeep.withLock({ $0 }) { throw CoachRecordFailure() }
        self.choice.withLock { $0 = choice }
    }

    func composer(for cv: CV) async -> ProfileComposer? {
        asked.withLock { $0 += 1 }
        languages.withLock { $0.append(cv.language?.tag) }
        await gate.pass()
        guard isRecorded.withLock({ $0 }) else { return nil }
        return ProfileComposer(
            answers: ProfileAnswers(years: 5, yearsSlot: "years", qualities: [.init(label: "HACCP", token: "haccp")],
                                    aboutThem: Self.aboutThem),
            choice: choice.withLock { $0 },
            texts: ProfileTexts(oneYear: "{years} anno.", years: "{years} anni.", yearWords: ["anno", "anni"],
                                ageBefore: ["ho"], ageAfter: [], qualities: ["haccp": "igiene"], and: "e"),
            isCutOff: { $0.hasSuffix(" e") })
    }
}

/// Answers each read when the test says, with the years the test gives.
@MainActor
private final class HeldComposing: ProfileComposing {
    private var pending: [CheckedContinuation<ProfileComposer, Never>] = []
    var asks: Int { pending.count }

    func keep(_ choice: ProfileChoice, for cv: CVID) async throws(CoachRecordFailure) {}

    func composer(for cv: CV) async -> ProfileComposer? {
        await withCheckedContinuation { pending.append($0) }
    }

    func answer(_ read: Int, years: Int) {
        pending[read].resume(returning: ProfileComposer(
            answers: ProfileAnswers(years: years, yearsSlot: "years", qualities: [], aboutThem: nil),
            choice: .none,
            texts: ProfileTexts(oneYear: "{years} anno.", years: "{years} anni.", yearWords: ["anno", "anni"],
                                ageBefore: [], ageAfter: [], qualities: [:], and: "e"),
            isCutOff: { _ in false }))
    }
}

/// The proposal beside an editor open on a stored CV, and the page of the ready lines on the same editor.
@MainActor
private struct ProposalPage {
    let world = Editing()
    let stored: CV
    let editor: EditorViewModel
    let composing: ComposingFake
    let proposing: ProfileProposalViewModel
    let lines: ReadyLinesViewModel

    init(summary: String = ComposingFake.aboutThem, composing: ComposingFake = ComposingFake()) async throws {
        self.composing = composing
        stored = try await world.editing.store.create(
            CV(id: world.editing.ids.next(), title: "Cucina",
               personal: PersonalDetails(fullName: "Mara Ellison", summary: summary),
               sections: CVSections(skills: [Skill(name: "HACCP")])))
        editor = await world.editor(on: stored)
        proposing = ProfileProposalViewModel(editor: editor, composing: composing)
        let bank = OfferingFake()
        bank.offers { _, _ in CookLines.offer(CookLines.all(job: nil)) }
        lines = ReadyLinesViewModel(editor: editor, offering: bank)
        await lines.load()
        await proposing.load()
    }

    /// The line on the years.
    func line() throws -> ReadyLineID { ReadyLineID(line: try #require(LineID("p1"))) }

    /// Ticks the line on the years, with 5.
    func tickALine() async throws {
        let line = try line()
        await lines.tick(line)
        await lines.fill("years", of: line, with: "5")
        await lines.tick(line)
    }

    func proposal() throws -> ProfileProposal { try #require(proposing.proposal) }

    /// The CV opened again, from what the store and the record beside it hold.
    func openedAgain() async throws -> ProfileProposalViewModel {
        let again = ProfileProposalViewModel(editor: await world.editor(on: try await inStore()), composing: composing)
        await again.load()
        return again
    }

    /// The CV in the store once what the editor shows is written.
    func inStore() async throws -> CV {
        await editor.saveNow()
        return try await world.editing.inStore(stored.id)
    }
}

/// Why the store does not have what the editor shows.
enum Unstored: CaseIterable {
    case conflict, failedWrite, closedBeforeTheSave
}

private extension ProfileProposalViewModel {
    /// The decision, while it can be taken back.
    var undoable: ProfileDecision.Kind? { decision.flatMap { $0.action == .undo ? $0.kind : nil } }
}

@MainActor
@Suite("#993 · the composed profile beside an editor")
struct ProfileProposalViewModelTests {
    @Test("a proposal shows its text, the CV's text now and where each sentence comes from, and writes nothing")
    func proposed() async throws {
        let page = try await ProposalPage()
        let proposal = try page.proposal()
        #expect(proposal.text == "5 anni. Igiene. " + ComposingFake.aboutThem)
        #expect(proposal.current == ComposingFake.aboutThem)
        #expect(proposal.sentences.map(\.source) == [.answer(.years), .qualities, .answer(.aboutThem)])
        #expect(page.proposing.undoable == nil && page.proposing.problem == nil)
        #expect(try await page.inStore() == page.stored)
    }

    @Test("with no profile in the CV there is no text of the person's to keep")
    func noText() async throws {
        let proposal = try await ProposalPage(summary: "").proposal()
        #expect(proposal.current == nil && proposal.text == "5 anni. Igiene.")
    }

    @Test("the proposal follows the text and the ticked lines, and names a text that seems cut off")
    func follows() async throws {
        let page = try await ProposalPage()
        try await page.tickALine()
        #expect(try page.proposal().sentences.map(\.source) == [.tickedLine, .qualities, .answer(.aboutThem)])
        page.editor.content.summary = "Sono puntuale e"
        let cutOff = try page.proposal()
        #expect(cutOff.leftOut == ["Sono puntuale e"] && cutOff.text == "5 anni. Igiene.")
        page.editor.content.summary = "Sono puntuale."
        #expect(try page.proposal().sentences.last == .init(text: "Sono puntuale.", source: .text))
    }

    @Test("used, the profile is in the form and in the store with its origin; undone, all is as it was")
    func useAndUndo() async throws {
        let page = try await ProposalPage()
        try await page.tickALine()
        let before = try await page.inStore()
        let proposal = try page.proposal()
        await page.proposing.use(proposal)
        #expect(page.editor.content.summary == proposal.text)
        #expect(page.proposing.proposal == nil && page.proposing.undoable == .used)
        let used = try await page.inStore()
        #expect(used.personal.summary == proposal.text && used.draft?.origins[.personal(.summary)] == .composed)
        await page.proposing.undo()
        #expect(page.proposing.undoable == nil)
        #expect(try page.proposal() == proposal)
        let after = try await page.inStore()
        #expect(after.personal == before.personal && after.draft == before.draft)
    }

    @Test("a line unticked after the profile is used leaves the form and the store, and both undos bring all back")
    func untickAfterUse() async throws {
        let page = try await ProposalPage()
        try await page.tickALine()
        let before = try await page.inStore()
        await page.proposing.use(try page.proposal())
        let used = try await page.inStore()
        #expect(used.personal.summary == "Cucina da 5 anni. Igiene. " + ComposingFake.aboutThem)
        #expect(page.lines.rows.first?.standing == .inTheCV)
        await page.lines.untick(try page.line())
        #expect(page.editor.content.summary == "Igiene. " + ComposingFake.aboutThem)
        #expect(page.lines.rows.first?.standing != .inTheCV && page.lines.problem == nil)
        #expect(try await page.inStore().personal.summary == "Igiene. " + ComposingFake.aboutThem)
        await page.lines.undo()
        #expect(page.lines.problem == nil && page.lines.rows.first?.standing == .inTheCV)
        let back = try await page.inStore()
        #expect(back.personal == used.personal && back.draft == used.draft)
        #expect(page.proposing.undoable == .used)
        await page.proposing.undo()
        let after = try await page.inStore()
        #expect(after.personal == before.personal && after.draft == before.draft)
    }

    @Test("a line in a used profile is not removed while it is ticked, and unticked first it is, from the CV too")
    func removeAfterUse() async throws {
        let page = try await ProposalPage()
        try await page.tickALine()
        await page.proposing.use(try page.proposal())
        let used = page.editor.content.summary, line = try page.line()
        await page.lines.remove(line)
        #expect(page.lines.problem == ReadyLineProblem(line: line, code: .inTheCV))
        #expect(page.editor.content.summary == used && page.lines.rows.first?.standing == .inTheCV)
        await page.lines.untick(line)
        await page.lines.remove(line)
        #expect(!page.lines.rows.contains { $0.id == line })
        #expect(page.editor.content.summary == "Igiene. " + ComposingFake.aboutThem)
    }

    @Test("a line the person changed in the used profile shows unticked, and its text stays theirs")
    func changedAfterUse() async throws {
        let page = try await ProposalPage()
        try await page.tickALine()
        await page.proposing.use(try page.proposal())
        page.editor.content.summary = "Cucina da 5 anni, anche di pesce. Igiene."
        #expect(page.lines.rows.first?.standing != .inTheCV)
        await page.lines.untick(try page.line())
        #expect(page.editor.content.summary == "Cucina da 5 anni, anche di pesce. Igiene.")
    }

    @Test("a sentence that seems cut off is named before the profile is used, and the undo brings it back")
    func cutOffIsNamed() async throws {
        let page = try await ProposalPage(summary: "Sono puntuale.\nLavoro bene e")
        let proposal = try page.proposal()
        #expect(proposal.leftOut == ["Lavoro bene e"] && proposal.current == "Sono puntuale.\nLavoro bene e")
        await page.proposing.use(proposal)
        #expect(page.editor.content.summary == "5 anni. Igiene. Sono puntuale.")
        await page.proposing.undo()
        #expect(page.editor.content.summary == "Sono puntuale.\nLavoro bene e")
    }

    @Test("an edit of the used profile makes it the person's, and leaves nothing to undo")
    func editAfterUse() async throws {
        let page = try await ProposalPage()
        await page.proposing.use(try page.proposal())
        page.editor.content.summary += " Libera subito."
        let edited = page.editor.content.summary
        #expect(page.proposing.undoable == nil)
        await page.proposing.undo()
        #expect(page.editor.content.summary == edited)
        #expect(try await page.inStore().draft?.origins[.personal(.summary)] == nil)
    }

    @Test("a proposal composed before an edit is not used: the text stays, and the present proposal is shown")
    func outdated() async throws {
        let page = try await ProposalPage()
        let old = try page.proposal()
        page.editor.content.summary = "Un altro testo."
        await page.proposing.use(old)
        #expect(page.editor.content.summary == "Un altro testo." && page.proposing.problem == .textChanged)
        await page.proposing.use(try page.proposal())
        #expect(page.editor.content.summary == "5 anni. Igiene. Un altro testo." && page.proposing.problem == nil)
    }

    @Test("kept, the text stays and nothing is proposed until the coach has more to say; the choice can be undone")
    func keep() async throws {
        let page = try await ProposalPage()
        await page.proposing.keep()
        #expect(page.proposing.proposal == nil && page.proposing.undoable == .kept)
        #expect(page.editor.content.summary == ComposingFake.aboutThem)
        page.editor.content.summary = "Sono puntuale."
        #expect(page.proposing.proposal == nil, "their own words changed")
        await page.proposing.undo()
        #expect(try page.proposal().text == "5 anni. Igiene. Sono puntuale." && page.proposing.undoable == nil)
        await page.proposing.keep()
        try await page.tickALine()
        #expect(try page.proposal().sentences.first?.source == .tickedLine)
    }

    @Test("a CV read again after a conflict is not overwritten, by an old proposal or by an undo")
    func conflict() async throws {
        let page = try await ProposalPage()
        let old = try page.proposal()
        await page.proposing.use(old)
        // The same text as before, saved elsewhere: only the reload tells the two apart
        var other = page.stored
        other.rename("Altrove")
        _ = try await page.world.editing.store.update(other)
        await page.editor.saveNow()
        #expect(page.editor.saveStatus == .conflict)
        await page.editor.reload()
        #expect(page.editor.content.summary == ComposingFake.aboutThem && page.proposing.undoable == nil)
        await page.proposing.undo()
        await page.proposing.use(old)
        #expect(page.editor.content.summary == ComposingFake.aboutThem && page.proposing.problem == .textChanged)
        #expect(try page.proposal().text == old.text, "it is offered again, to decide on the CV as it is now")
    }

    @Test("the stored CV taken after a conflict keeps its profile, though it is the one that was used")
    func sameProfileAfterAConflict() async throws {
        let page = try await ProposalPage()
        let proposal = try page.proposal()
        await page.proposing.use(proposal)
        var other = page.stored
        other.setPersonalDetails(PersonalDetails(fullName: "Mara Ellison", summary: proposal.text))
        _ = try await page.world.editing.store.update(other)
        await page.editor.saveNow()
        await page.editor.reload()
        #expect(page.editor.content.summary == proposal.text && page.proposing.undoable == nil)
        await page.proposing.undo()
        #expect(page.editor.content.summary == proposal.text)
    }

    @Test("a read that ends after a newer one changes nothing")
    func staleLoad() async throws {
        let page = try await ProposalPage(), composing = HeldComposing()
        let proposing = ProfileProposalViewModel(editor: page.editor, composing: composing)
        let first = Task { await proposing.load() }
        while composing.asks < 1 { await Task.yield() }
        let second = Task { await proposing.load() }
        while composing.asks < 2 { await Task.yield() }
        composing.answer(1, years: 7)
        await second.value
        composing.answer(0, years: 3)
        await first.value
        #expect(proposing.proposal?.text == "7 anni. " + ComposingFake.aboutThem)
    }

    @Test("nothing is proposed before the CV is open and the answers are read")
    func beforeLoading() async {
        let composing = ComposingFake()
        let editor = Editing().editor(.blank)
        let proposing = ProfileProposalViewModel(editor: editor, composing: composing)
        await proposing.load()
        #expect(proposing.proposal == nil && composing.asks == 0)
    }

    // MARK: Decisions that outlive the editor

    @Test("a proposal not wanted is not made again when the CV is opened again; Review shows it, and changes nothing")
    func keptBefore() async throws {
        let page = try await ProposalPage()
        await page.proposing.keep()
        #expect(page.proposing.decision == .init(kind: .kept, text: ComposingFake.aboutThem, action: .undo))
        let again = try await page.openedAgain()
        #expect(again.proposal == nil)
        #expect(again.decision == .init(kind: .kept, text: ComposingFake.aboutThem, action: .review))
        await again.undo()
        #expect(again.decision?.action == .review, "days later an undo would not say what it takes back")
        again.review()
        #expect(again.standing == .proposed(try #require(again.proposal)) && again.focus == .proposal)
        #expect(again.rowLine == .decided(.kept) && page.composing.choice.withLock { $0.declined } != nil)
        again.open()
        #expect(again.standing == .decided(try #require(again.decision)), "a new visit starts from the decision")
        again.review()
        await again.use(try #require(again.proposal))
        #expect(again.decision?.kind == .used && page.composing.choice.withLock { $0.declined } == nil)
        await again.undo()
        #expect(again.proposal == nil && again.decision?.kind == .kept, "all is as it was before the use")
        #expect(page.composing.choice.withLock { $0.declined } != nil)
    }

    @Test("a decision taken back is forgotten beside the CV too")
    func undoneBefore() async throws {
        let page = try await ProposalPage()
        await page.proposing.keep()
        await page.proposing.undo()
        #expect(try await page.openedAgain().rowLine == .toDecide)
    }

    @Test("a profile used before the CV was opened again: Review shows both texts and changes nothing, or goes back")
    func usedBefore() async throws {
        let page = try await ProposalPage()
        try await page.tickALine()
        let before = try await page.inStore()
        let used = try page.proposal().text
        await page.proposing.use(try page.proposal())
        let again = try await page.openedAgain()
        #expect(again.rowLine == .decided(.used) && again.reviewed == nil)
        #expect(again.standing == .decided(.init(kind: .used, text: used, action: .review)))
        await again.undo()
        await again.goBack()
        #expect(again.editor.content.summary == used, "days later, nothing goes back before both texts are seen")
        again.review()
        let review = ProfileReview(text: used, before: before.personal.summary, isEdited: false)
        #expect(again.standing == .reviewed(review) && again.focus == .proposal)
        #expect(again.barLine == .decided, "the used profile stays decided until they tap")
        again.stayWithUsed()
        #expect(again.standing == .decided(try #require(again.decision)) && again.focus == .title)
        again.review()
        again.open()
        #expect(again.reviewed == nil, "a new visit starts from the decision")
        again.review()
        await again.goBack()
        #expect(again.editor.content.summary == before.personal.summary && again.proposal == nil)
        #expect(again.decision == .init(kind: .kept, text: before.personal.summary, action: .undo))
        await again.editor.saveNow()
        let back = try await page.world.editing.inStore(page.stored.id)
        #expect(back.personal == before.personal && back.draft == before.draft, "its line is ticked as it was")
        #expect(page.composing.choice.withLock { $0.used } == nil)
        await again.undo()
        #expect(again.editor.content.summary == used)
        #expect(again.decision == .init(kind: .used, text: used, action: .review), "the used profile is back")
        #expect(again.editor.shownCV?.draft?.origins[.personal(.summary)] == .composed)
    }

    /// Does `change` on `proposing` while the store cannot take the CV, then opens the CV again from what the store and
    /// its record hold, as after the app was closed.
    private func openedAgain(
        _ page: ProposalPage, after unstored: Unstored, _ proposing: ProfileProposalViewModel,
        _ change: @escaping @MainActor (ProfileProposalViewModel) async -> Void
    ) async throws -> ProfileProposalViewModel {
        let editing = page.world.editing
        switch unstored {
        case .conflict:
            var other = try await editing.inStore(page.stored.id)
            other.rename("Altrove")
            _ = try await editing.store.update(other)
        case .failedWrite: editing.writeErrors.withLock { $0 = [EditFailure.unavailable] }
        case .closedBeforeTheSave: await editing.gate.close()
        }
        let changing = Task { await change(proposing) }
        if unstored == .closedBeforeTheSave { await settle() } else { await changing.value }
        let editor = await page.world.editor(on: try await editing.inStore(page.stored.id))
        let again = ProfileProposalViewModel(editor: editor, composing: page.composing)
        await again.load()
        await editing.gate.open()
        await changing.value
        return again
    }

    @Test("going back keeps the text of before beside the CV until the CV with it is stored",
          arguments: Unstored.allCases)
    func goBackNotStored(unstored: Unstored) async throws {
        let page = try await ProposalPage()
        await page.proposing.use(try page.proposal())
        let later = try await page.openedAgain(), used = later.editor.content.summary
        later.review()
        let again = try await openedAgain(page, after: unstored, later) { await $0.goBack() }
        #expect(later.editor.content.summary == ComposingFake.aboutThem)
        #expect(again.editor.content.summary == used && again.decision?.kind == .used)
        again.review()
        #expect(again.reviewed?.before == ComposingFake.aboutThem)
    }

    @Test("Undo keeps the text of before beside the CV until the CV with it is stored", arguments: Unstored.allCases)
    func undoNotStored(unstored: Unstored) async throws {
        let page = try await ProposalPage()
        await page.proposing.use(try page.proposal())
        let used = try await page.inStore().personal.summary
        let again = try await openedAgain(page, after: unstored, page.proposing) { await $0.undo() }
        #expect(page.editor.content.summary == ComposingFake.aboutThem)
        #expect(again.editor.content.summary == used && again.decision?.kind == .used)
        again.review()
        #expect(again.reviewed?.before == ComposingFake.aboutThem)
    }

    @Test("a text of before that waited for the store goes from beside the CV at the next read, once the CV is stored")
    func droppedOnceStored() async throws {
        let page = try await ProposalPage()
        await page.proposing.use(try page.proposal())
        let later = try await page.openedAgain()
        later.review()
        page.world.editing.writeErrors.withLock { $0 = [EditFailure.unavailable] }
        await later.goBack()
        #expect(page.composing.choice.withLock { $0.used } != nil)
        await later.load()
        #expect(page.composing.choice.withLock { $0.used } == nil)
        #expect(page.composing.choice.withLock { $0.declined } != nil && later.decision?.kind == .kept)
        await later.undo()
        #expect(page.composing.choice.withLock { $0.used }?.before == ComposingFake.aboutThem)
    }

    @Test("a way back undone while the CV is being stored keeps the text of before beside it")
    func undoneWhileStoring() async throws {
        let page = try await ProposalPage()
        await page.proposing.use(try page.proposal())
        let later = try await page.openedAgain(), used = later.editor.content.summary
        later.review()
        await page.world.editing.gate.close()
        let goingBack = Task { await later.goBack() }
        await settle()
        await later.undo()
        await page.world.editing.gate.open()
        await goingBack.value
        await later.editor.saveNow()
        #expect(later.editor.content.summary == used && later.decision?.action == .review)
        #expect(page.composing.choice.withLock { $0.used }?.before == ComposingFake.aboutThem)
    }

    @Test("the stored CV taken after a conflict still has its way back")
    func wayBackAfterAConflict() async throws {
        let page = try await ProposalPage()
        await page.proposing.use(try page.proposal())
        let later = try await page.openedAgain()
        later.review()
        _ = try await openedAgain(page, after: .conflict, later) { await $0.goBack() }
        await later.editor.reload()
        await later.load()
        #expect(later.decision?.kind == .used)
        later.review()
        #expect(later.reviewed?.before == ComposingFake.aboutThem)
        #expect(page.composing.choice.withLock { $0.used } != nil)
    }

    @Test("another profile used over an edit the store lacks does not take the place of the text of before")
    func usedAgainNotStored() async throws {
        let page = try await ProposalPage()
        await page.proposing.use(try page.proposal())
        let later = try await page.openedAgain()
        later.editor.content.summary = "Sono puntuale."
        let again = try await openedAgain(page, after: .conflict, later) { proposing in
            guard let proposal = proposing.proposal else { return }
            await proposing.use(proposal)
        }
        #expect(later.decision?.kind == .used && again.decision?.kind == .used)
        again.review()
        #expect(again.reviewed?.before == ComposingFake.aboutThem)
    }

    /// How the CV gets stored after its writes failed, with no page to read it again.
    enum StoredLater: CaseIterable {
        case onThePage, afterThePageIsGone, asACopy
    }

    @Test("the text a new profile took the place of is beside the CV as soon as the CV is stored",
          arguments: StoredLater.allCases)
    func usedAgainThenStored(stored: StoredLater) async throws {
        let page = try await ProposalPage()
        await page.proposing.use(try page.proposal())
        var later: ProfileProposalViewModel? = try await page.openedAgain()
        let editor = try #require(later?.editor), editing = page.world.editing
        if stored == .asACopy {
            var other = try await editing.inStore(page.stored.id)
            other.rename("Altrove")
            _ = try await editing.store.update(other)
        } else {
            editing.writeErrors.withLock { $0 = Array(repeating: EditFailure.unavailable, count: 2) }
        }
        editor.content.summary = "Sono puntuale."
        await later?.use(try #require(later?.proposal))
        #expect(page.composing.choice.withLock { $0.used }?.before == ComposingFake.aboutThem)
        weak let model = later
        if stored != .onThePage { later = nil }
        if stored == .asACopy { await editor.saveAsCopy() }
        await editor.saveNow()
        #expect(editor.saveStatus == .saved)
        #expect(page.composing.choice.withLock { $0.used }?.before == "Sono puntuale.")
        #expect(page.composing.choice.withLock { $0.used }?.text == editor.content.summary)
        // Nothing waits any more, so the editor lets the page's model go
        later = nil
        #expect(model == nil)
    }

    @Test("a used profile the person changed since has no Review, on this visit or a later one")
    func changedSinceUsed() async throws {
        let page = try await ProposalPage()
        await page.proposing.use(try page.proposal())
        let again = try await page.openedAgain()
        again.review()
        again.editor.content.summary += " Libera subito."
        let theirs = again.editor.content.summary
        #expect(again.reviewed == nil && again.decision == nil)
        await again.goBack()
        #expect(again.editor.content.summary == theirs)
        await again.editor.saveNow()
        let later = ProfileProposalViewModel(
            editor: await page.world.editor(on: try await page.world.editing.inStore(page.stored.id)),
            composing: page.composing)
        await later.load()
        later.review()
        await later.goBack()
        #expect(later.reviewed == nil && later.decision == nil && later.editor.content.summary == theirs)
    }

    @Test("a profile used where the CV had none goes back to none")
    func usedOverNothing() async throws {
        let page = try await ProposalPage(summary: "")
        await page.proposing.use(try page.proposal())
        let again = try await page.openedAgain()
        again.review()
        #expect(again.reviewed?.before == nil && again.reviewed?.text == "5 anni. Igiene.")
        await again.goBack()
        #expect(again.editor.content.summary.isEmpty && again.decision?.kind == .leftEmpty)
        again.editor.content.summary = "Sono puntuale."
        #expect(again.decision == .init(kind: .kept, text: "Sono puntuale.", action: .review))
    }

    @Test("a profile in words of theirs goes back too, and its undo gives their words back")
    func editedBefore() async throws {
        let page = try await ProposalPage()
        page.proposing.startEditing()
        page.proposing.editing?.words = "Sono puntuale."
        await page.proposing.useEdited()
        let again = try await page.openedAgain()
        #expect(again.decision == .init(kind: .edited, text: "Sono puntuale.", action: .review))
        again.review()
        #expect(again.reviewed == .init(text: "Sono puntuale.", before: ComposingFake.aboutThem, isEdited: true))
        await again.goBack()
        #expect(again.editor.content.summary == ComposingFake.aboutThem && again.proposal == nil)
        await again.undo()
        #expect(again.editor.content.summary == "Sono puntuale." && again.decision?.kind == .edited)
    }

    @Test("a proposal changed back into the text of before leaves nothing to go back to")
    func editedIntoTheSame() async throws {
        let page = try await ProposalPage()
        page.proposing.startEditing()
        page.proposing.editing?.words = ComposingFake.aboutThem
        await page.proposing.useEdited()
        #expect(page.composing.choice.withLock { $0.used } == nil)
        #expect(try await page.openedAgain().decision?.kind == .kept)
    }

    @Test("a text gone back to is proposed for again once the coach has more to say")
    func proposedAfterGoingBack() async throws {
        let page = try await ProposalPage()
        await page.proposing.use(try page.proposal())
        let again = try await page.openedAgain()
        again.review()
        await again.goBack()
        let bank = OfferingFake()
        bank.offers { _, _ in CookLines.offer(CookLines.all(job: nil)) }
        let lines = ReadyLinesViewModel(editor: again.editor, offering: bank)
        await lines.load()
        let line = try page.line()
        await lines.tick(line)
        await lines.fill("years", of: line, with: "5")
        await lines.tick(line)
        #expect(again.proposal?.sentences.first?.source == .tickedLine && again.decision == nil)
        await again.use(try #require(again.proposal))
        #expect(again.decision?.kind == .used)
    }

    @Test("a decision that cannot be kept beside the CV holds while it is open, whatever is read again")
    func notKept() async throws {
        let page = try await ProposalPage()
        page.composing.failsToKeep.withLock { $0 = true }
        await page.proposing.keep()
        await page.proposing.load()
        #expect(page.proposing.proposal == nil && page.proposing.decision?.kind == .kept)
        #expect(page.proposing.barLine == .saving(.failed), "the page says so")
        page.composing.failsToKeep.withLock { $0 = false }
        await page.proposing.undo()
        #expect(page.proposing.barLine == .toDecide)
    }

    @Test("with no text of theirs in the CV, a proposal not wanted leaves the profile empty")
    func leftEmpty() async throws {
        let page = try await ProposalPage(summary: "")
        await page.proposing.keep()
        #expect(page.proposing.decision == .init(kind: .leftEmpty, text: "", action: .undo))
        #expect(try await page.inStore().personal.summary.isEmpty)
    }

    // MARK: In words of theirs

    @Test("the proposal changed in its field goes in the CV as the person's text, and is not proposed again")
    func edited() async throws {
        let page = try await ProposalPage()
        page.proposing.startEditing()
        #expect(page.proposing.editing?.words == (try page.proposal().text))
        #expect(page.proposing.editing?.current == ComposingFake.aboutThem)
        page.proposing.editing?.words = "Sono puntuale."
        await page.proposing.useEdited()
        #expect(page.editor.content.summary == "Sono puntuale." && page.proposing.editing == nil)
        #expect(page.proposing.decision == .init(kind: .edited, text: "Sono puntuale.", action: .undo))
        #expect(page.proposing.proposal == nil)
        #expect(try await page.inStore().draft?.origins[.personal(.summary)] == nil)
        #expect(try await page.openedAgain().proposal == nil)
        await page.proposing.undo()
        #expect(page.editor.content.summary == ComposingFake.aboutThem && page.proposing.rowLine == .toDecide)
    }

    @Test("a field left as it was uses the proposal, one with no words cannot be used, and Cancel changes nothing")
    func fieldLeft() async throws {
        let page = try await ProposalPage()
        page.proposing.startEditing()
        page.proposing.editing?.words = " \n"
        #expect(page.proposing.editing?.canBeUsed == false)
        await page.proposing.useEdited()
        page.proposing.stopEditing()
        #expect(page.editor.content.summary == ComposingFake.aboutThem && page.proposing.editing == nil)
        page.proposing.startEditing()
        await page.proposing.useEdited()
        #expect(page.proposing.decision?.kind == .used)
    }

    @Test("a text too long for a CV stays in its field, and the page says why")
    func tooLong() async throws {
        let page = try await ProposalPage()
        page.proposing.startEditing()
        page.proposing.editing?.words = String(repeating: "a", count: 10_001)
        await page.proposing.useEdited()
        #expect(page.proposing.problem == .noRoom && page.proposing.editing != nil)
        #expect(page.editor.content.summary == ComposingFake.aboutThem)
        page.proposing.stopEditing()
        #expect(page.proposing.problem == nil)
    }

    @Test("words typed in the field are there when the page is opened again, also over a text changed meanwhile")
    func fieldKept() async throws {
        let page = try await ProposalPage()
        page.proposing.open()
        page.proposing.startEditing()
        page.proposing.editing?.words = "Parole mie."
        page.editor.pagesChanged(to: [])
        page.editor.content.summary = "Sono puntuale."
        page.proposing.open()
        #expect(page.proposing.editing?.words == "Parole mie.")
        #expect(page.proposing.editing?.current == "Sono puntuale.")
        await page.proposing.useEdited()
        #expect(page.editor.content.summary == "Parole mie." && page.proposing.problem == nil)
    }

    @Test("words typed on a proposal opened again are on the page at the next visit; a field left as it was is closed")
    func fieldKeptInAReview() async throws {
        let page = try await ProposalPage()
        await page.proposing.keep()
        let again = try await page.openedAgain()
        again.review()
        again.startEditing()
        again.open()
        #expect(again.editing == nil && again.proposal == nil, "nothing was typed")
        again.review()
        again.startEditing()
        again.editing?.words = "Parole mie."
        again.open()
        #expect(again.editing?.words == "Parole mie." && again.proposal != nil)
        again.stopEditing()
        again.open()
        #expect(again.editing == nil && again.proposal == nil, "Cancel throws them away")
    }

    // MARK: The page and its row

    @Test("the row opens the page in place of any other, whose line says where the save and the decision stand")
    func pageAndLine() async throws {
        let page = try await ProposalPage()
        page.lines.open()
        page.proposing.open()
        #expect(page.editor.pages == [.proposedProfile] && EditorPage.proposedProfile.hasExport)
        #expect(page.proposing.barLine == .toDecide)
        await page.proposing.keep()
        #expect(page.proposing.barLine == .decided && page.proposing.focus == .title)
        page.proposing.closeIfEmpty()
        #expect(page.editor.pages == [.proposedProfile])
        page.lines.open()
        #expect(page.editor.pages == [.readyLines])
        page.proposing.open()
        page.editor.pagesChanged(to: [])
        #expect(page.editor.pages.isEmpty && page.proposing.rowLine == .decided(.kept))
    }

    @Test("a page with nothing to show any more closes")
    func closes() async throws {
        let page = try await ProposalPage()
        page.proposing.open()
        page.composing.isRecorded.withLock { $0 = false }
        await page.proposing.load()
        #expect(page.proposing.standing == nil)
        page.proposing.closeIfEmpty()
        #expect(page.editor.pages.isEmpty)
    }

    @Test("it is read again when the CV's language changes, in the new one")
    func language() async throws {
        let page = try await ProposalPage()
        let before = page.proposing.occasion
        await page.editor.keepFoundLanguage("it")
        #expect(page.proposing.occasion != before)
        await page.proposing.load()
        #expect(page.composing.languages.withLock { $0 } == [nil, "it"])
    }

    @Test("an accepted profile is not offered for correction, and one in words of theirs is")
    func corrections() async throws {
        let page = try await ProposalPage()
        await page.proposing.use(try page.proposal())
        #expect(page.editor.shownCV?.ownTexts(isCutOff: { _ in false }).isEmpty == true)
        await page.proposing.undo()
        page.proposing.startEditing()
        page.proposing.editing?.words = "Sono puntuale."
        await page.proposing.useEdited()
        #expect(page.editor.shownCV?.ownTexts(isCutOff: { _ in false }).map(\.text) == ["Sono puntuale."])
    }
}
