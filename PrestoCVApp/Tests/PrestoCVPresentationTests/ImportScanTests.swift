import Foundation
import Testing
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// "Scan a CV" (#167): on a device whose camera scans documents, the camera opens once the person allows it, the pages
/// they save go to the import as a scan, and its problems are told in the scan's own words. Cancel in the camera changes
/// nothing.
@MainActor
@Suite("Import of a camera scan")
struct ImportScanTests {

    // MARK: The row and the camera

    @Test("a device whose camera cannot scan offers no scan, and a scan asked for opens nothing and asks nothing")
    func noScanWithoutACamera() async {
        let world = ImportWorld(scanning: ScanningFake(canScan: false))
        let model = world.model()

        model.scan()
        await settle()

        #expect(!model.canScan)
        #expect(!model.isScanning)
        #expect(model.status == .idle && model.source == nil)
        #expect(world.scanning.asks == 0)
    }

    @Test("a device whose camera scans offers the scan, and the camera opens once the person allows it")
    func cameraOpensOnceAllowed() async {
        let world = ImportWorld()
        let model = world.model()
        #expect(model.canScan)

        await world.scanning.gate.close()
        model.scan()
        await waitUntil("the question about the camera") { await world.scanning.gate.waiting == 1 }
        #expect(!model.isScanning, "The camera waits for the person's answer")
        await world.scanning.gate.open()

        await waitUntil("the camera") { model.isScanning }
        #expect(model.status == .idle)
        #expect(world.scanning.asks == 1)
        #expect(world.importer.calls == 0, "Nothing is read before the pages are saved")
    }

    @Test("a second tap while the question about the camera is open, or while the camera is open, asks nothing more")
    func aSecondTapAsksNothingMore() async {
        let world = ImportWorld()
        let model = world.model()
        await world.scanning.gate.close()
        model.scan()
        await waitUntil("the question about the camera") { await world.scanning.gate.waiting == 1 }

        model.scan()
        await settle()
        #expect(world.scanning.asks == 1, "A tap while the question is open asks nothing")

        await world.scanning.gate.open()
        await waitUntil("the camera") { model.isScanning }
        model.scan()
        await settle()
        #expect(world.scanning.asks == 1, "A tap while the camera is open asks nothing")
        #expect(model.isScanning && model.status == .idle)
    }

    @Test("a camera the person does not allow opens nothing and says so, and the text stays")
    func cameraNotAllowed() async {
        let world = ImportWorld(scanning: ScanningFake(access: .denied))
        let model = world.model()
        model.text = "typed before"

        model.scan()
        await waitUntil("the problem") { model.status != .idle }

        #expect(model.status == .failed(.cameraDenied))
        #expect(model.source == .scan)
        #expect(!model.isScanning)
        #expect(model.text == "typed before")
        #expect(!model.clearProblem(), "The camera's problem gives the box no keyboard")
        #expect(model.status == .idle && model.source == nil)
    }

    @Test("Cancel in the camera changes nothing: no read, no problem, the text as it was")
    func cancelChangesNothing() async {
        let world = ImportWorld()
        let model = world.model()
        model.text = "typed before"
        model.scan()
        await waitUntil("the camera") { model.isScanning }

        model.scanEnded()
        await settle()

        #expect(!model.isScanning)
        #expect(model.status == .idle && model.source == nil && model.result == nil)
        #expect(world.importer.calls == 0)
        #expect(model.text == "typed before")
    }

    @Test("a camera that stops says the scan was not saved, and the text stays")
    func cameraThatStops() async {
        let world = ImportWorld()
        let model = world.model()
        model.text = "typed before"
        model.scan()
        await waitUntil("the camera") { model.isScanning }

        model.scanFailed()

        #expect(!model.isScanning)
        #expect(model.status == .failed(.scanFailed))
        #expect(model.source == .scan)
        #expect(world.importer.calls == 0)
        #expect(model.text == "typed before")
    }

    // MARK: The pages saved

    @Test("the pages saved go to the scan import with their count, never to the text or PDF one, and give the draft")
    func pagesGoToTheScanImport() async {
        let world = ImportWorld()
        let model = world.model()
        model.scan()
        await waitUntil("the camera") { model.isScanning }

        model.importScan(ScannedPagesStub(count: 3))
        #expect(!model.isScanning, "The camera closes with the pages")
        await waitUntil("the draft") { model.status == .ready }

        #expect(world.importer.scans.withLock { $0 } == [3])
        #expect(world.importer.texts.withLock { $0 }.isEmpty && world.importer.pdfs.withLock { $0 }.isEmpty)
        #expect(model.source == .scan)
        #expect(model.result?.review.source == .scan)
    }

    @Test("a scan's draft with nothing flagged opens with the scan's notice, and no sheet to open (#682)")
    func scanDraftGivesTheScanNotice() async {
        let world = ImportWorld(answers: [.success(ImportValues.outcome(scanned: true))])
        let model = world.model()
        model.scan()
        await waitUntil("the camera") { model.isScanning }

        model.importScan(ScannedPagesStub(count: 1))
        await waitUntil("the draft") { model.status == .ready }

        let review = model.result.map { ImportReviewViewModel(review: $0.review) }
        #expect(review?.noticeKind == .scanCheckOnly)
        #expect(review?.offersSheet == false)
    }

    @Test("a scan's import shows the reading layer, and its Cancel ends it with nothing to tell")
    func scanImportCanBeCancelled() async {
        let world = ImportWorld()
        let model = world.model()
        model.text = "typed before"

        await world.hold(model) { $0.importScan(ScannedPagesStub(count: 1)) }
        #expect(model.status == .importing && model.source == .scan)
        model.cancel()
        await world.importer.gate.open()
        await settle()

        #expect(model.status == .idle && model.source == nil && model.result == nil)
        #expect(model.text == "typed before")
    }

