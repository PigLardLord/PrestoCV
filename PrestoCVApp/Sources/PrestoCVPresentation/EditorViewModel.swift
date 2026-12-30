import Foundation
import Observation
internal import PrestoCVApplication
internal import PrestoCVDomain
import PrestoCVWorkflowPorts

/// The editor of one CV: the person's text, stored by itself a pause after the last change and at once when the editor is
/// left, and given as it stands to the export sheet.
///
/// It presents; it decides nothing. What may be stored is the domain's verdict (`CV.saveCheck()`), when to write is the
/// `Autosave` of the application layer, and the store is the port it is given (ADR 0010).
@MainActor
@Observable
public final class EditorViewModel {

    /// The person's text. Every change goes to the store a pause later.
    public var content: EditorContent {
        get { form }
        set { edit(newValue) }
    }

    /// The row the person asked to remove, which waits for `confirmRemoval()` or `cancelRemoval()`.
    public internal(set) var pendingRemoval: RowRemoval?
    /// The row just added, which the view focuses and scrolls into view, then reports with `rowWasShown()`.
    public internal(set) var addedRow: RowID?
    /// The row open on a page of its own where the screen is narrow, which the view shows over the form; nil while the
    /// form shows every row in place.
    public internal(set) var openedEntry: EditorEntry?
    /// The field the menu's Rename asked for, which the view focuses and scrolls into view, then reports with
    /// `fieldWasFocused()`.
    public internal(set) var fieldToFocus: EditorField?
    /// The place a value chosen in the import's review leads to (`showReviewed`), which the view brings into view and
    /// focuses, then reports with `spotWasShown(_:)`.
    public internal(set) var spotToShow: ReviewSpot?
    /// Whether the rows' edit mode is on: the menu's Reorder turned it on, and only `stopReordering()` turns it off.
    public internal(set) var isReordering = false
    /// The chip whose sheet the person opened, which `openedChip` gives while its row is there (#697).
    var chipShown: EditorEntry?
    /// Whether the page of the personal details is open: the card at the top of the form and the menu's Rename open
    /// it, on every screen (#696), and going back closes it (`closeDetails()`).
    public internal(set) var isDetailsOpen = false
    /// Whether the page of the ready lines is open (`openReadyLines()`), under any other page.
    var isReadyLinesOpen = false
    /// The qualification whose question is open again over that page, by its token (#720).
    var reopenedQualification: String?
    /// Whether the page of the corrections is open (`openCorrections()`), under any other page.
    var isCorrectionsOpen = false
    /// Whether the page of the proposed profile is open (`openProposedProfile()`), under any other page.
    var isProposedProfileOpen = false
    /// How many rows the person added, for the haptic of an addition: it changes once for each row added.
    public internal(set) var rowsAdded = 0
    /// How many rows went, for the haptic of a removal: it changes once for each row taken out of the form, never for a
    /// removal the person cancelled.
    public internal(set) var rowsRemoved = 0
    /// Whether the screen is narrow (an iPhone), where a row with several fields opens on a page of its own.
    var isNarrow = false

    public private(set) var opening: OpeningStatus = .opening
    /// A reload, a copy or a change of the look runs, which replaces the CV the form stands on: the notice's ways on wait
    /// until it ends.
    public private(set) var isReplacing = false
    /// Nothing is open yet: the store is being read.
    public internal(set) var saveStatus: SaveStatus = .saving

    /// What VoiceOver is still to tell of the changes (`EditorAnnouncement`): nil until the status settles somewhere other
    /// than where it stood when the CV opened, or a problem is met, and again once the view told it all. Typing and the
    /// autosave's writes (`pending`, `saving`) settle nowhere, so a save that went well tells nothing; a problem, a failure,
    /// and the save after one or the first save of a new CV, each do. The status names only the first problem, so every
    /// other one met at the same moment (a store attempt meets every problem at once), and one met while the status names
    /// another, is told after it by its note. Each problem met is told once.
    public internal(set) var announcement: EditorAnnouncement?

