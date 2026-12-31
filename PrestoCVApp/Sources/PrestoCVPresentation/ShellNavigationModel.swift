import Foundation
import Observation
import PrestoCVWorkflowPorts

/// The column a compact screen shows: the list, or the opened CV.
public enum ShellColumn: Hashable, Sendable {
    case sidebar
    case detail
}

/// What became of a request to leave the open editor: it was left, or it stays because its text is not stored and no
/// write can store it as it is (the status says why).
public enum LeaveVerdict: Hashable, Sendable {
    case left
    case stayed(SaveStatus)
}

/// What the shell shows in its window.
public enum ShellScreen: Hashable, Sendable {
    /// The store is being read.
    case loading
    /// The welcome of a first run, with the ways to start.
    case welcome
    /// The list in the sidebar and the open CV in the detail.
    case split
}

/// What the shell has open, which column a compact screen shows first, and whether the welcome or the split view shows.
/// The views bind to it and forward the person's taps; the rules that a stored CV closes when its row goes and that a
/// draft stays until the list showed it are here (R5).
///
/// The shell owns the open CV's editor. Leaving it never waits for the store: the editor left is handed to its
/// `saveNow()`, which stores every change, and the shell keeps it alive until that ended. Opening that CV again
/// meanwhile gets the same editor back, so one writer keeps its writes in order. An editor whose text no write can store
/// as it is keeps the person in it, and the verdict says why.
///
/// An editor left whose text its write did not store, because the write failed or a field cannot be read, is kept
/// (#402, decisions 16 and 17): nothing typed is dropped. The list shows a notice for each (`keptEditors`), from which
/// the person writes it again or opens it; storing every editor for the background writes the kept ones too.
@MainActor
@Observable
public final class ShellNavigationModel {
    /// What the detail shows: a stored CV, or a draft that is not stored yet. Nil when nothing is open.
    public private(set) var detail: EditorStart?

    /// The editor of what the detail shows, nil when nothing is open.
    public private(set) var editor: EditorViewModel? {
        didSet {
            guard editor !== oldValue else { return }
            readyLines = editor.map(makeReadyLines)
            corrections = editor.map(makeCorrections)
            proposedProfile = editor.map(makeProposedProfile)
        }
    }

    /// The ready lines of the person's trade beside the open CV (#720): they come and go with its editor.
    public private(set) var readyLines: ReadyLinesViewModel?

    /// The corrections of the person's own texts (#993), the same for the card, the menu and the page: they come and go
    /// with the editor.
    public private(set) var corrections: CorrectionsViewModel?

    /// The profile proposed from the person's answers (#993), the same for its row and its page.
    public private(set) var proposedProfile: ProfileProposalViewModel?

    /// What waits for the person beside the open CV now, for the page beside the form; the export sheet has its own.
    /// The corrections are left out while their page is open: it is there, beside the CV's page.
    public var exportNotice: [ExportNoticeRow] {
        let isPageOpen = editor?.pages == [.corrections]
        let none = CorrectionCounts(corrections: 0, cutOffs: 0)
        return ExportNoticeRow.rows(
            corrections: isPageOpen ? none : corrections?.counts ?? none,
            linesWaiting: readyLines?.count.waiting ?? 0)
    }

    /// The export sheet over the open CV, nil when none is open. It goes with the editor it was opened over.
    public private(set) var exportSheet: ExportSheetViewModel?

    /// The import the detail shows in place of a CV, nil when it shows none. It goes, stopped, when anything else opens
    /// or the person goes back to the list, and a pasted text goes with it (decision 9 of #404).
    public private(set) var importer: ImportViewModel?

    /// The review of the import whose draft the editor shows, nil for any other CV. It ends once that editor stored a
    /// change the person made, and goes with the editor when anything else opens; it outlives its end for a sheet open
    /// over it.
    public private(set) var review: ImportReviewViewModel?

    /// The coach's chat over the shell, nil while none shows (`showCoach()`).
    public internal(set) var coach: CoachChatViewModel?

    /// The chat closed last, which may still keep its answers: the next one waits for it.
    @ObservationIgnored var leftCoach: CoachChatViewModel?

    /// The notice of the coach's questions left halfway, over the list and among the ways to start (`readReminder()`).
    public let reminder: CoachReminderViewModel

    /// The import's review while its sheet is open, for the view to show the sheet.
    public var reviewSheet: ImportReviewViewModel? { review.flatMap { $0.isSheetShown ? $0 : nil } }

