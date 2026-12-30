import CVBundledDesigns
import CVBundledHeadings
import CVDesignCatalog
import CVDesignCatalogFileStore
import CVDrafting
import CVDraftingFoundationModels
import CVDraftingSpellChecker
import CVRendering
import CVRenderingPDFKitInspector
import CVRenderingWebKitSupport
import DiagnosticEvents
import DiagnosticEventsFiles
import DiagnosticLogging
import DiagnosticLoggingOSLog
import DiagnosticTrace
import DiagnosticTraceDistribution
import Foundation
import PrestoCVApplication
import PrestoCVApplicationNaturalLanguage
import PrestoCVCoachFiles
import PrestoCVDomain
import PrestoCVExportFiles
import PrestoCVImportFiles
import PrestoCVImporting
import PrestoCVImportingPDFKit
import PrestoCVImportingVision
import PrestoCVLegacyLeftovers
import PrestoCVIntegration
import PrestoCVPersistence
import PrestoCVPresentation
import PrestoCVTipsStoreKit
import PrestoCVWorkflowPorts
import Synchronization
import TradeCVs
import TradeCVsBundled
import WebKit
#if os(iOS)
import CVRenderingIOS
#else
import CVRenderingMacOS
#endif

/// How the app was assembled: ready, or failed with the one code the app shows as one error screen. The designs are not
/// part of it: they are checked once the app is open (#566), and a design that does not pass only keeps a PDF from being
/// made.
public enum CompositionState: Sendable {
    case ready(Composition)
    case failed(CompositionFailure)
}

/// The one place that creates infrastructure (R4, ADR 0008): the paths, the repository, the platform renderer over the
/// content rules compiled once, the design store and the check of the bundled designs, started once and held for as long
/// as the app runs, the import's PDF reader and file port, the reader of a text's language, the coach's bundled forms
/// and session store, the clock, the ids, the log and the trace.
@MainActor
public final class Composition {
    /// Compiles the content rules of every web view. The composition calls it once, so a test counts the calls.
    typealias CompileRules = @MainActor () async throws(SecureWebViewConfiguration.Failure) -> WKContentRuleList
    /// Makes the gate that renders a bundled design before the sync saves it, over the composition's one renderer,
    /// inspector and headings. The composition calls it once, so a test counts the calls.
    typealias MakeGate = @MainActor (any PDFRendering, any PDFLayoutInspecting, Headings) -> any DesignRenderingGate
    /// Gives the editing the list uses from the one the screens share. A launch gives it back as it is; in a Debug build a UI
    /// test's fixture wraps it.
    typealias WrapListEditing = @MainActor (any CVEditing) -> any CVEditing
    /// Gives the store the screens write through from the composition's own. A launch gives it back as it is; in a Debug
    /// build a UI test's fixture wraps it.
    typealias WrapStore = @MainActor (any CVRepository) -> any CVRepository
    /// Gives the import the screens read through from the workflow. A launch gives it back as it is; in a Debug build a UI
    /// test's fixture replaces it.
    typealias WrapImport = @MainActor (any CVImporting) -> any CVImporting
    /// Gives the gate the sync checks the bundled designs through from the composition's own. A launch gives it back as it
    /// is; in a Debug build a UI test's fixture replaces it.
    typealias WrapGate = @MainActor (any DesignRenderingGate) -> any DesignRenderingGate
    /// Makes what removes the files the released app left, over the launch's log. The composition calls it once, after the
    /// log is made, so a test gives a cleaner it can read.
    typealias MakeLegacyLeftovers = @Sendable (any DiagnosticLogger) -> any LegacyLeftoversCleaning
    /// Makes what listens to the store's tip transactions, over the launch's log. The first launch of a process calls it
    /// once, at its start, and starts what it gets; a retry reuses it. A test gives one that touches no store.
    typealias MakeTips = @Sendable (any DiagnosticLogger) -> any TipsListening

    /// The phrase bank as the coach's search and the lines of a CV both read it
    typealias PhraseBank = PhraseBanks & PhraseBankReading
    /// Makes the phrase bank of the coach and of the lines, with the log of the launch
    typealias MakePhraseBanks = @Sendable (any DiagnosticLogger) -> any PhraseBank

