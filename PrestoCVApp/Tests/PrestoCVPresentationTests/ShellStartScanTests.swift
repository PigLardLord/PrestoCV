import Testing
import PrestoCVDomain
@testable import PrestoCVPresentation

/// "Scan a CV" among the ways to start (#679): the shell shows the import, as for "Paste or import a CV", and opens its
/// camera at once, so that a scan saved is read and reviewed as one started from the import screen.
@MainActor
@Suite("A scan chosen among the ways to start")
struct ShellStartScanTests {

    /// The shell on a store, making its import screens on the import's fakes, with a camera that scans.
    @MainActor
    struct World {
        let editing = Editing()
        let imports: ImportWorld
        let shell: ShellNavigationModel

        init(access: CameraAccess = .allowed) {
            imports = ImportWorld(scanning: ScanningFake(access: access))
            shell = editing.shell(imports: imports)
        }
    }

    @Test("the scan shows the import in the detail and opens its camera once the app may use it")
    func scanShowsTheImportWithItsCamera() async throws {
        let world = World()

        #expect(world.shell.start(at: .scan) == .left)

        let importer = try #require(world.shell.importer)
        #expect(world.shell.detail == nil)
        #expect(world.shell.preferredColumn == .detail)
        await waitUntil("the camera") { importer.isScanning }
        #expect(world.imports.scanning.asks == 1, "The app asks once whether it may use the camera")
        #expect(importer.status == .idle)
    }

    @Test("a camera the person did not allow leaves the import on the screen with its problem")
    func cameraNotAllowedLeavesTheImportWithItsProblem() async throws {
        let world = World(access: .denied)

        world.shell.start(at: .scan)

        let importer = try #require(world.shell.importer)
        await waitUntil("the problem") { importer.status == .failed(.cameraDenied) }
        #expect(!importer.isScanning)
        #expect(world.shell.importer === importer)
    }

    @Test("pages saved in that camera are read as a scan, and the draft opens in the editor with its review")
    func savedPagesOpenInTheEditor() async throws {
        let world = World()
        world.shell.start(at: .scan)
        let importer = try #require(world.shell.importer)
        await waitUntil("the camera") { importer.isScanning }

        importer.importScan(ScannedPagesStub(count: 2))
        await waitUntil("the draft") { importer.status == .ready }
        world.shell.importStatusChanged()

        #expect(world.imports.importer.scans.withLock { $0 } == [2], "The pages go to the import as a scan")
        #expect(world.shell.importer == nil)
        #expect(world.shell.editor != nil)
        #expect(world.shell.review != nil)
    }

    @Test("an import already shown stays with its text and opens its camera")
    func importAlreadyShownKeepsItsText() async throws {
        let world = World()
        world.shell.showImport()
        let importer = try #require(world.shell.importer)
        importer.text = "Ada Ferro\nStructural engineer"

        #expect(world.shell.start(at: .scan) == .left)

        #expect(world.shell.importer === importer)
        #expect(importer.text == "Ada Ferro\nStructural engineer")
        await waitUntil("the camera") { importer.isScanning }
    }

    @Test("an editor whose text cannot be stored as it is keeps the person in it: no import and no camera")
    func blockedEditorOpensNoCamera() async throws {
        let world = World()
        let cv = try await world.editing.storedCV()
        world.shell.open(.stored(CVReference(id: cv.id)))
        let editor = try #require(world.shell.editor)
        await editor.load()
        editor.type(\.summary, String(repeating: "a", count: CVLimits.maxTextCharacters + 1))

        #expect(world.shell.start(at: .scan) == .stayed(.textTooLong(.summary)))

        await settle()
        #expect(world.shell.importer == nil)
        #expect(world.shell.editor === editor)
        #expect(world.imports.scanning.asks == 0, "No camera is asked for")
    }

    @Test("the import of a paste or a file opens no camera")
    func importOpensNoCamera() async throws {
        let world = World()

        world.shell.start(at: .importCV)

        let importer = try #require(world.shell.importer)
        await settle()
        #expect(!importer.isScanning)
        #expect(world.imports.scanning.asks == 0)
    }
}