    /// The question about a file opened in the app while the open CV's text cannot be stored as it is, nil when none
    /// is asked (`receive(file:)`); it names what the file holds. The shell holds the file until the person answers
    /// (`keepEditing()`, `discardAndImport()`), or until the editor goes.
    public private(set) var question: OpenedFileQuestion?

    /// Whether Settings shows in a sheet over the shell. The view binds its sheet to it; `receive(file:)` clears it.
    public var showsSettings = false

    /// Whether the sheet of the ways to start a CV shows over the shell. The view binds its sheet to it; `receive(file:)`
    /// clears it.
    public var showsNewCV = false

    /// The way to start the person chose in that sheet, run once the sheet has gone (`sheetDismissed()`).
    @ObservationIgnored private var chosenInSheet: StartChoice?

    /// The page beside the open CV's form while the detail has room for it (`previewRoomChanged(to:)`), once the editor
    /// has read its CV; nil otherwise (#703). It outlives the room while something it opened is on the screen: whether
    /// its column shows is `showsPreview`.
    public private(set) var preview: LivePreviewViewModel?

    /// Whether the column of the page shows beside the form.
    public var showsPreview: Bool { hasRoomForAPreview && preview != nil }

    /// Whether the detail has room for the page beside the form.
    private var hasRoomForAPreview = false

    /// The editor whose export sheet opens once it has read its CV (`openThenExport(_:)`); nil when none waits.
    @ObservationIgnored private var pendingExport: EditorViewModel?

    /// Closes the sheet of the ways to start a CV on the person's choice, kept until the sheet has gone: the view starts
    /// it then (`sheetDismissed()`), never before.
    public func choose(_ choice: StartChoice) {
        chosenInSheet = choice
        showsNewCV = false
    }

    /// The sheet of the ways to start a CV has gone: the choice made in it, once, for the view to start, nil when none
    /// was made or a file opened since took it away (`receive(file:)`).
    public func sheetDismissed() -> StartChoice? {
        defer { chosenInSheet = nil }
        return chosenInSheet
    }

    /// The report of the released app's import, which `receive(file:)` closes as Not now does when it shows over the
    /// shell. Set by the composition; nil where no report exists.
    @ObservationIgnored public var legacyReport: LegacyImportReportViewModel?

    @ObservationIgnored private let makeEditor: @MainActor (EditorStart, @escaping @MainActor () -> Void) -> EditorViewModel
    @ObservationIgnored private let makeExportSheet: @MainActor (EditorViewModel) -> ExportSheetViewModel?
    @ObservationIgnored private let makePreview: @MainActor (ExportSheetViewModel) -> LivePreviewViewModel
    @ObservationIgnored private let makeReadyLines: @MainActor (EditorViewModel) -> ReadyLinesViewModel
    @ObservationIgnored private let makeCorrections: @MainActor (EditorViewModel) -> CorrectionsViewModel
    @ObservationIgnored private let makeProposedProfile: @MainActor (EditorViewModel) -> ProfileProposalViewModel
    @ObservationIgnored private let makeImporter: @MainActor () -> ImportViewModel
    /// Makes the coach's chat, which waits for the closure it is given before it reads the session kept.
    @ObservationIgnored let makeCoach: @MainActor (@escaping @MainActor () async -> Void) -> CoachChatViewModel
    /// Holds a file opened in the app while its question shows, and lets go one no import takes (`receive(file:)`).
    @ObservationIgnored let files: FileHolder
    /// The file the question is about, held from its arrival until the person answers; nil while none is asked.
    @ObservationIgnored private var heldFile: FileHold?
    /// Waits for the editor's copy to end when a file arrived during it (`receive(file:)`); nil while none waits.
    @ObservationIgnored private var waitingForCopy: Task<Void, Never>?
    @ObservationIgnored private let backgroundTime: any BackgroundTime
    /// The editors left and still storing, each by the number of its leaving.
    @ObservationIgnored private var flushing: [Int: Leaving] = [:]
    @ObservationIgnored private var leavings = 0
    /// The editors left whose write ended without storing their text, each by the number of its leaving. Observed: the
    /// list shows a notice for each.
    private var kept: [Int: Kept] = [:]

    /// An editor left, what it opened, and its `saveNow()`, which stores it.
    private struct Leaving {
        let editor: EditorViewModel
        let start: EditorStart
        let storing: Task<Void, Never>
    }