    /// "Saved on this device": the store holds what the form shows, and nothing waits.
    public var isSavedOnThisDevice: Bool { saveStatus == .saved }

    /// Whether the editor may be dropped with its text on the person's word (`ShellNavigationModel.discardEditor()`): the CV
    /// could not be opened, or another window deleted it and no copy runs, which could store the text meanwhile.
    var canBeDiscarded: Bool {
        switch opening {
        case .missing, .failed: true
        case .opening: false
        case .open: saveStatus == .deletedElsewhere && !isReplacing
        }
    }

    /// The tag of the language the document is written in, or nil when the CV says none.
    public var documentLanguage: String? { held?.language?.tag }

    /// The look the CV keeps, or nil when it keeps none yet.
    public var look: EditorLook? { held?.design.map(EditorLook.init) }

    // MARK: - State

    let start: EditorStart
    let editing: any CVEditing
    let clock: any Clock<Duration>
    let pause: Duration
    let copyTitle: @MainActor (String) -> String
    let storeChanged: @MainActor () -> Void

    /// The form as typed.
    var form = EditorContent.empty {
        didSet { forgetProblemsThatRead() }
    }
    /// The problems the person has met (`problems`), kept until their text reads.
    var metProblems = Set<FieldProblem>()
    /// The ids of the form's rows: every row this editor made has one no other row has had.
    @ObservationIgnored var rowIDs = RowIDs()
    /// The ids of the entries the form's rows show: it has seen every id of every CV the form stood on, those of the
    /// entries the form does not show (the projects, #851) included, and gives a new row or a copy one that no entry
    /// had (`admit`).
    @ObservationIgnored var entryIDs = EntryIDs()
    /// The CV the form stands on: its identity, the sections, and the look and the language it was opened with.
    var base: CV?
    /// The CV the writer gave back from the last change of the look or the language, nil when none was made since the form
    /// stood on `base`. Writes never carry its look and language: the writer keeps them.
    var restyled: CV?
    /// The CV the form stands on, with the look and the language chosen last: the one shown, exported and copied. Its
    /// ready lines are `base`'s, where the person's changes of them go: the writer's CV may not hold the last ones yet.
    var held: CV? {
        guard var cv = base else { return nil }
        if let restyled {
            cv.choose(design: restyled.design)
            cv.setLanguage(restyled.language)
        }
        return cv
    }
    /// The CV as the store last gave it to this editor, nil while it stored none: a later one in the list was changed
    /// somewhere else.
    var lastStored: CV?
    /// Counts the times the form took the stored CV in place of its own (`reload`): what was done to the ready lines
    /// before is not to be undone on it.
    var reloads = 0
    /// The ready lines offered for the CV now (`ReadyLinesViewModel`), nil while nobody has read them.
    var offeredLines: [LineProposal]?
    /// What was found on the person's texts (`CorrectionsViewModel`), nil while nobody asked.
    var corrections: CorrectionsRead?
    /// The CV this editor stores, nil while the store holds none of it: a draft has one after its first write, and after a
    /// copy is saved the copy is the CV it stores.
    var storedReference: CVReference? {
        guard let base, autosave?.isStored == true else { return nil }
        return CVReference(id: base.id)
    }
    /// The copy this editor was saved as, until the list showed it.
    @ObservationIgnored var unlistedCopy: CVReference?
    /// The CV of the draft this editor opened, once the list showed it; it goes with the editor, so the next draft
    /// starts with none.
    @ObservationIgnored var listedDraft: CVReference?
    @ObservationIgnored var autosave: Autosave<CV>?
    /// What waits for the CV to be stored, called at the end of a `saveNow()` that stored it: every way out of the
    /// editor goes through one. The editor holds it, so it outlives the page that asked.
    @ObservationIgnored var whenSaved: (@MainActor () async -> Void)?
    /// The writer of the CV the form stands on, which keeps its revision.
    @ObservationIgnored var writer: (any CVAutosaveWriting)?
    /// The content last given to the autosave.
    @ObservationIgnored var given: CV?
    /// The failure of the last write or of a reload or a copy, shown until a write succeeds.
    @ObservationIgnored var failure: SaveStatus?
    /// The failure of the last change of the look or the language, shown until a change succeeds. A write that succeeds
    /// does not clear it, and it never hides `failure`: a change that succeeds clears only this one.
    @ObservationIgnored var changeFailure: SaveStatus?
    /// The last replacement queued: a reload or a copy, which replaces the CV the form stands on, or a change of the
    /// look or the language. Each one runs after the one asked for before it. Edits made meanwhile wait for the last
    /// one, and are written after it. `isReplacing` follows it.
    @ObservationIgnored var replacing: Task<Void, Never>? {
        didSet { isReplacing = replacing != nil }
    }
    /// Counts the replacements asked for, so that only the last one queued clears the way (`replacing`).
    @ObservationIgnored var replacements = 0
    /// Counts the autosaves, so that one replaced cannot change the status any more.
    @ObservationIgnored var generation = 0
    /// The writes of the autosave the form stands on.
    @ObservationIgnored var writes = WritesInFlight()
    /// The rows of each section as the CV opened, in their order, which the import's review counts by.
    @ObservationIgnored private(set) var openingRows: [EditorSection: [RowID]] = [:]
    /// Counts the places asked for (`spotToShow`), so that each request is told apart.
    @ObservationIgnored var spotsAsked = 0
    /// Counts the edits that changed the form, so that a replacement can tell whether the person typed meanwhile, even
    /// if the text is back to what it was.
    @ObservationIgnored var formEdits = 0
    /// Whether the store took a change the person made: a write of a change to the CV its autosave stood on, or a look or
    /// a language the person chose, which the writer stores at once or with the first write. A write of the CV as it
    /// opened, as the list's read or the app leaving the foreground makes, holds none, unless it stores such a choice.
    @ObservationIgnored private(set) var storedAChange = false
    /// Whether the writer keeps a look or a language the person chose for the first write, as nothing was stored yet.
    @ObservationIgnored private var choiceToStore = false
    /// Counts the edits that changed the title, for the same purpose.
    @ObservationIgnored var titleEdits = 0
    /// The change elsewhere the maker was last told of (`storeChanged`), nil since the form stood on its CV: it is told
    /// once each time the editor learns it, not again while it stays.
    @ObservationIgnored var toldChangedElsewhere: SaveStatus?
    /// Where the status last settled, nil until the CV opened.
    @ObservationIgnored var settled: SaveStatus?
    /// Where the status settled that the view has not told yet.
    @ObservationIgnored var statusToTell: SaveStatus?
    /// The problems met that the view has not told yet.
    @ObservationIgnored var problemsToTell = Set<FieldProblem>()
    /// Counts the announcements, so that the view's report of an older one is told apart.
    @ObservationIgnored var announcements = 0

