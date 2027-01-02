import DiagnosticLogging
import Foundation
import PrestoCVApplication
import PrestoCVDomain
import PrestoCVIntegration
import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// Makes the view models of the screens over the composition's one repository, clock and id source (R4, R5). A view is
/// given its view model by this factory and never builds one. The methods do no I/O: each view model loads in its own
/// `load()`.
///
/// The workflows are stateless, so the factory makes one of each and every view model shares them. The file port of the
/// import is one too, shared by every import screen: it counts the files it received, so a file handed to two screens is
/// let go only when both have released it. The exporter, the export share's file port, the look options and the languages
/// are the composition's too: every look picker offers the same installed designs, every export sheet renders through the
/// one renderer, and every share writes its PDF under the one folder the launch cleared.
/// What the launch's import of the released app's store did, the report's reading of it and removal of the old copies it
/// kept, and whether the report shows again.
struct LegacyImportAtLaunch: Sendable {
    let outcome: LegacyImportOutcome
    let review: any LegacyImportReviewing
    let reminder: any LegacyReportReminding
}

@MainActor
public final class ScreenFactory {
    private let browsing: BrowseCVsWorkflow
    /// The editing of the app, with every store of the open CV that fails in the log.
    private let editing: any CVEditing
    /// What the list edits through: `editing`, or the wrapper the composition gives it.
    private let listEditing: any CVEditing
    /// What the import screens read through: the workflow, or the wrapper the composition gives it.
    private let importing: any CVImporting
    private let importFiles: any ImportFileReading
    /// The device's document camera, for "Scan a CV" among the ways to start and in the alert of a failed scan
    private let scanning: any DocumentScanning
    private let exportFiles: any ExportFileSharing
    private let exporter: any CVExporting
    private let lookOptions: any LookOptionsProviding
    /// The languages a PDF can be written in
    private let languages: [ExportLanguage]
    /// Reads the language of the words of a CV that keeps none, for the export sheets (#407).
    private let languageDetector: any CVLanguageDetecting
    /// The language of the app: the PDF's in the shell's export sheets when a CV keeps no language and its words tell
    /// none.
    private let appLanguage: ExportLanguage
    /// The coach's interview, which the ways to start offer and the shell's chat runs (#719).
    private let coach: any CoachInterviewing
    /// Makes the search of the trades a new chat starts from (#718).
    private let makeTrades: @MainActor (ExportLanguage) -> any TradeFinding
    /// The country the device is set to, for the flags beside the languages the coach asks about (#968).
    private let region: String?
    /// The ready lines of the person's trade, beside the open CV (#720).
    private let readyLines: any ReadyLinesOffering
    private let corrections: any OwnTextCorrecting
    private let profile: any ProfileComposing
    private let clock: any TimeSource
    /// The clock the editors' autosave pause runs on.
    private let editorClock: any Clock<Duration>
    /// How long an editor waits after the last change before it stores.
    private let autosavePause: Duration
    /// The time the system grants the shell to store its editors once the app leaves the foreground.
    private let backgroundTime: any BackgroundTime
    private let legacyImport: LegacyImportAtLaunch
    /// When the app asks for a rating: told of each PDF the export sheets save or send, and watched by the shell's view.
    public let rating: RatingViewModel
    /// The editors made and not yet released. The factory never keeps one alive.
    private var editors: [WeakEditor] = []
    /// How many editors the factory has made: each one is known by its number, which is never reused.
    private var made = 0