    /// What a composition is built from: everything that reaches outside the process comes in here, chosen by `launch`.
    struct Inputs {
        let paths: AppPaths
        let clock: any TimeSource
        let ids: any IDGenerator
        /// The log the entries finally go to
        let log: any DiagnosticLogger
        let gate: TraceLaunchGate
        /// The build and the device, which the trace and the support file name
        let device: DeviceFacts
        /// Where the trace of the launches before this one stands: this launch's trace waits for them
        let settlement: TraceSettlement
        /// The folder of the sample CVs that ship with the app
        let samples: URL
        /// The import's file adapter, one for the process (`importFiles(copyFolders:logger:)`): the windows'
        /// inboxes and the screens hold the files opened in the app through it, so a copy goes only when none of them
        /// holds it. It deletes a copy only when it lies directly in one of the folders where the system puts the copy of a
        /// file opened in the app, and never a file the person chose where it is. The composition gives it its own log.
        let importFiles: ImportFileAdapter
        let compileRules: CompileRules
        /// The designs that ship with the app, synced into the design store at every launch
        let designs: any BundledDesignSource
        let makeGate: MakeGate
        /// Returns when a failed launch should stop waiting for the distribution's answer. A failed launch shows its error
        /// screen even while the distribution has not answered (the store may fetch over the network); the purge of a
        /// closed launch then still follows the answer (ADR 0032). The launch chooses it, so a test fires it at once.
        let settleDeadline: @Sendable () async -> Void
        /// Checks, without making or removing anything, that the launch's paths are safe to use, such as the folder of a UI
        /// test. It runs before the trace chain starts, because a closed launch purges the trace folder: a path it refuses
        /// is never purged through. It fails with a code.
        let check: @MainActor () throws(CompositionFailure) -> Void
        /// What a launch does before the folders are made, such as writing the seed of a UI test. It fails with a code.
        let prepare: @MainActor () throws(CompositionFailure) -> Void
        let wrapListEditing: WrapListEditing
        let wrapStore: WrapStore
        let wrapImport: WrapImport
        /// How long an editor waits after the last change before it stores: the autosave's own pause, but for a UI test.
        let autosavePause: Duration
        /// The time the system grants to end the writes once the app leaves the foreground: the app's platform layer
        /// gives it, since asking for it is the app's own (UIKit on iOS).
        let backgroundTime: any BackgroundTime
        /// Whether this device can write a mail, which Contact support asks: the app's platform layer answers, since asking
        /// is the app's own (MessageUI on iOS, AppKit on a Mac).
        let mail: any MailAvailability
        /// The device's document camera, for "Scan a CV": the app's platform layer gives it (VisionKit and
        /// AVFoundation on iOS), or in a Debug build a UI test's fixture.
        let scanning: any DocumentScanning
        /// The language of the app, which the export sheets offer first when a CV holds none.
        let appLanguage: ExportLanguage
        /// True when a share opens the stand-in of the system's share sheet: only a Debug build's launch argument sets it
        /// (`LaunchFixtures`), for the UI tests.
        let sharesWithStandIn: Bool
        /// The country the device is set to, which says the market of a CV's language (#968)
        let region: String?
        /// What makes the phrase bank the coach searches the trades in (#718)
        let makePhraseBanks: MakePhraseBanks
        /// What turns on the updates of the phrase bank from our site (ADR 0048), whose lines then take the place of
        /// the bundled ones. Nil in the app as it ships (`BankUpdates.shipped`): no request, no folder, no keychain item.
        let bankUpdates: BankUpdates?
        /// The ready lines a UI test's fixture shows in place of the phrase bank's (#720): nil in the app as it ships
        let readyLines: (any ReadyLinesOffering)?
        /// The answers a UI test's fixture composes the proposed profile from (#993): nil in the app as it ships, which
        /// reads those kept beside the CV
        let profile: (any ProfileComposing)?
        /// What corrects the person's own texts and which words a language has (#993): the on-device model and the
        /// system's spelling checker, or in a Debug build a UI test's fixture
        let corrector: any TextCorrecting
        let dictionary: any KnownWords
        /// The store of the released app, whose CVs the launch moves into the new store before any screen reads it
        let legacyStore: any LegacyStore
        /// What removes the files of the released app that hold nothing the person wrote, once its import has gone through
        let legacyLeftovers: MakeLegacyLeftovers
        /// What listens to the store's tip transactions from the launch on
        let makeTips: MakeTips
        /// What the Settings sheet shows about the app, read from its bundle
        let settings: SettingsFactory.Facts
    }