    /// - Parameters:
    ///   - start: What to open. Nothing is read until `load()`.
    ///   - clock: The clock the pause is measured on.
    ///   - pause: How long after the last change the form is stored.
    ///   - copyTitle: The title of a copy of a CV with the given title, in the person's language (R13).
    ///   - storeChanged: Called when the store changed, so that what shows the stored CVs can read them again: after each
    ///     write the store took, a copy saved included, after each change of the look or the language the writer stored,
    ///     and when a write, a reload or a copy found that another save or a deletion changed the CV, once each time the
    ///     editor learns it. Never for a write that failed otherwise. It is called even when the editor is gone by then.
    public init(
        start: EditorStart, editing: any CVEditing, clock: any Clock<Duration>,
        pause: Duration, copyTitle: @escaping @MainActor (String) -> String, storeChanged: @escaping @MainActor () -> Void
    ) {
        self.start = start
        self.editing = editing
        self.clock = clock
        self.pause = pause
        self.copyTitle = copyTitle
        self.storeChanged = storeChanged
    }

    /// Opens the CV. The view calls it from its `.task`; once the CV is open, it does nothing.
    public func load() async {
        guard autosave == nil else { return }
        opening = .opening
        switch start {
        case .stored(let reference):
            do {
                let stored = try await editing.load(reference.id)
                open(stored, unchangedFrom: stored, stored: stored)
            } catch {
                if autosave == nil { opening = OpeningStatus(error) }
            }
        case .blank:
            let blank = editing.new()
            open(blank, unchangedFrom: blank, stored: nil)
        case .draft(let draft):
            open(draft.cv, unchangedFrom: nil, stored: nil)
            // Given as a change, so that the pause, the status and a failure are those of any write
            if draft.isStoredUntouched { autosave?.changed(to: draft.cv) }
        }
    }