    /// - Parameters:
    ///   - clock: The time of day, for the list's dates.
    ///   - editorClock: The clock the editors' autosave pause runs on: the composition gives the real one, a test one it
    ///     moves by hand.
    ///   - autosavePause: How long an editor waits after the last change before it stores: the autosave's own pause, but
    ///     for a UI test's launch fixture.
    ///   - importer: Reads a text or a PDF for the import.
    ///   - importFiles: Reads and lets go the files handed to the import screens.
    ///   - scanning: The device's document camera: whether it scans, and whether the person lets the app use it.
    ///   - exportFiles: Writes and removes the PDFs the export sheets hand to a share.
    ///   - exporter: Renders a CV with the design it keeps, for the export sheets.
    ///   - lookOptions: The designs, palettes and fonts the look pickers offer.
    ///   - languages: The languages a CV can be made in, which the export sheets and the coach offer.
    ///   - languageDetector: Reads the language of the words of a CV that keeps none, for the export sheets (#407).
    ///   - coach: The coach's interview, offered among the ways to start (#719).
    ///   - makeTrades: Makes the search of the trades of a new chat, for the language of its CV (#718, #968).
    ///   - region: The country the device is set to, for the flags beside the languages the coach asks about.
    ///   - readyLines: The ready lines of the person's trade, beside the open CV (#720).
    ///   - corrections: The corrections of the person's own texts, beside the open CV (#993).
    ///   - profile: The profile proposed from the person's answers to the coach, beside the open CV (#993).
    ///   - wrapListEditing: Gives the list's editing from the workflow: the composition gives it back as it is, and a UI test's
    ///     launch fixture wraps it.
    ///   - wrapImport: Gives the import screens' reading from the workflow: the composition gives it back as it is, and a UI
    ///     test's launch fixture replaces it.
    ///   - backgroundTime: The time the system grants the shell to store its editors once the app leaves the foreground.
    ///   - appLanguage: The language of the app: the PDF's in the shell's export sheets when a CV keeps no language and
    ///     its words tell none.
    ///   - legacyImport: What the launch's import of the released app's store did: the first run and the import report
    ///     read it.
    ///   - rating: Counts the PDFs saved or sent, and says when to ask for a rating.
    ///   - logger: Where the editors write a store that failed (`editor.saveFailed`).
    init(
        repository: any CVRepository, records: any CoachRecordCopying, samples: any SampleCVSource,
        ids: any IDGenerator, clock: any TimeSource,
        editorClock: any Clock<Duration>, importer: any CVTextImporting, importFiles: any ImportFileReading,
        scanning: any DocumentScanning, exportFiles: any ExportFileSharing, exporter: any CVExporting,
        lookOptions: any LookOptionsProviding, languages: [ExportLanguage], languageDetector: any CVLanguageDetecting,
        coach: any CoachInterviewing, makeTrades: @escaping @MainActor (ExportLanguage) -> any TradeFinding,
        region: String?, readyLines: any ReadyLinesOffering, corrections: any OwnTextCorrecting,
        profile: any ProfileComposing,
        wrapListEditing: (any CVEditing) -> any CVEditing, wrapImport: (any CVImporting) -> any CVImporting,
        autosavePause: Duration, backgroundTime: any BackgroundTime, appLanguage: ExportLanguage, legacyImport: LegacyImportAtLaunch,
        rating: RatingViewModel, logger: any DiagnosticLogger
    ) {
        browsing = BrowseCVsWorkflow(repository: repository, samples: samples, ids: ids, legacyImport: legacyImport.outcome)
        self.legacyImport = legacyImport
        self.rating = rating
        editing = LoggedEditing(EditCVWorkflow(repository: repository, ids: ids, records: records), logger: logger)
        listEditing = wrapListEditing(editing)
        importing = wrapImport(ImportCVWorkflow(importer: importer, ids: ids))
        self.importFiles = importFiles
        self.scanning = scanning
        self.exportFiles = exportFiles
        self.exporter = exporter
        self.lookOptions = lookOptions
        self.languages = languages
        self.languageDetector = languageDetector
        self.coach = coach
        self.makeTrades = makeTrades
        self.region = region
        self.readyLines = readyLines
        self.corrections = corrections
        self.profile = profile
        self.clock = clock
        self.editorClock = editorClock
        self.autosavePause = autosavePause
        self.backgroundTime = backgroundTime
        self.appLanguage = appLanguage
    }