    /// An editor left whose text is not stored, and what it opened.
    private struct Kept {
        let editor: EditorViewModel
        let start: EditorStart
    }

    /// The editors left whose text is not stored, in the order they were left, for the list's notices. One that stored
    /// its text since is no longer among them.
    public var keptEditors: [KeptEditor] {
        kept.sorted { $0.key < $1.key }
            .filter { Self.keeps($0.value.editor.saveStatus) }
            .map { KeptEditor(id: $0.key, editor: $0.value.editor) }
    }

    /// Whether the detail shows a draft the store does not hold: the list has no row for it, and must not say that
    /// there is no CV beside it (#700).
    public var showsAnUnstoredDraft: Bool {
        if case .draft = detail { selection == nil } else { false }
    }

    /// The stored CV open in the detail: the one the detail opened, or the copy its editor was saved as since. Nil when
    /// none is open or the detail holds a draft, which has no row.
    public var selection: CVReference? {
        guard case .stored(let reference)? = detail else { return nil }
        return editor?.storedReference ?? reference
    }

    /// The column a compact screen shows: the detail when something is open, the import too, otherwise the list. A
    /// regular screen shows both columns whatever this says.
    public var preferredColumn: ShellColumn { detail == nil && importer == nil ? .sidebar : .detail }

    /// Whether the person can leave the open editor now. While they cannot, the view offers no way back, and a selection
    /// stays where it was (`open(_:)` and `deselect()` say why).
    public var canLeave: Bool { blockingStatus == nil }

    /// - Parameters:
    ///   - makeEditor: Makes the editor of what the detail opens, which calls the hook it is given as it calls its
    ///     `storeChanged`.
    ///   - makeExportSheet: Makes the export sheet over an editor; nil while the editor has not read its CV.
    ///   - makePreview: Makes the page beside the form out of an export of its own.
    ///   - makeReadyLines: Makes the ready lines beside an editor.
    ///   - makeCorrections: Makes the corrections beside an editor.
    ///   - makeProposedProfile: Makes the proposed profile beside an editor.
    ///   - makeImporter: Makes the import the detail shows (`showImport()`).
    ///   - makeCoach: Makes the coach's chat (`showCoach()`), which reads the session kept once the closure it is given
    ///     ended.
    ///   - reminder: The notice of the coach's questions left halfway.
    ///   - files: The files of the imports it makes, to hold a file opened in the app while its question shows, and to
    ///     let go one that none of them takes.
    ///   - backgroundTime: The time the system grants to end the writes once the app leaves the foreground.
    public init(
        makeEditor: @escaping @MainActor (EditorStart, @escaping @MainActor () -> Void) -> EditorViewModel,
        makeExportSheet: @escaping @MainActor (EditorViewModel) -> ExportSheetViewModel?,
        makePreview: @escaping @MainActor (ExportSheetViewModel) -> LivePreviewViewModel,
        makeReadyLines: @escaping @MainActor (EditorViewModel) -> ReadyLinesViewModel,
        makeCorrections: @escaping @MainActor (EditorViewModel) -> CorrectionsViewModel,
        makeProposedProfile: @escaping @MainActor (EditorViewModel) -> ProfileProposalViewModel,
        makeImporter: @escaping @MainActor () -> ImportViewModel,
        makeCoach: @escaping @MainActor (@escaping @MainActor () async -> Void) -> CoachChatViewModel,
        reminder: CoachReminderViewModel,
        files: any ImportFileReading,
        backgroundTime: any BackgroundTime
    ) {
        self.makeEditor = makeEditor
        self.makeExportSheet = makeExportSheet
        self.makePreview = makePreview
        self.makeReadyLines = makeReadyLines
        self.makeCorrections = makeCorrections
        self.makeProposedProfile = makeProposedProfile
        self.makeImporter = makeImporter
        self.makeCoach = makeCoach
        self.reminder = reminder
        self.files = FileHolder(files: files)
        self.backgroundTime = backgroundTime
    }

    isolated deinit {
        waitingForCopy?.cancel()
        if let heldFile { files.letGo(heldFile) }
    }

    /// The scene became active, or stopped being active. On its way to the background a scene is inactive first, and from
    /// then on the open CV, the ones left and the ones kept are stored at once, under time asked of the system, so that a
    /// suspension does not cut a write off; the time is given back once every write ended. As any store the person asks
    /// for, it names the fields that cannot be read.
    public func sceneChanged(isActive: Bool) {
        coach?.sceneChanged(isActive: isActive)
        guard !isActive else { return }
        let hold = backgroundTime.hold()
        Task {
            await flushAll()
            hold.end()
        }
    }