    let paths: AppPaths
    let repository: FileCVRepository
    /// The platform renderer over the rules compiled for this composition: the one every export and the gate render with
    let renderer: any PDFRendering
    let inspector: any PDFLayoutInspecting
    let headings: HeadingsCatalog
    /// The designs a PDF can be made with, checked in the background from the launch: held for as long as the app runs,
    /// since releasing them stops the check
    let designs: CheckedDesigns
    let samples: any SampleCVSource
    let clock: any TimeSource
    let ids: any IDGenerator
    /// The log of the app: its entries reach the open run of a trace as well
    let logger: any DiagnosticLogger
    let tracer: any DiagnosticTracer
    let traceAccess: TraceAccess
    /// Makes the view models of the screens over this composition's repository, clock and ids.
    public let screens: ScreenFactory
    /// Makes the view models of the Settings sheet and its Licences screen.
    public let settings: SettingsFactory
    /// True when a share should open the stand-in of the system's share sheet, which a UI test can read and answer. It is
    /// true only in a Debug build launched with `-PrestoCVNextShareStandIn`; a Release build has no code that sets it.
    public let sharesWithStandIn: Bool
    /// What the import of the released app's store did at this launch, before any screen read the store
    public let legacyImport: LegacyImportOutcome
    #if DEBUG
    /// True when a mail to support opens a stand-in of the system's composer, which a UI test can read and answer: only in
    /// a Debug build launched with `-PrestoCVNextMail standIn`. A Release build has no such member.
    public private(set) var mailsWithStandIn = false
    /// The file of the bundle a window is handed each time it becomes active, as if another app opened it there; nil
    /// unless a Debug build was launched with `-PrestoCVNextOpenedFile`. A Release build has no such member.
    public private(set) var openedFile: OpenedFileFixture?
    /// The text the app puts on the clipboard as its own copy once its shell shows; nil unless a Debug build was
    /// launched with `-PrestoCVNextPasteboard`. A Release build has no such member.
    public private(set) var pasteboardFixture: PasteboardFixture?
    /// The stored CV the shell opens once it shows; nil unless a Debug build was launched with
    /// `-PrestoCVNextStartInCV`. A Release build has no such member.
    public private(set) var startingCVFixture: StartingCVFixture?
    /// The pages a stand-in of the camera hands over in place of the device's camera; nil unless a Debug build was launched
    /// with `-PrestoCVNextScanPages`. A Release build has no such member.
    public private(set) var scanFixture: ScanFixture?
    /// The ZIP a stand-in of the picker of LinkedIn's archive hands over in place of the system's picker of files; nil
    /// unless a Debug build was launched with `-PrestoCVNextArchive`. A Release build has no such member.
    public private(set) var archiveFixture: ArchiveFixture?
    #endif
    /// What listens to the store's tip transactions: started once at launch, and held for as long as the app runs
    let tips: any TipsListening
    /// The trades' forms the coach reads: those that ship in the app's bundle. No network reaches the coach (#874).
    let coachForms: BundledCoachForms
    /// The coach's session closed halfway and its records of the CVs it made, in its own folder on this device, over the
    /// bundled forms (#874, #720)
    let coachSessions: CoachSessionFiles
    /// The launch's removal of the coach's records whose CV is gone (#720)
    let recordsCleanUp: Task<Void, Never>
    /// Erases everything the app keeps about the person: the CVs with every copy, the released app's files, and the
    /// coach's session closed halfway (R12)
    let eraseEverything: EraseEverything
    /// The phrase bank with its updates on; nil in an app without them
    let updatedBank: UpdatedBank?

    /// What `assemble` made before the composition: the rendering, and the designs with what the export offers.
    private struct Parts {
        let renderer: any PDFRendering
        let inspector: any PDFLayoutInspecting
        let headings: HeadingsCatalog
        let designs: CheckedDesigns
        let exporter: any CVExporting
        let lookOptions: any LookOptionsProviding
        let languages: [ExportLanguage]
        let exportFiles: ExportFileAdapter
    }

    private init(
        inputs: Inputs, repository: FileCVRepository, legacyImport: LegacyImportAtLaunch, parts: Parts, tips: any TipsListening,
        trace: TraceChain, record: any EventStoring, supportFiles: ExportFileAdapter
    ) {
        paths = inputs.paths
        self.tips = tips
        self.repository = repository
        self.legacyImport = legacyImport.outcome
        renderer = parts.renderer
        inspector = parts.inspector
        headings = parts.headings
        designs = parts.designs
        samples = DirectorySampleCVSource(directory: inputs.samples)
        clock = inputs.clock
        ids = inputs.ids
        logger = trace.logger
        tracer = trace.tracer
        traceAccess = trace.access
        sharesWithStandIn = inputs.sharesWithStandIn
        coachForms = BundledCoachForms(forms: BundledTradeForms(), logger: trace.logger)
        // The languages the coach offers among those the person speaks: the ones the app supports, its own first
        let spoken = ([inputs.appLanguage] + parts.languages).map(\.tag)
        coachSessions = CoachSessionFiles(
            folder: inputs.paths.coach, forms: coachForms, languages: spoken, logger: trace.logger, clock: inputs.clock
        )
        let updatedBank = inputs.bankUpdates.map {
            UpdatedBank(
                $0, folder: inputs.paths.phraseBank, clock: inputs.clock, build: inputs.device.build,
                logger: trace.logger)
        }
        self.updatedBank = updatedBank
        var erased: [any ErasableStore] = [coachSessions]
        if let updatedBank { erased.append(updatedBank.updates) }
        eraseEverything = EraseEverything(maintenance: repository, legacy: inputs.legacyStore, others: erased)
        // One or the other, never both: with the updates on, a bundled file is read only while the signed list names it
        let banks: any PhraseBank = updatedBank?.banks ?? inputs.makePhraseBanks(trace.logger)
        settings = SettingsFactory(
            facts: inputs.settings, trace: trace.access, tips: tips,
            support: RecordSupportFile(record: record, device: inputs.device, clock: inputs.clock, copies: supportFiles),
            mail: inputs.mail
        )
        let stored = RecordedCVs(inputs.wrapStore(repository), maintenance: repository, records: coachSessions)
        // Off the launch's way: nothing on screen waits for it
        recordsCleanUp = Task { await stored.removeOrphanedRecords() }
        let importer = ImportCV(
            pdfReader: PDFKitTextExtractor(logger: trace.logger),
            textRecognizer: VisionTextRecognizer(languages: CVLanguage.allCases, logger: trace.logger), limits: .standard,
            archiveLimits: .standard, logger: trace.logger, clock: ContinuousClock(), tracer: trace.tracer
        )
        let importFiles = inputs.importFiles.logging(to: trace.logger)
        let version = inputs.device.appVersion
        var ratings: any RatingRecordKeeping = RatingRecordFile(file: inputs.paths.ratingRecord)
        #if DEBUG
        // A share through the stand-in is a UI test's: the system's rating window would cover what it looks at
        if inputs.sharesWithStandIn { ratings = AlreadyAsked(version: version) }
        #endif
        let rating = RatingViewModel(
            records: ratings, version: version, clock: ContinuousClock(), pause: Self.pauseBeforeAsking
        )
        screens = ScreenFactory(
            repository: stored, records: stored, samples: samples, ids: inputs.ids, clock: inputs.clock,
            editorClock: ContinuousClock(), importer: importer, importFiles: importFiles, scanning: inputs.scanning,
            exportFiles: parts.exportFiles,
            exporter: parts.exporter, lookOptions: parts.lookOptions, languages: parts.languages,
            languageDetector: DetectedCVLanguage(DetectDocumentLanguage(reader: NaturalLanguageTextReader())),
            coach: Self.coach(
                inputs, sessions: coachSessions, repository: repository, languages: spoken, bank: updatedBank?.updates),
            makeTrades: { [region = inputs.region] language in
                FindTrade(banks: banks, market: .closest(language: language.tag, region: region))
            },
            region: inputs.region,
            // The lines of a trade are the ones of the bank its search reads
            readyLines: inputs.readyLines ?? ReadyLinesWorkflow(
                bank: banks, records: coachSessions, kinds: .standard, offered: Self.isCoachOffered(inputs)),
            corrections: Self.corrections(inputs, logger: trace.logger),
            profile: inputs.profile ?? ComposedProfileWorkflow(
                records: coachSessions, texts: BundledProfileTexts(logger: trace.logger),
                offered: Self.isCoachOffered(inputs)),
            wrapListEditing: inputs.wrapListEditing, wrapImport: inputs.wrapImport, autosavePause: inputs.autosavePause,
            backgroundTime: inputs.backgroundTime, appLanguage: inputs.appLanguage, legacyImport: legacyImport,
            rating: rating, logger: trace.logger
        )
    }