    /// The list of CVs.
    /// - Parameters:
    ///   - untitled: The view's words for a CV with no title (R13).
    ///   - numbered: How the view numbers a title that reads like another row's (R13).
    ///   - barUntitled: The view's words for a CV with no title in the editor's bar (R13).
    ///   - barNewCV: The view's words for a CV not stored yet in the editor's bar (R13).
    ///
    /// Before it reads the store, the list has every editor still alive store what it shows at its turn, once
    /// (`editorsStored`, through each editor's `saveWhatItShows()`). An edit made after an editor's turn, even while that
    /// editor's own write runs, is not waited for: the autosave stores it, and that write reloads the list (the shell's
    /// editors call the list's `load()` after each write they stored). The factory holds editors weakly, and the shell
    /// keeps an editor it lets go alive until its `saveNow()` ended, which stores every edit.
    public func makeCVList(
        untitled: String, barUntitled: String, barNewCV: String, numbered: @escaping @MainActor (String, Int) -> String
    ) -> CVListViewModel {
        let clock = clock
        return CVListViewModel(
            browsing: browsing, editing: listEditing, lookOptions: lookOptions, untitled: untitled, barUntitled: barUntitled,
            barNewCV: barNewCV,
            numbered: numbered, now: { clock.now() },
            openEditors: { [weak self] in self?.editors.compactMap { $0.editor } ?? [] },
            editorsStored: { [weak self] in await self?.storeEditors() }
        )
    }

    /// The navigation of the shell: which CV is open, its editor, and which column a compact screen shows. Each editor it
    /// opens reloads `list` and `firstRun` after each write the store took, so that the list shows the CV as stored and
    /// the first CV stored ends a first run: leaving it shows the list, not the welcome. The shell keeps neither alive.
    /// Its export sheet exports the CV as the open editor shows it, and takes to that editor's CV, which stores it, a
    /// language or a look chosen in the sheet, or the language the words of a CV that keeps none were found written in
    /// (#407).
    /// - Parameters:
    ///   - copyTitle: The title of a copy of a CV with the given title, in the person's words (R13).
    ///   - fileNamePattern: The pattern of the PDF's title in a language, with "%@" where the name goes (R13).
    ///   - coachWords: The words for a key of the coach's options in a language: one picked is kept in the chat's, and
    ///     goes into the CV in the CV's (R13, #968).
    ///   - languageComesBefore: Whether the name of a language comes before another's in the app's language, for the
    ///     languages the coach asks about (R13, #968).
    ///   - clipboard: The system's clipboard, where the example phrases the person copies go (#1070).
    ///   - support: Makes the Contact support screen the import's sheet is over, as Settings makes its own (#680).
    public func makeShell(
        list: CVListViewModel, firstRun: FirstRunViewModel, copyTitle: @escaping @MainActor (String) -> String,
        fileNamePattern: @escaping @Sendable (ExportLanguage) -> String,
        coachWords: @escaping @Sendable (String, ExportLanguage) -> String,
        languageComesBefore: @escaping @MainActor (ExportLanguage, ExportLanguage) -> Bool,
        clipboard: any TextCopying,
        support: @escaping @MainActor () -> SupportViewModel
    ) -> ShellNavigationModel {
        ShellNavigationModel(makeEditor: { [weak list, weak firstRun] start, shellTold in
            self.makeEditor(start: start, copyTitle: copyTitle, storeChanged: {
                // The shell first, so that the import's review has ended when the list shows the CV
                shellTold()
                Task {
                    await list?.load()
                    await firstRun?.load()
                }
            })
        }, makeExportSheet: { editor in
            self.makeExportSheet(
                for: editor, appLanguage: self.appLanguage, fileNamePattern: fileNamePattern,
                // Each task holds the editor until its change is queued, and takes its place in the editor's line as
                // it starts: tasks made one after the other on the main actor start in that order (SE-0431), so a pick
                // and a language found reach the CV in the order the sheet sent them
                onLanguageChosen: { [weak editor] language in
                    guard let editor else { return }
                    Task { await editor.setDocumentLanguage(language.tag) }
                },
                onLanguageFound: { [weak editor] language in
                    // Kept only if the CV still keeps none once the changes asked for before it have run (#407)
                    guard let editor else { return }
                    Task { await editor.keepFoundLanguage(language.tag) }
                },
                onLookChosen: { [weak editor] look, parts in
                    guard let editor else { return }
                    Task { await editor.changeLook(to: look, parts: parts) }
                }
            )
        }, makePreview: { sheet in
            LivePreviewViewModel(sheet: sheet, clock: self.editorClock, pause: Self.previewPause)
        }, makeReadyLines: { editor in
            ReadyLinesViewModel(editor: editor, offering: self.readyLines,
                                examples: PhraseExamplesViewModel(editor: editor, clipboard: clipboard))
        }, makeCorrections: { editor in
            CorrectionsViewModel(editor: editor, correcting: self.corrections, languages: self.languages,
                                 languageDetector: self.languageDetector)
        }, makeProposedProfile: { editor in
            ProfileProposalViewModel(editor: editor, composing: self.profile)
        }, makeImporter: { self.makeImport(support: support) }, makeCoach: { ready in
            CoachChatViewModel(
                coach: self.coach, language: self.appLanguage,
                languages: CoachLanguage.offered(
                    self.languages, app: self.appLanguage, region: self.region, comesBefore: languageComesBefore),
                makeTrades: self.makeTrades, words: coachWords, ready: ready, clock: self.editorClock,
                pause: self.autosavePause)
        }, reminder: CoachReminderViewModel(coach: coach), files: importFiles, backgroundTime: backgroundTime)
    }