    /// Opens a stored CV or a draft in the detail, in place of what was open. Opening the stored CV that is open changes
    /// nothing, and opening the row of the draft that is open, once stored, only selects it: its editor and its review
    /// stay. A draft is new each time, so it always replaces. Opening a CV whose editor was left and still stores it,
    /// or is kept, gets that editor back. The editor that was open stays when its text cannot be stored as it is.
    @discardableResult
    public func open(_ start: EditorStart) -> LeaveVerdict { open(start, review: nil) }

    /// Opens `start` as `open(_:)` does, with the review of the import it comes from, if any. The review ends at the
    /// editor's first write the store took that held a change the person made: a draft has nothing another save could
    /// change before it is stored, and a store of the draft as it was imported, as the editor's own, the list's read or
    /// the app leaving the foreground makes, leaves the review shown. The hook holds this review only, so that a late
    /// write of an editor left behind ends no other; while the shell shows this review, its editor is the one made
    /// here.
    @discardableResult
    func open(_ start: EditorStart, review: ImportReview?) -> LeaveVerdict { open(start, review: review, stored: {}) }

    /// Opens `start` as `open(_:review:)` does, and calls `stored` too each time the editor finds the store changed.
    @discardableResult
    func open(_ start: EditorStart, review: ImportReview?, stored: @escaping @MainActor () -> Void) -> LeaveVerdict {
        if case .stored(let reference) = start, reference == selection { return .left }
        if let status = blockingStatus { return .stayed(status) }
        if case .stored(let reference) = start, reference == editor?.storedReference {
            detail = start
            return .left
        }
        letGo()
        detail = start
        let shown = review.map(ImportReviewViewModel.init(review:))
        self.review = shown
        editor = takeBack(start) ?? makeEditor(start) { [weak self, weak shown] in
            stored()
            guard let shown, self?.review === shown, self?.editor?.storedAChange == true else { return }
            shown.editorStored()
        }
        showPreview()
        return .left
    }

    /// Closes what the detail shows, so that the list shows, unless the editor's text cannot be stored as it is. A
    /// running import stops.
    @discardableResult
    public func deselect() -> LeaveVerdict {
        guard detail != nil || importer != nil else { return .left }
        if let status = blockingStatus { return .stayed(status) }
        letGo()
        detail = nil
        return .left
    }

    /// Shows the import in the detail, in place of what was open, as `open(_:)` does: the editor that was open stays
    /// when its text cannot be stored as it is. While the import shows, the same import stays, with its text.
    @discardableResult
    public func showImport() -> LeaveVerdict {
        guard importer == nil else { return .left }
        if let status = blockingStatus { return .stayed(status) }
        letGo()
        detail = nil
        importer = makeImporter()
        return .left
    }

    // MARK: Export

    /// Opens the export sheet over the open CV and starts its export of the form as it stands, saved or not. Nothing opens
    /// while no CV is open or its editor has not read it yet; while the sheet is open, the same sheet stays. With the
    /// page beside the form, the look is chosen there: its PDF goes to the system's share at once (#703).
    public func openExport() {
        if let preview {
            preview.send()
            return
        }
        guard exportSheet == nil, let editor, let sheet = makeExportSheet(editor) else { return }
        exportSheet = sheet
        sheet.start()
    }

    /// Closes the export sheet: its running export stops and its PDF is dropped. The page beside the form comes then,
    /// where there is room for it: under the sheet it would miss a look or a language chosen there.
    public func closeExport() {
        dropExportSheet()
        showPreview()
    }

    /// "Review" on a row of the export's notice: closes the sheet, and leads to the first line that waits for a value,
    /// or to the corrections.
    public func review(_ row: ExportNoticeRow) {
        if exportSheet != nil { closeExport() }
        switch row {
        case .readyLines: readyLines?.review()
        case .corrections: corrections?.open()
        }
    }

    private func dropExportSheet() {
        exportSheet?.stop()
        exportSheet = nil
    }