    /// The coach's interview (#719), offered only where the diagnostics may record too: in a Debug build, and in a
    /// verified TestFlight install (ADR 0032). An App Store install, and one whose store gives no answer, never shows it.
    private static func coach(
        _ inputs: Inputs, sessions: CoachSessionFiles, repository: any CVRepository, languages: [String],
        bank: (any PhraseBankRefreshing)?
    ) -> CoachInterview {
        CoachInterview(
            sessions: sessions, records: sessions, repository: repository, ids: inputs.ids, clock: inputs.clock,
            languages: languages, region: inputs.region, bank: bank, offered: isCoachOffered(inputs)
        )
    }

    /// Where the coach is: what comes with it, such as the corrections, asks the same.
    private static func isCoachOffered(_ inputs: Inputs) -> @Sendable () async -> Bool {
        let gate = inputs.gate
        return {
            await gate.answered()
            return gate.gate.isOpen
        }
    }

    /// The corrections of the person's own texts (#993), only where the coach is until they are heard on a real iPhone.
    /// Without the model they propose nothing: the spelling checker only says which words exist. A CV that names no
    /// language has none.
    private static func corrections(_ inputs: Inputs, logger: any DiagnosticLogger) -> OwnTextCorrectionWorkflow {
        OwnTextCorrectionWorkflow(
            correct: CorrectOwnWords(
                corrector: inputs.corrector, dictionary: inputs.dictionary, limit: longestCorrection,
                clock: ContinuousClock(), logger: logger),
            market: nil, offered: isCoachOffered(inputs)
        )
    }

    /// How long the model may take for one text before the person's stays as it is.
    private static let longestCorrection: Duration = .seconds(20)

    /// How long after a PDF is saved or sent a rating is asked for: the share sheet has closed by then.
    private static let pauseBeforeAsking = Duration.seconds(1)

    /// How many prints the renderer is given at once: macOS's renderer refuses a third print (its limit is internal to
    /// CVRenderingMacOS), and iOS's sets none, so both platforms keep to two.
    private static let printsAtOnce = 2

    /// The renderer of this platform, over the rules compiled for this composition.
    private static func renderer(rules: WKContentRuleList) -> any PDFRendering {
        #if os(iOS)
        IOSPDFRenderer(rules: rules)
        #else
        MacPDFRenderer(rules: rules)
        #endif
    }