    @Test("each reason a scan gives no CV is told in the scan's words")
    func scanFailuresHaveTheScanWords() async {
        let pairs: [(ImportFailure, ImportProblem)] = [
            (.noText, .scanEmpty), (.empty, .scanEmpty), (.tooManyPages, .scanTooManyPages), (.unreadable, .scanUnreadable),
            (.tooLarge, .scanTooLarge),
        ]
        for (failure, problem) in pairs {
            let world = ImportWorld(answers: [.failure(failure)])
            let model = world.model()
            model.text = "typed before"

            model.importScan(ScannedPagesStub(count: 1))
            await waitUntil("the problem of \(failure)") { model.status != .importing }

            #expect(model.status == .failed(problem), "\(failure)")
            #expect(model.source == .scan)
            #expect(model.text == "typed before")
        }
    }

    // MARK: Another scan

    @Test("each problem of a scan offers another scan, and no other problem does, nor a camera that may not be used")
    func onlyAScansProblemOffersAnother() {
        let offers: Set<ImportProblem> = [.scanEmpty, .scanTooManyPages, .scanTooLarge, .scanFailed, .scanUnreadable]
        for problem in ImportProblem.allCases {
            #expect(problem.offersAnotherScan == offers.contains(problem), "\(problem)")
        }
    }

    @Test("Scan Again takes the problem away and opens the camera, with the text kept, and its pages give the draft")
    func scanAgainOpensTheCamera() async {
        let read = ImportValues.outcome(scanned: true)
        let world = ImportWorld(answers: [.failure(ImportFailure.noText), .success(read)])
        let model = world.model()
        model.text = "typed before"
        model.importScan(ScannedPagesStub(count: 1))
        await waitUntil("the problem") { model.status == .failed(.scanEmpty) }
        #expect(model.keepsCV, "The scan could go to support")

        model.scanAgain()
        await waitUntil("the camera") { model.isScanning }

        #expect(model.status == .idle && !model.keepsCV, "The problem and the scan it kept have gone")
        #expect(!model.clearProblem(), "The alert's late closing finds nothing to clear")
        #expect(model.text == "typed before")

        model.importScan(ScannedPagesStub(count: 2))
        await waitUntil("the draft") { model.status == .ready }
        #expect(world.importer.scans.withLock { $0 } == [1, 2])
    }

    @Test("Scan Again does nothing for a problem that offers no other scan, or once the screen was let go")
    func scanAgainNeedsAScansProblem() async {
        let world = ImportWorld()
        let model = world.model()
        model.scanAgain()
        model.fileNotOpened()
        model.scanAgain()
        #expect(model.status == .failed(.fileNotRead), "A file's problem stays")

        _ = model.clearProblem()
        model.scanFailed()
        model.discard()
        model.scanAgain()
        await settle()
        #expect(world.scanning.asks == 0 && !model.isScanning)
    }

    // MARK: Nothing starts

    @Test("while an import runs, a scan asked for opens no camera and pages handed over start nothing")
    func nothingStartsWhileAnImportRuns() async {
        let world = ImportWorld()
        let model = world.model()
        model.text = "Ada Ferro"
        await world.hold(model) { $0.importText() }

        model.scan()
        model.importScan(ScannedPagesStub(count: 1))
        await settle()

        #expect(!model.isScanning)
        #expect(world.scanning.asks == 0)
        #expect(world.importer.scans.withLock { $0 }.isEmpty)
        #expect(model.source == .pasted)
        await world.importer.gate.open()
    }

    @Test("once the screen was let go, a scan opens nothing, and an answer or pages that come late start nothing")
    func nothingStartsOnceLetGo() async {
        let world = ImportWorld()
        let model = world.model()
        await world.scanning.gate.close()
        model.scan()
        await waitUntil("the question about the camera") { await world.scanning.gate.waiting == 1 }

        model.discard()
        await world.scanning.gate.open()
        await settle()
        model.scan()
        model.importScan(ScannedPagesStub(count: 1))
        model.scanFailed()
        await settle()

        #expect(!model.isScanning)
        #expect(world.scanning.asks == 1)
        #expect(world.importer.calls == 0)
        #expect(model.status == .idle)
    }

    @Test("a camera the device turns off opens nothing and says so, apart from one the person did not allow")
    func cameraRestricted() async {
        let world = ImportWorld(scanning: ScanningFake(access: .restricted))
        let model = world.model()
        model.text = "typed before"

        model.scan()
        await waitUntil("the problem") { model.status != .idle }

        #expect(model.status == .failed(.cameraRestricted))
        #expect(model.source == .scan)
        #expect(!model.isScanning)
        #expect(model.text == "typed before")
    }

    @Test("only a camera the person did not allow offers to open Settings: a camera the device turns off does not")
    func onlyTheCameraOffersSettings() {
        for problem in ImportProblem.allCases {
            #expect(problem.opensSettings == (problem == .cameraDenied), "\(problem)")
        }
        #expect(!ImportProblem.cameraRestricted.opensSettings)
    }

    @Test("closing the alert of a text's or a PDF's problem goes back to the text; a scan's or the camera's does not")
    func onlyATextOrAPDFGoesBackToTheText() {
        // The words of a scan's problem say to scan again, or to go to Settings: neither is work on the text
        let toText: Set<ImportProblem> = [
            .empty, .tooLarge, .tooManyPages, .encrypted, .unreadable, .noText, .fileNotRead,
        ]
        #expect(![ImportProblem.notLinkedIn, .archiveUnreadable, .archiveTooLarge].contains(where: toText.contains))
        for problem in ImportProblem.allCases {
            #expect(problem.returnsToText == toText.contains(problem), "\(problem)")
        }
    }
}