    /// The detail has room for the page beside the form, or no longer: the page comes once the open CV is read and no
    /// export sheet is over it, and goes with its running export. Turning the iPad closes nothing the person is using:
    /// what the page opened stays until they close it, and a tap on Export that still waits opens the export sheet.
    public func previewRoomChanged(to hasRoom: Bool) {
        guard hasRoom != hasRoomForAPreview else { return }
        hasRoomForAPreview = hasRoom
        if hasRoom { return showPreview() }
        let waitsToSend = preview?.waitsToSend == true
        hidePreviewOnceUnused()
        if waitsToSend { openExport() }
    }

    /// Drops the page that lost its room, once nothing it opened is on the screen; until then it looks again at each
    /// change of that. Room that came back meanwhile keeps it.
    private func hidePreviewOnceUnused() {
        guard !hasRoomForAPreview, let preview else { return }
        let isUsed = withObservationTracking {
            preview.hasSomethingOpen
        } onChange: { [weak self, weak preview] in
            Task { @MainActor in
                guard let self, let preview, self.preview === preview else { return }
                self.hidePreviewOnceUnused()
            }
        }
        if !isUsed { hidePreview() }
    }

    /// Shows the page of the open CV where there is room, once its editor has read it; until then it looks again at
    /// each change of what the editor holds.
    private func showPreview() {
        guard hasRoomForAPreview, preview == nil, exportSheet == nil, let editor else { return }
        guard let sheet = makeExportSheet(editor) else {
            withObservationTracking {
                _ = editor.exportSnapshot()
            } onChange: { [weak self, weak editor] in
                Task { @MainActor in
                    guard let self, let editor, self.editor === editor else { return }
                    self.showPreview()
                }
            }
            return
        }
        let preview = makePreview(sheet)
        self.preview = preview
        preview.start()
    }

    private func hidePreview() {
        preview?.stop()
        preview = nil
    }

    /// Opens a stored CV as `open(_:)` does, then its export sheet, once its editor has read it (#694): "Export PDF" on
    /// the list. The verdict is `open(_:)`'s: while the open CV cannot be left, nothing opens and nothing is exported.
    /// Anything opened meanwhile, going back, or a CV that could not be read (gone, or a store that failed) drops the
    /// export that waits: reading it again later is not a tap on Export PDF.
    @discardableResult
    public func openThenExport(_ reference: CVReference) -> LeaveVerdict {
        let verdict = open(.stored(reference))
        guard verdict == .left, let editor else { return verdict }
        pendingExport = editor
        exportWhenRead()
        return verdict
    }

    /// Opens the export sheet of the editor that waits for it, once that editor has read its CV; until then it watches
    /// how far the editor got and what its snapshot reads, and looks again at each change. An editor that could not
    /// read its CV drops the export.
    private func exportWhenRead() {
        guard let waiting = pendingExport else { return }
        guard waiting === editor, waiting.opening != .failed, waiting.opening != .missing else {
            pendingExport = nil
            return
        }
        guard waiting.exportSnapshot() == nil else {
            pendingExport = nil
            // The page waits for the same reading: whichever hears of it first, Export goes through the page
            showPreview()
            openExport()
            return
        }
        withObservationTracking {
            _ = waiting.opening
            _ = waiting.exportSnapshot()
        } onChange: { [weak self] in
            Task { @MainActor in self?.exportWhenRead() }
        }
    }

    /// Stores the open editor, which stays open, waits for the editors left before it to end their writes, and writes
    /// the kept ones again: for the scene leaving the foreground (`sceneChanged(isActive:)`). A kept editor whose text
    /// is stored then is no longer kept.
    func flushAll() async {
        let open = editor
        let left = flushing.values.map(\.storing)
        let keptOnes = kept.values.map(\.editor)
        await open?.saveNow()
        await coach?.settled()
        await leftCoach?.settled()
        for storing in left { await storing.value }
        for editor in keptOnes { await editor.saveNow() }
        prune()
    }

    // MARK: Kept editors

    /// Opens a kept editor in the detail, in place of what was open, as `open(_:)` does: the editor that was open stays
    /// when its text cannot be stored as it is. A kept editor no longer kept, because a write stored it meanwhile,
    /// opens nothing.
    @discardableResult
    public func openKept(_ id: Int) -> LeaveVerdict {
        guard let found = kept[id] else { return .left }
        if let status = blockingStatus { return .stayed(status) }
        letGo()
        kept[id] = nil
        detail = found.editor.storedReference.map { .stored($0) } ?? found.start
        editor = found.editor
        showPreview()
        return .left
    }