    /// Assembles the app, or fails with one code. The paths are checked first: paths that fail their check fail the launch
    /// before anything is made, and the trace chain never starts, so nothing is purged through them. Then the trace chain
    /// starts, so that its answer and the purge of a closed launch (ADR 0032) do not depend on the rest. When the assembly
    /// fails after that, `make` waits for the purge only until `settleDeadline`: the error screen must not wait for a
    /// distribution that has not answered. The purge is not brought forward, it follows the answer on the trace chain's own
    /// task, as it does on a launch that succeeds. A launch after a failure puts its trace behind the earlier launch's
    /// (`TraceSettlement`): it records nothing until the earlier purge has ended, so a retry never loses what it wrote.
    static func make(_ inputs: Inputs) async -> CompositionState {
        // First of all, so that the store's transactions are finished whatever the rest of the launch does: the settlement
        // holds the listener, because a failed launch leaves no composition to hold it. No trace exists yet, so the
        // listener's entries go to the unified log only until a launch has made its trace (`TraceSettlement.tipsLogger`).
        let tips = inputs.settlement.tipsListener(make: { inputs.makeTips(inputs.settlement.tipsLogger(fallback: inputs.log)) })
        do {
            try inputs.check()
        } catch {
            return .failed(error)
        }
        // The record of the support file keeps the entries of notice and above (ADR 0043); its own failures go to the
        // unified log only, so that a failure of the record never enters it.
        let record = inputs.settlement.supportRecord { EventFileStore(file: inputs.paths.record, logger: inputs.log) }
        let clock = inputs.clock
        let log = FanOutLogger([
            inputs.log, MinimumLevelLogger(minimum: .notice, next: StoringLogger(store: record, now: { clock.now() })),
        ])
        let trace = TraceChain(
            directory: inputs.paths.trace, shareDirectory: inputs.paths.traceShare, gate: inputs.gate,
            device: inputs.device, log: log, after: inputs.settlement.previous()
        )
        inputs.settlement.record(trace.startup, logger: trace.logger)
        let state = await assemble(inputs, tips: tips, trace: trace, record: record)
        if case .failed = state { await first(of: { await trace.settle() }, or: inputs.settleDeadline) }
        return state
    }

    /// Returns when either operation has finished. The one that finishes later is left to end on its own: waiting for a
    /// task's value cannot be cancelled, so a task group would still wait for it.
    private static func first(of work: @escaping @Sendable () async -> Void, or deadline: @escaping @Sendable () async -> Void) async {
        await withCheckedContinuation { (waiting: CheckedContinuation<Void, Never>) in
            let once = Once(waiting)
            Task { await work(); once.resume() }
            Task { await deadline(); once.resume() }
        }
    }

    private static func assemble(
        _ inputs: Inputs, tips: any TipsListening, trace: TraceChain, record: any EventStoring
    ) async -> CompositionState {
        // The copies of the support file are share files too: made like the export's, they remove what an earlier launch
        // left. First of all, before any step that can fail, so that a launch that fails still leaves no copy behind
        let supportFiles = await exportFiles(root: inputs.paths.supportShare, logger: trace.logger)
        do {
            try inputs.prepare()
        } catch {
            return .failed(error)
        }
        do {
            try await inputs.paths.create()
        } catch {
            return .failed(CompositionFailure(error))
        }
        let repository = FileCVRepository(directory: inputs.paths.store, clock: inputs.clock, logger: trace.logger)
        let importer = ImportLegacyStore(source: inputs.legacyStore, target: repository)
        let outcome = await importLegacy(with: importer)
        await cleanLeftovers(after: outcome, with: inputs.legacyLeftovers(trace.logger))
        let legacyImport = LegacyImportAtLaunch(
            outcome: outcome, review: LegacyImportReview(outcome: outcome, importer: importer),
            reminder: LegacyReportMarker(file: inputs.paths.legacyReportOff)
        )
        let rules: WKContentRuleList
        do {
            rules = try await inputs.compileRules()
        } catch {
            return .failed(CompositionFailure(error))
        }
        let parts: Parts
        do {
            parts = try await rendering(inputs, rules: rules, logger: trace.logger)
        } catch {
            return .failed(error)
        }
        parts.designs.start()
        return .ready(Composition(
            inputs: inputs, repository: repository, legacyImport: legacyImport, parts: parts, tips: tips, trace: trace,
            record: record, supportFiles: supportFiles
        ))
    }

    /// Moves the CVs of the released app's store into the new store before any screen reads it, so the first-run decision
    /// sees them. A run that fails does not stop the launch: the legacy files stay, and the next launch runs again.
    private static func importLegacy(with importer: ImportLegacyStore) async -> LegacyImportOutcome {
        do throws(RepositoryError) {
            return .ran(try await importer.run())
        } catch {
            return .failed(error)
        }
    }

    /// Removes what the released app left that holds nothing the person wrote, after an import that ran with nothing left
    /// out: no file failed, and the store was not erased. After a failed import, or one with a failure, nothing is removed,
    /// and the next launch decides again. The removals run off the main actor (R19), and nothing reads them: the launch goes
    /// on when they end.
    static func cleanLeftovers(after outcome: LegacyImportOutcome, with cleaner: any LegacyLeftoversCleaning) async {
        guard case .ran(let report) = outcome, report.failures.isEmpty, !report.storeErased else { return }
        await cleaner.clean()
    }