    private func open(_ cv: CV, unchangedFrom unchanged: CV?, stored: CV?) {
        guard autosave == nil else { return }
        form = admit(EditorContent(cv, ids: &rowIDs), standingOn: cv)
        openingRows = Dictionary(uniqueKeysWithValues: EditorSection.allCases.map { ($0, form.rowIDs(in: $0)) })
        pendingRemoval = nil
        openedEntry = nil
        standOn(cv, unchangedFrom: unchanged, writer: editing.autosaveWriter(startingFrom: stored), isStored: stored != nil)
        opening = .open
    }

    // MARK: - Editing

    func edit(_ content: EditorContent) {
        let admitted = admit(content, standingOn: base)
        if admitted != form { formEdits += 1 }
        if admitted.title != form.title { titleEdits += 1 }
        form = admitted
        passOnTheForm()
        refreshSaveStatus()
    }

    /// `content` with unique row ids and entry ids, the one place every entry of rows into the form passes through.
    /// The row waiting for its removal is named by its id: if that id arrives on more than one row, or on none, the
    /// rows cannot be told apart, so the request is withdrawn and nothing is removed. The row open on its page is named
    /// by its id too: the page closes when its row goes, leaves its section, or cannot be told apart from another. No
    /// row takes the id of an entry of `cv`, the CV the form stands on, that the form does not show (#851).
    func admit(_ content: EditorContent, standingOn cv: CV?) -> EditorContent {
        if let request = pendingRemoval, content.rowCount(withID: request.row) != 1 { pendingRemoval = nil }
        if let entry = openedEntry, !content.holdsOnce(entry) { openedEntry = nil }
        return rowIDs.unique(content)
            .identifyingEntries(with: &entryIDs, reserving: cv.map(EditorContent.idsNotShown) ?? [])
    }

    /// Gives the autosave the CV the form shows, unless a replacement runs: it is given once that ends.
    func passOnTheForm() {
        guard replacing == nil, let base, let autosave else { return }
        let current = formShown(on: base)
        guard current != given else { return }
        given = current
        autosave.changed(to: current)
    }

    /// The form's text on `cv`, with only the draft's marks the form has kept since it stood on its CV: a mark the form
    /// dropped stays dropped, even when the person types its value back before a write (ADR 0045).
    func formShown(on cv: CV) -> CV {
        let shown = form.applied(to: cv)
        guard let given else { return shown }
        return shown.holding(contentOf: given.holding(contentOf: shown))
    }