    /// Writes a kept editor's text again, from the notice's Retry. Stored, it is no longer kept; a write that fails
    /// again keeps it.
    public func retryKept(_ id: Int) async {
        guard let found = kept[id] else { return }
        await found.editor.saveNow()
        prune()
    }

    /// What the window shows. A first run shows the welcome until something is open, the import too; a store that was
    /// used, or could not be read, shows the split view, whose list says why. An editor left with text the store does not
    /// have shows the split view too, on a first run as well: only its list shows the notice with Open and Retry. Once
    /// Retry stores a first draft, the welcome shows again until the first run is read again and finds the stored CV.
    public func screen(for firstRun: FirstRunState) -> ShellScreen {
        if detail != nil || importer != nil || !keptEditors.isEmpty { return .split }
        switch firstRun {
        case .loading: return .loading
        case .firstRun: return .welcome
        case .returning, .failed: return .split
        }
    }

    /// The listed row of the open CV, nil when none is open or the list does not have it.
    public func selectedRow(in rows: [CVRow]) -> CVRow? {
        guard let selection else { return nil }
        return rows.first { $0.reference == selection }
    }

    /// The listed row of the CV the page shows, for the page's picture: also of a CV that began as a draft, once it is
    /// stored, which has a row that is not selected. Nil when the list does not have it.
    public func openRow(in rows: [CVRow]) -> CVRow? {
        guard let shown = editor?.storedReference ?? selection else { return nil }
        return rows.first { $0.reference == shown }
    }

    /// The system moved to `column`. Going back to the list closes what is open only while the split view shows one
    /// column at a time: the sidebar the system writes while the split view changes between one column and two (a
    /// rotation, a resized window) is not the person going back. Nor is the sidebar it writes while the person goes
    /// back from a row's page, or from the page of the personal details, to the CV's form: it writes it before it closes
    /// the page, so the CV stays open while a page is.
    public func columnChanged(to column: ShellColumn, isCollapsed: Bool) {
        guard column == .sidebar, isCollapsed, editor?.showsAPage != true else { return }
        _ = deselect()
    }

    /// Closes the open CV when the list no longer has it, such as after it was deleted or the store lost it, unless its
    /// text cannot be stored as it is: the person can still keep it as a copy. A draft stays until a row showed the CV
    /// its editor stored, and closes in the same way once that row goes (#985); it never becomes the CV selected, which
    /// would close the page the person is typing in. A copy the editor just stored stays until a row showed it too: the
    /// rows may have been read before it was stored.
    public func reconcile(with rows: [CVRow]) {
        guard let selection else { return closeDraft(goneFrom: rows) }
        if selectedRow(in: rows) != nil {
            editor?.unlistedCopy = nil
            return
        }
        guard selection != editor?.unlistedCopy else { return }
        _ = deselect()
    }

    /// Closes the open draft when the rows showed its CV before and no longer hold it. A row is proof enough that the
    /// CV is stored: the list may show it before the editor hears that its first write ended, and is not told again.
    private func closeDraft(goneFrom rows: [CVRow]) {
        guard let editor, let own = editor.base.map({ CVReference(id: $0.id) }) else { return }
        if rows.contains(where: { $0.reference == own }) {
            editor.listedDraft = own
        } else if editor.listedDraft == own {
            _ = deselect()
        }
    }

    // MARK: Discarding

    /// Drops the open editor and its text that is not stored, on the person's word, so that the detail shows nothing:
    /// after another window deleted the CV, the person chose not to keep the text as a copy, or the CV could not be
    /// opened. Nothing is written. In any other state it does nothing, and so while a copy runs (`isReplacing`): the copy
    /// may store the text the person meant to drop, and the editor goes on with it.
    public func discardEditor() {
        guard let editor, editor.canBeDiscarded else { return }
        dropEditor()
    }

    /// Drops the open editor with its text that is not stored, and what goes with it, so that the detail shows nothing.
    /// Nothing is written, and the question about a file goes with the editor it was about.
    private func dropEditor() {
        dropQuestion()
        hidePreview()
        editor?.whenSaved = nil
        editor = nil
        detail = nil
        review = nil
    }

    // MARK: A file opened in the app