    /// Makes the one renderer, inspector and headings, the design store, the check of the bundled designs through a gate
    /// over them (`DesignBootstrap`, run by `CheckedDesigns` once `assemble` starts it), the exporter and the look options
    /// over the checked designs, and reads the languages a PDF can be written in. The headings are read before anything
    /// renders; the designs are not waited for. The export and the check print through one `ExportFirst`, within the prints
    /// the renderer runs at once, so a print of the check never holds back an export nor takes the place it needs.
    private static func rendering(
        _ inputs: Inputs, rules: WKContentRuleList, logger: any DiagnosticLogger
    ) async throws(CompositionFailure) -> Parts {
        let renderer = renderer(rules: rules)
        let inspector = PDFKitInspector()
        let headings = HeadingsCatalog(source: BundleHeadingTableSource())
        let (gateHeadings, languages) = try await read(headings, gate: GateFixture.document.language)
        let store = FileDesignStore(directory: inputs.paths.designs, validator: DesignPackageValidator(), lockWait: .standard)
        let turns = ExportFirst(prints: printsAtOnce)
        let designs = CheckedDesigns(
            checking: DesignBootstrap(
                store: store, source: inputs.designs, gate: inputs.makeGate(turns.checking(renderer), inspector, gateHeadings),
                logger: logger, clock: ContinuousClock()
            ),
            defaultDesign: DesignBootstrap.defaultDesign
        )
        return Parts(
            renderer: renderer,
            inspector: inspector,
            headings: headings,
            designs: designs,
            exporter: LoggedExporter(
                DesignResolvingExporter(
                    store: store, designs: designs, renderer: turns.exporting(renderer), inspector: inspector, headings: headings,
                    policy: .standard
                ),
                logger: logger, clock: ContinuousClock()
            ),
            lookOptions: CatalogLookOptions(designs: designs),
            languages: languages.compactMap(ExportLanguage.init),
            exportFiles: await exportFiles(root: inputs.paths.exportShare, logger: logger)
        )
    }

    /// The headings the gate renders with, in `language`, and the languages a PDF can be written in. Reading and decoding
    /// the tables waits for the file system, so it runs off the main actor (R19) while the app shows that it is loading.
    @concurrent nonisolated static func read(
        _ headings: HeadingsCatalog, gate language: String
    ) async throws(CompositionFailure) -> (gate: Headings, languages: [String]) {
        do throws(HeadingsCatalog.Failure) {
            return (try headings.headings(for: language), try headings.supportedLanguages())
        } catch {
            throw CompositionFailure(error)
        }
    }

    /// The export's file adapter. Making it removes the PDFs an earlier launch left to share, which waits for the file
    /// system, so it is made off the main actor (R19).
    @concurrent private nonisolated static func exportFiles(root: URL, logger: any DiagnosticLogger) async -> ExportFileAdapter {
        ExportFileAdapter(root: root, logger: logger)
    }