    /// The first run and the ways to start another CV, the import first and, where the device's camera scans, the scan
    /// right after it: the shell shows the import (`showImport()`), with its camera open for the scan (#679). The coach
    /// comes before them (#719).
    public func makeFirstRun() -> FirstRunViewModel {
        FirstRunViewModel(browsing: browsing, editing: editing, offersImport: true, offersScan: scanning.canScan)
    }

    /// The report of what the launch's import of the released app's store left out.
    /// - Parameters:
    ///   - untitled: The view's words for a CV with no title, as the list's (R13).
    ///   - numbered: How the view numbers a title that reads like another's, as the list's (R13).
    public func makeLegacyImportReport(
        untitled: String, numbered: @escaping @MainActor (String, Int) -> String
    ) -> LegacyImportReportViewModel {
        LegacyImportReportViewModel(
            reviewing: legacyImport.review, reminder: legacyImport.reminder, browsing: browsing, untitled: untitled,
            numbered: numbered
        )
    }

    /// The import of a CV the person already has: a text, a pasted PDF, a PDF file or a camera scan.
    /// - Parameter support: Makes the Contact support screen of the sheet that writes about a failed import (#680).
    public func makeImport(support: @escaping @MainActor () -> SupportViewModel) -> ImportViewModel {
        ImportViewModel(importer: importing, files: importFiles, scanning: scanning, makeSupport: support)
    }

    /// An editor, stored by the autosave a pause after the last change (one second, as in version 1).
    /// - Parameters:
    ///   - start: What the editor opens.
    ///   - copyTitle: The title of a copy of a CV with the given title, in the person's words (R13).
    ///   - storeChanged: Called when the store changed (a write the store took, or another save or a deletion the editor
    ///     found), so that the list reads the CVs again.
    public func makeEditor(
        start: EditorStart, copyTitle: @escaping @MainActor (String) -> String, storeChanged: @escaping @MainActor () -> Void
    ) -> EditorViewModel {
        let editor = EditorViewModel(
            start: start, editing: editing, clock: editorClock, pause: autosavePause, copyTitle: copyTitle,
            storeChanged: storeChanged
        )
        made += 1
        editors = editors.filter { $0.editor != nil } + [WeakEditor(editor, number: made)]
        return editor
    }