    /// A file opened in the app from another app, a PDF or the ZIP of LinkedIn's data archive (#166): the import
    /// shows, in place of what was open, as `showImport()` shows it, and reads the file as its kind says
    /// (`importOpenedFile(at:)`); while it reads another, the file is let go (one import at a time).
    ///
    /// An editor whose text cannot be stored as it is keeps the person in it, and the shell holds the file and asks
    /// whether to keep editing or to discard the edits and import it (`question`). The sheets over the editor and over the shell close, so
    /// that the question shows. While it shows, a newer file takes the place of the one held, which is let go, and the
    /// question then names the newer file's kind, so that Discard imports what the question named; the same file opened
    /// again is held once.
    ///
    /// The question is never asked while the editor's copy runs (`isReplacing`): the copy may store the text, and an
    /// answer given meanwhile could not be carried out. The file is held with no question, and decided again as on
    /// arrival once the copy ended: the sheets the person opened while it waited close again, then it goes the ordinary way
    /// when the editor's text can then be stored, and the question shows otherwise.
    /// - Returns: The end of the receive of the import or of the shell's hold, after which a part that handed the file
    ///   over may let its own hold go; nil when nothing received it.
    @discardableResult
    public func receive(file url: URL) -> FileReceipt? {
        closeSheetsOverTheShell()
        if let held = heldFile {
            guard !url.namesTheSameFile(as: held.url) else { return held.receipt }
            let newer = files.hold(url)
            heldFile = newer
            if case .keepEditingOrDiscard(let status, _) = question {
                question = .keepEditingOrDiscard(status, OpenedFileKind(of: url))
            }
            files.letGo(held)
            return newer.receipt
        }
        switch showImport() {
        case .left:
            return importer?.importOpenedFile(at: url)
        case .stayed:
            let hold = files.hold(url)
            heldFile = hold
            closeSheetsOverTheEditor()
            decideHeldFile()
            return hold.receipt
        }
    }

    /// The review's sheet is gone: when the person chose a value in it, the editor shows its field. The view calls it
    /// once the sheet has left, so that the focus is not taken by a field under it.
    public func reviewSheetWent() {
        guard let entry = review?.takeChosen() else { return }
        editor?.showReviewed(entry.field)
    }

    /// The export's sheet, what the page beside the form opened and the review's sheet over the editor close, so that
    /// the question about the file held shows.
    private func closeSheetsOverTheEditor() {
        pendingExport = nil
        preview?.closeSheets()
        closeExport()
        review?.closeSheet()
    }

    /// A file handed over by another app is the person's newest request: Settings, the sheet of the ways to start a CV,
    /// the coach's chat, which keeps its answers, and the import's report, which cover the shell, close, so that the
    /// import or the question shows. The report closes as Not now does and stays closed for this launch, which
    /// keeps the old copies and the reminder for the next launch.
    private func closeSheetsOverTheShell() {
        showsSettings = false
        showsNewCV = false
        chosenInSheet = nil
        closeCoach()
        legacyReport?.dismissForTheLaunch()
    }

    /// Decides what to do with the file held: waits while the editor's copy runs, then imports it the ordinary way when
    /// the editor's text can be stored, or asks the question. Once the copy ended, the sheets over the shell and over the
    /// editor close again: the person may have opened one while the file waited, and it would cover the import or the
    /// question, or start the choice made in it in their place.
    private func decideHeldFile() {
        guard let held = heldFile, question == nil, waitingForCopy == nil else { return }
        if let editor, let copy = editor.replacing {
            waitingForCopy = Task { [weak self] in
                await copy.value
                guard !Task.isCancelled, let self else { return }
                self.waitingForCopy = nil
                self.closeSheetsOverTheShell()
                self.closeSheetsOverTheEditor()
                self.decideHeldFile()
            }
            return
        }
        // The file is out of the shell's hold while the import is shown, so that leaving the editor does not let it go
        heldFile = nil
        switch showImport() {
        case .left:
            let taken = importer?.importOpenedFile(at: held.url)
            files.letGo(held, after: taken)
        case .stayed(let status):
            heldFile = held
            question = .keepEditingOrDiscard(status, OpenedFileKind(of: held.url))
        }
    }

    /// The person keeps editing: the file held for the question is let go, and the editor stays with its text and its
    /// status. With no question asked it does nothing.
    public func keepEditing() {
        guard question != nil else { return }
        dropQuestion()
    }