    /// Assembles the app for this launch. A Debug build reads the fixtures its launch arguments ask for; a Release build
    /// has no code that does (`ReleaseHygieneTests`).
    /// - Parameters:
    ///   - backgroundTime: The time the system grants to end the writes once the app leaves the foreground, which the app's
    ///     platform layer asks for.
    ///   - mail: Whether this device can write a mail, which the app's platform layer answers.
    ///   - scanning: The device's document camera, which the app's platform layer knows.
    public static func launch(
        arguments: [String], settlement: TraceSettlement, backgroundTime: any BackgroundTime, mail: any MailAvailability,
        scanning: any DocumentScanning
    ) async -> CompositionState {
        let device = AppPaths.onDevice()
        let paths: AppPaths
        let gate: TraceLaunchGate
        let check: @MainActor () throws(CompositionFailure) -> Void
        let prepare: @MainActor () throws(CompositionFailure) -> Void
        let wrapListEditing: WrapListEditing
        let sharesWithStandIn: Bool
        let wrapStore: WrapStore
        let wrapImport: WrapImport
        let wrapGate: WrapGate
        let autosavePause: Duration
        let makeTips: MakeTips
        let mailAvailability: any MailAvailability
        let camera: any DocumentScanning
        let makePhraseBanks: MakePhraseBanks
        let bankUpdates: BankUpdates?
        let readyLines: (any ReadyLinesOffering)?
        let profile: (any ProfileComposing)?
        let corrector: any TextCorrecting
        let dictionary: any KnownWords
        let resources = Bundle.main.resourceURL ?? Bundle.main.bundleURL
        let bundled = resources.appendingPathComponent("Samples", isDirectory: true)
        let samples: URL
        let legacy: URL
        let leftovers: LegacyLeftoverPaths
        #if DEBUG
        // A fixture that cannot be read, or a fixture folder that fails its check, fails the launch inside `make` before
        // the trace chain starts: nothing is made, and nothing is purged.
        let fixtures: LaunchFixtures
        let rejected: CompositionFailure?
        do {
            fixtures = try LaunchFixtures.parse(arguments)
            rejected = nil
        } catch {
            fixtures = LaunchFixtures()
            rejected = CompositionFailure(error)
        }
        paths = fixtures.paths(device: device, fresh: UUID())
        gate = fixtures.distribution.map { .asking(GivenDistribution(given: $0)) } ?? .debug
        samples = fixtures.samples(bundled: bundled, paths: paths)
        legacy = fixtures.legacyStore(device: AppPaths.legacyStoreOnDevice(), paths: paths)
        leftovers = fixtures.legacyLeftovers(device: AppPaths.legacyLeftoversOnDevice(), paths: paths)
        check = { () throws(CompositionFailure) in
            if let rejected { throw rejected }
            do throws(LaunchFixtures.Failure) {
                try fixtures.check(paths)
            } catch {
                throw CompositionFailure(error)
            }
        }
        prepare = { () throws(CompositionFailure) in
            do throws(LaunchFixtures.Failure) {
                try fixtures.prepare(paths)
            } catch {
                throw CompositionFailure(error)
            }
        }
        wrapListEditing = { fixtures.listEditing($0) }
        sharesWithStandIn = fixtures.sharesWithStandIn
        wrapStore = { fixtures.store($0) }
        wrapImport = { fixtures.importing($0) }
        wrapGate = { fixtures.designGate($0) }
        autosavePause = fixtures.autosavePause(Autosave<CV>.pause)
        camera = fixtures.scanning(scanning)
        makePhraseBanks = { fixtures.phraseBanks(bundledPhraseBanks(logger: $0)) }
        // An invented bank stands for the lines, so nothing may take its place
        bankUpdates = fixtures.trades == nil ? BankUpdates.shipped : nil
        readyLines = fixtures.readyLinesOffering()
        profile = fixtures.profileComposing()
        corrector = fixtures.corrector(FoundationModelsCorrector())
        dictionary = fixtures.dictionary(SystemSpellChecker())
        makeTips = { logger in
            guard let given = fixtures.tips else { return StoreKitTips(logger: logger) }
            return GivenTips(given: given)
        }
        mailAvailability = fixtures.mail.map { GivenMail(answer: $0) } ?? mail
        // Before `make` starts the trace chain, whose closed gate purges the folder. A folder that fails its check is
        // left alone here, and `make` fails the launch through `check`.
        if rejected == nil, fixtures.passesCheck(paths) {
            await fixtures.seedTrace(into: paths)
        }
        #else
        paths = device
        gate = .asking(AppTransactionDistribution())
        samples = bundled
        legacy = AppPaths.legacyStoreOnDevice()
        leftovers = AppPaths.legacyLeftoversOnDevice()
        check = {}
        prepare = {}
        wrapListEditing = { $0 }
        sharesWithStandIn = false
        wrapStore = { $0 }
        wrapImport = { $0 }
        wrapGate = { $0 }
        autosavePause = Autosave<CV>.pause
        camera = scanning
        makePhraseBanks = { bundledPhraseBanks(logger: $0) }
        bankUpdates = BankUpdates.shipped
        readyLines = nil
        profile = nil
        corrector = FoundationModelsCorrector()
        dictionary = SystemSpellChecker()
        makeTips = { StoreKitTips(logger: $0) }
        mailAvailability = mail
        #endif
        let appLanguage = ExportLanguage.preferred(Bundle.main.preferredLocalizations)
        let state = await make(Inputs(
            paths: paths,
            clock: SystemTimeSource(),
            ids: UUIDGenerator(),
            log: OSLogDiagnosticLogger(subsystem: "com.PigLardLord.prestocv"),
            gate: gate,
            device: .current,
            settlement: settlement,
            samples: samples,
            importFiles: deviceImportFiles,
            compileRules: { () async throws(SecureWebViewConfiguration.Failure) -> WKContentRuleList in
                try await SecureWebViewConfiguration.compileRules()
            },
            designs: BundleDesignSource(),
            makeGate: { renderer, inspector, headings in
                wrapGate(
                    FixtureRenderingGate(renderer: renderer, inspector: inspector, fixture: GateFixture.document, headings: headings)
                )
            },
            settleDeadline: {
                do {
                    try await Task.sleep(for: .seconds(2))
                } catch {
                    // Cancelled: the wait ends at once, as when the time is up
                    return
                }
            },
            check: check,
            prepare: prepare,
            wrapListEditing: wrapListEditing,
            wrapStore: wrapStore,
            wrapImport: wrapImport,
            autosavePause: autosavePause,
            backgroundTime: backgroundTime,
            mail: mailAvailability,
            scanning: camera,
            appLanguage: appLanguage,
            sharesWithStandIn: sharesWithStandIn,
            region: Locale.current.region?.identifier,
            makePhraseBanks: makePhraseBanks,
            bankUpdates: bankUpdates,
            readyLines: readyLines,
            profile: profile,
            corrector: corrector,
            dictionary: dictionary,
            legacyStore: DirectoryLegacyStore(directory: legacy, clock: SystemTimeSource()),
            legacyLeftovers: { LegacyLeftoversAdapter(paths: leftovers, logger: $0) },
            makeTips: makeTips,
            settings: bundledSettings()
        ))
        #if DEBUG
        if case .ready(let composition) = state {
            composition.openedFile = fixtures.openedFileFixture(in: resources)
            composition.pasteboardFixture = fixtures.pasteboardFixture()
            composition.startingCVFixture = fixtures.startingCVFixture()
            composition.mailsWithStandIn = fixtures.mail == .standIn
            composition.scanFixture = fixtures.scanFixture(in: resources)
            composition.archiveFixture = fixtures.archiveFixture(in: resources)
        }
        // A launch with the invented runs returns once its trace has settled, so that a UI test that sees the first screen
        // knows what the gate did with them: a closed gate has purged them. The fixture's distribution answers at once.
        if fixtures.storesTraceRuns { await settlement.previous()?.value }
        #endif
        return state
    }