    /// The look picker of a CV, over the installed designs.
    public func makeLook(for reference: CVReference) -> LookViewModel {
        LookViewModel(reference: reference, editing: editing, options: lookOptions)
    }

    /// The pause of the export sheet after the last change, as in version 1: several quick changes make one export.
    static let exportPause = Duration.milliseconds(250)

    /// How long after the last change of the form the page beside it is made again (#703): longer than the pause
    /// between two words, so that typing a line makes one PDF.
    static let previewPause = Duration.milliseconds(700)

    /// The export sheet of a CV open in an editor, or nil while the editor has not loaded it. Each export reads the CV as
    /// the editor shows it then, so the sheet holds the editor while the sheet lives; the editor never holds the sheet.
    /// - Parameters:
    ///   - appLanguage: The language of the app: the PDF's when the CV keeps no language and its words tell none.
    ///   - fileNamePattern: The pattern of the PDF's title in a language, with "%@" where the name goes (R13).
    ///   - onLanguageChosen: Takes a language chosen in the sheet to the CV.
    ///   - onLanguageFound: Keeps in a CV that keeps no language the one its words were found written in, once; never
    ///     over a language the CV keeps by then (#407).
    ///   - onLookChosen: Takes to the CV the parts of a look chosen in the sheet, over the installed designs (#407).
    public func makeExportSheet(
        for editor: EditorViewModel, appLanguage: ExportLanguage,
        fileNamePattern: @escaping @Sendable (ExportLanguage) -> String,
        onLanguageChosen: @escaping @MainActor (ExportLanguage) -> Void,
        onLanguageFound: @escaping @MainActor (ExportLanguage) -> Void,
        onLookChosen: @escaping @MainActor (EditorLook, Set<LookPart>) -> Void
    ) -> ExportSheetViewModel? {
        guard let loaded = editor.exportSnapshot() else { return nil }
        return ExportSheetViewModel(
            exporter: exporter, files: exportFiles,
            snapshot: { editor.exportSnapshot() ?? loaded },
            offeredLanguages: languages, appLanguage: appLanguage, fileNamePattern: fileNamePattern,
            onLanguageChosen: onLanguageChosen, languageDetector: languageDetector, onLanguageFound: onLanguageFound,
            lookOptions: lookOptions, look: editor.look, onLookChosen: onLookChosen,
            onPDFShared: { [rating] in rating.pdfShared() },
            clock: editorClock, pause: Self.exportPause
        )
    }

    /// Stores every editor that is still alive once, in turn, so that the list reads the store after them. Each editor
    /// stores what it shows at its turn and waits for two writes at most (`saveWhatItShows()`, not the draining
    /// `saveNow()`), so an edit made while those writes run does not hold the list, nor does a `saveNow()` of that editor
    /// that runs meanwhile; an editor made while an earlier one is storing gets a turn as well. An editor already stored
    /// is not visited again, so an edit made after its turn is left to its autosave, whose write reloads the list
    /// (`storeChanged`): going round again while the person types would never end. An editor already released is not waited
    /// for: the shell keeps an editor it lets go alive until its `saveNow()` ended, and that stores every edit.
    ///
    /// The editors already stored are told apart by their numbers, not by the identity of the object: an editor made
    /// after a stored one was freed may take its address, and would then be skipped.
    private func storeEditors() async {
        var stored = Set<Int>()
        while let next = editors.first(where: { $0.editor != nil && !stored.contains($0.number) }),
              let editor = next.editor {
            stored.insert(next.number)
            await editor.saveWhatItShows()
        }
    }
}

private struct WeakEditor {
    weak var editor: EditorViewModel?
    let number: Int

    init(_ editor: EditorViewModel, number: Int) {
        self.editor = editor
        self.number = number
    }
}