    /// The person discards their edits and imports the file held: the editor goes with its text that is not stored, on
    /// the person's word, whatever its status, and nothing is written; the import shows and reads the file. The import
    /// holds the file before the shell lets its own hold go, so its copy is never removed under it. With no question
    /// asked it does nothing. While a copy of the editor's text runs (`isReplacing`) the editor stays, as `discardEditor()`
    /// leaves it: the copy would store the text the person meant to drop. The question goes at the tap, as the system
    /// closes its dialog after the button and a question left shown would then be answered "keep editing"; the file
    /// stays held and is decided again once the copy ended, as a file that arrived during the copy is.
    public func discardAndImport() {
        guard let held = heldFile, question != nil else { return }
        if let editor, editor.isReplacing {
            question = nil
            decideHeldFile()
            return
        }
        heldFile = nil
        question = nil
        dropEditor()
        showImport()
        let taken = importer?.importOpenedFile(at: held.url)
        files.letGo(held, after: taken)
    }

    /// The question goes, and the file held for it is let go.
    private func dropQuestion() {
        waitingForCopy?.cancel()
        waitingForCopy = nil
        guard let held = heldFile else { return }
        heldFile = nil
        question = nil
        files.letGo(held)
    }

    // MARK: Leaving

    /// Stores the open editor, and waits for the editors left to end their writes and for the chat closed last to keep its
    /// answers: what the coach reads next is then whole.
    func storedBeforeTheCoach() async {
        let left = flushing.values.map(\.storing)
        await editor?.saveNow()
        for storing in left { await storing.value }
        await leftCoach?.settled()
    }

    /// The status of the open editor when no write can store its text as it is, so that leaving would lose it: another
    /// save conflicts, the CV is gone, the store refuses the text, or a text or the CV is above its limit.
    var blockingStatus: SaveStatus? {
        guard let status = editor?.saveStatus, status.blocksLeaving else { return nil }
        return status
    }

    /// Lets the question's file go, stops and drops the import for good (a late paste or picked file starts nothing),
    /// closes the export sheet of the open editor and drops its review, then hands the editor to its `saveNow()`
    /// and keeps it alive until that ended; when that did not store its text, the editor is kept (`landed(_:)`). Every
    /// caller reads what the detail opened before it changes the detail.
    private func letGo() {
        // An editor taken back while it still stores is the same object: the export it waited for is not asked again
        pendingExport = nil
        dropQuestion()
        importer?.discard()
        importer = nil
        dropExportSheet()
        hidePreview()
        review = nil
        guard let left = editor else { return }
        let start = detail ?? .blank
        editor = nil
        leavings += 1
        let number = leavings
        let storing = Task { [weak self] in
            await left.saveNow()
            self?.landed(number)
        }
        flushing[number] = Leaving(editor: left, start: start, storing: storing)
    }

    /// The write of the editor left as `number` ended: it is no longer among the ones storing, and is kept when its text
    /// is not stored. One taken back meanwhile is open again, and nothing changes.
    private func landed(_ number: Int) {
        guard let leaving = flushing.removeValue(forKey: number) else { return }
        if Self.keeps(leaving.editor.saveStatus) {
            kept[number] = Kept(editor: leaving.editor, start: leaving.start)
        } else {
            // It holds what holds the editor
            leaving.editor.whenSaved = nil
        }
        prune()
    }

    /// Whether an editor left with this status still holds text the store does not have. A text too short to be a CV
    /// is not one: nothing worth keeping was typed (#402).
    static func keeps(_ status: SaveStatus) -> Bool {
        switch status {
        case .saved, .notEnoughContent: return false
        case .pending, .saving, .textTooLong, .tooManyEntries, .tooLarge, .unreadable, .conflict, .deletedElsewhere, .failed:
            return true
        }
    }

    /// Lets go of the kept editors whose text a write stored since.
    private func prune() {
        let held = kept.filter { Self.keeps($0.value.editor.saveStatus) }
        if held.count != kept.count { kept = held }
    }

    /// The editor left that still stores the CV `start` opens, or is kept with it, no longer among the ones left or kept;
    /// nil when none does. It is found by the CV it stores now, not by what it opened, since a draft stores a CV from its
    /// first write on. Taking it back keeps its writer: its writes stay in order, and its text not stored yet is not read
    /// again from an older revision, which would conflict with its own write (#402).
    private func takeBack(_ start: EditorStart) -> EditorViewModel? {
        guard case .stored(let reference) = start else { return nil }
        if let found = flushing.first(where: { $0.value.editor.storedReference == reference }) {
            flushing[found.key] = nil
            return found.value.editor
        }
        if let found = kept.first(where: { $0.value.editor.storedReference == reference }) {
            kept[found.key] = nil
            return found.value.editor
        }
        return nil
    }
}