    /// The run marker of this launch (#674): its file under the app's folder, its failures to the unified log only, so that
    /// a failure of the marker never enters the support record. A Debug build launched with a fixture folder keeps the
    /// marker in that folder, as it does the record, so that a launch of a test never reads the marker of another.
    /// - Parameter arguments: The launch arguments, which only a Debug build reads.
    public static func makeRunMarker(arguments: [String]) -> RunMarkerKeeper {
        let paths: AppPaths
        #if DEBUG
        let device = AppPaths.onDevice()
        do {
            paths = try LaunchFixtures.parse(arguments).paths(device: device, fresh: UUID())
        } catch {
            // The launch fails on the same arguments: its marker has a folder of its own, nothing of the device's
            let folder = device.temporary.appendingPathComponent("PrestoCVNextFixture-\(UUID())", isDirectory: true)
            paths = AppPaths(root: folder, temporary: device.temporary)
        }
        #else
        paths = AppPaths.onDevice()
        #endif
        return RunMarkerKeeper(file: paths.runMarker, logger: OSLogDiagnosticLogger(subsystem: "com.PigLardLord.prestocv"))
    }

    /// The inbox of a window's files opened from another app. It holds a file waiting for the window's shell through the
    /// process's import file adapter, and lets go, as the import does, a file that never reaches the shell. The adapter's
    /// log here is the system's log only: a window can be handed a file before any composition, and its trace, exists.
    public static func makeOpenedFileInbox() -> OpenedFileInbox {
        OpenedFileInbox(files: deviceImportFiles)
    }

    /// The import's file adapter over the device's file system, deleting copies only in `copyFolders`, and only those
    /// this run received. Made once for the process.
    nonisolated static func importFiles(copyFolders: [URL], logger: any DiagnosticLogger) -> ImportFileAdapter {
        ImportFileAdapter(
            files: SystemImportFiles(), copyFolders: copyFolders,
            maximumBytes: ImportLimits.standard.maximumPDFBytes,
            maximumArchiveBytes: ArchiveLimits.standard.maximumArchiveBytes, logger: logger
        )
    }

    /// The phrase bank of the coach's search as the app ships it: the files of its own bundle.
    nonisolated static func bundledPhraseBanks(logger: any DiagnosticLogger) -> any PhraseBank {
        BundledCoachBanks(banks: BundledPhraseBanks(), logger: logger)
    }

    /// The process's import file adapter, made at its first use: the first window's inbox, before any file is handed to
    /// the app.
    private nonisolated static let deviceImportFiles = importFiles(
        copyFolders: AppPaths.importCopiesOnDevice(),
        logger: OSLogDiagnosticLogger(subsystem: "com.PigLardLord.prestocv")
    )

    /// What the Settings sheet shows about this build: its name, version and build from the bundle, the fixed addresses of
    /// the site, and the notices file the bundle holds.
    private static func bundledSettings() -> SettingsFactory.Facts {
        let info = Bundle.main.infoDictionary ?? [:]
        let notices = (Bundle.main.resourceURL ?? Bundle.main.bundleURL).appendingPathComponent("Licences.json")
        return SettingsFactory.Facts(
            supportAddress: "support@prestocv.app",
            privacyPolicy: URL(string: "https://prestocv.app/privacy.html"),
            sourceCode: URL(string: "https://prestocv.app/source.html"),
            version: info["CFBundleShortVersionString"] as? String ?? "",
            build: info["CFBundleVersion"] as? String ?? "",
            appName: info["CFBundleDisplayName"] as? String ?? "PrestoCV",
            notices: { try await readNotices(at: notices) }
        )
    }

    /// The bytes of the notices file, read off the main actor (R19): the Settings sheet waits for them.
    @concurrent private nonisolated static func readNotices(at url: URL) async throws -> Data {
        try Data(contentsOf: url)
    }
}

/// Resumes a continuation the first time it is asked to, and never again.
private final class Once: Sendable {
    private let waiting: Mutex<CheckedContinuation<Void, Never>?>

    init(_ continuation: CheckedContinuation<Void, Never>) {
        waiting = Mutex(continuation)
    }

    func resume() {
        waiting.withLock { continuation in
            continuation?.resume()
            continuation = nil
        }
    }
}
