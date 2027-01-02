import DiagnosticLogging
import Observation
import PrestoCVCoreTestSupport
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Testing
@testable import PrestoCVComposition

/// "Scan a CV" among the ways to start (#679): the factory offers it right after the import where the device's camera
/// scans, through the same port as the import that reads the scan, and nowhere else.
@MainActor
@Suite("The scan among the ways to start")
struct FirstRunScanTests {

    private static func factory(scanning: any DocumentScanning) -> ScreenFactory {
        ScreenFactory(
            repository: InMemoryCVRepository(),
            records: NoRecords(), samples: InMemorySampleCVSource([]), ids: SequentialIDGenerator(),
            clock: SteppingClock(), editorClock: ManualClock(), importer: NoImporter(), importFiles: NoImportFiles(),
            scanning: scanning, exportFiles: NoExportFiles(), exporter: NoExporter(), lookOptions: FixedLookOptions(),
            languages: [], languageDetector: NoDetectedLanguage(), coach: NoCoach(), makeTrades: { _ in NoTrades() },
            region: nil, readyLines: NoReadyLinesOffered(), corrections: NoCorrections(),
            profile: NoProfile(),
            wrapListEditing: { $0 }, wrapImport: { $0 },
            autosavePause: .seconds(1), backgroundTime: NoBackgroundTime(), appLanguage: .preferred(["en"]),
            legacyImport: .nothing, rating: unasked(), logger: SilentLogger()
        )
    }

    @Test("Where the camera scans, the scan comes right after the import, and the shell opens the import's camera for it",
          .timeLimit(.minutes(1)))
    func scanFollowsTheImportWhereTheCameraScans() async throws {
        let factory = Self.factory(scanning: GivenScanning(access: .allowed))
        let firstRun = factory.makeFirstRun()
        await firstRun.load()

        #expect(firstRun.entries == [.coach, .importCV, .scan, .blank])

        let shell = factory.makeShell(
            list: factory.makeCVList(untitled: "Untitled", barUntitled: "Untitled", barNewCV: "New", numbered: { "\($0) \($1)" }),
            firstRun: firstRun, copyTitle: { $0 }, fileNamePattern: { _ in "CV %@" },
            coachWords: { key, _ in key }, languageComesBefore: { $0.tag < $1.tag },
            clipboard: NoClipboard(), support: supportStub
        )
        #expect(shell.start(at: firstRun.start(.scan)) == .left)
        let importer = try #require(shell.importer)
        #expect(importer.canScan)
        for await scanning in Observations({ importer.isScanning }) where scanning { break }
        #expect(importer.isScanning)
    }

    @Test("Where no camera scans, as on a Mac and on the simulator, the ways to start offer no scan")
    func noScanWithoutACamera() async {
        let firstRun = Self.factory(scanning: NoScanning()).makeFirstRun()
        await firstRun.load()

        #expect(firstRun.entries == [.coach, .importCV, .blank])
    }
}