    /// The form stands on `cv` from now on, with an autosave of its own: what the one before did can change nothing.
    func standOn(_ cv: CV, unchangedFrom unchanged: CV?, writer: any CVAutosaveWriting, isStored: Bool) {
        generation += 1
        let mine = generation
        writes.replace()
        let mineWrites = WritesInFlight()
        let storeChanged = self.storeChanged
        let autosave = Autosave<CV>(
            content: cv, unchangedFrom: unchanged, isStored: isStored, pause: pause,
            isWorthStoring: { $0.canBeSaved }, clock: self.clock,
            onWriteFailure: { [weak self] error in self?.writeFailed(error, generation: mine) },
            // The writer and the callback held strongly: a write that ends after the editor is gone still stores what it
            // was given, and still tells it
            write: { [weak self] content, _ in
                let stored = try await mineWrites.run { try await writer.write(content) }
                if self?.generation == mine { self?.lastStored = stored }
                if content != cv || self?.choiceToStore == true { self?.storedAChange = true }
                storeChanged()
            }
        )
        autosave.onStatusChange = { [weak self] status in self?.autosaveChanged(to: status, generation: mine) }
        self.autosave = autosave
        self.writer = writer
        self.writes = mineWrites
        base = cv
        lastStored = isStored ? cv : nil
        restyled = nil
        choiceToStore = false
        given = cv
        failure = nil
        changeFailure = nil
        toldChangedElsewhere = nil
        refreshSaveStatus()
    }

    /// The writer took a change of the look or the language, which the person asked for (`byThePerson`) or the app made
    /// by itself. Once the CV is stored the writer stored it, and the maker is told the store changed; before, it keeps
    /// it for the first write.
    func writerTookAChangeOfStyle(byThePerson: Bool) {
        guard autosave?.isStored == true else {
            if byThePerson { choiceToStore = true }
            return
        }
        if byThePerson { storedAChange = true }
        storeChanged()
    }

    // MARK: - Status

    private func writeFailed(_ error: any Error, generation: Int) {
        guard generation == self.generation else { return }
        failed(with: (error as? EditFailure).map { SaveStatus($0) } ?? .failed)
        refreshSaveStatus()
    }

    /// A write, a reload or a copy failed with `status`, which the editor shows until a write succeeds. When it says that
    /// another save or a deletion changed the CV, the maker is told the store changed, unless it was told so already.
    func failed(with status: SaveStatus) {
        failure = status
        guard status.saysTheCVChangedElsewhere, status != toldChangedElsewhere else { return }
        toldChangedElsewhere = status
        storeChanged()
    }

    private func autosaveChanged(to status: Autosave<CV>.Status, generation: Int) {
        guard generation == self.generation else { return }
        if !status.hasUnresolvedFailure {
            // Nothing is left to retry: a change elsewhere found by a later write is news again
            failure = nil
            toldChangedElsewhere = nil
        }
        refreshSaveStatus()
    }

    /// Brings the status up to date, and tells the person where it settled when it moved (`announcement`).
    func refreshSaveStatus() {
        tell(status: settleSaveStatus())
    }

    /// Brings `saveStatus` up to date. Returns the status it settled on when that is news: not typing or the autosave's
    /// writes (`pending`, `saving`), which settle nowhere, nor where it stood when the CV opened. A failed write is
    /// always news, also the first of an import, which opened settled nowhere.
    func settleSaveStatus() -> SaveStatus? {
        let status = currentSaveStatus()
        if status != saveStatus { saveStatus = status }
        guard status != .pending, status != .saving, status != settled else { return nil }
        let isNews = settled != nil || failure != nil
        settled = status
        return isNews ? status : nil
    }

    private func currentSaveStatus() -> SaveStatus {
        if let failure { return failure }
        if let changeFailure { return changeFailure }
        guard replacing == nil, let base, let autosave else { return .saving }
        if let problem = problems.first { return .unreadable(problem.field) }
        switch autosave.status {
        case .writing, .retrying:
            return .saving
        case .failed:
            return .failed
        case .pending, .upToDate:
            // Text the person is still typing that cannot be read yet is not stored: it waits for them
            if autosave.isStored, autosave.storeHoldsTheContent { return form.unreadable.isEmpty ? .saved : .pending }
            return SaveStatus(waiting: form.applied(to: base).saveCheck())
        }
    }
}
