import Foundation
import Testing
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// "Contact Support" from a failed import (#680): which problems offer it, which keep the CV for the person to attach, how
/// long it is kept, and what the mail carries.
@MainActor
@Suite("Import: contact support")
struct ImportSupportTests {

    // MARK: Which problems offer it

    @Test("each problem offers Contact Support or not, named one by one", arguments: [
        (ImportProblem.noText, true), (.unreadable, true), (.scanEmpty, true), (.scanUnreadable, true),
        (.scanFailed, true), (.fileNotRead, true),
        (.empty, false), (.tooLarge, false), (.tooManyPages, false), (.encrypted, false), (.scanTooManyPages, false),
        (.scanTooLarge, false), (.cameraDenied, false), (.cameraRestricted, false),
        (.notLinkedIn, false), (.archiveTooLarge, false), (.archiveUnreadable, true),
    ])
    func theTable(problem: ImportProblem, offers: Bool) {
        #expect(problem.offersSupport == offers)
    }

    @Test("the table names every problem")
    func theTableIsComplete() {
        #expect(ImportProblem.allCases.count == 17)
    }

    @Test("a CV can be attached for a scan or a PDF that gave no text or could not be read, and for nothing else",
          arguments: [
        (ImportSource.scan, ImportProblem.scanEmpty, true), (.scan, .scanUnreadable, true), (.file, .noText, true),
        (.file, .unreadable, true), (.pasted, .unreadable, false), (.scan, .scanFailed, false), (.file, .fileNotRead, false),
        (.scan, .scanTooLarge, false), (.file, .encrypted, false), (.file, .tooLarge, false), (.scan, .cameraDenied, false),
        (.linkedIn, .archiveUnreadable, false), (.linkedIn, .notLinkedIn, false), (.linkedIn, .archiveTooLarge, false),
        (.linkedIn, .unreadable, false), (.linkedIn, .noText, false), (.linkedIn, .scanEmpty, false),
        (.file, .archiveUnreadable, false),
    ])
    func whenTheCVCanBeAttached(source: ImportSource, problem: ImportProblem, attachable: Bool) {
        #expect(problem.keepsCV(from: source) == attachable)
    }

    // MARK: The offer

    @Test("a PDF with no text offers support, with the PDF to attach; a scan that read nothing, with the scan")
    func theOfferNamesTheCV() async {
        let file = ImportWorld(answers: [.failure(ImportFailure.noText)])
        let pdf = file.model()
        pdf.importFile(at: ImportValues.file)
        await waitUntil("the problem") { pdf.status == .failed(.noText) }
        #expect(pdf.supportOffer == SupportOffer(cvKind: .pdf))
        #expect(pdf.supportOffer?.canAttachCV == true)

        let scan = ImportWorld(answers: [.failure(ImportFailure.noText)])
        let scanned = scan.model()
        scanned.importScan(ScannedPagesStub(count: 2, bytes: Data("scan".utf8)))
        await waitUntil("the problem") { scanned.status == .failed(.scanEmpty) }
        #expect(scanned.supportOffer == SupportOffer(cvKind: .scan))
    }

    @Test("no offer for a pasted text's too-large problem, nor for the camera not allowed")
    func noOfferWhereTheMessageSaysWhatToDo() async {
        let world = ImportWorld(answers: [.failure(ImportFailure.tooLarge)])
        let model = world.model()
        model.text = "Ada Ferro"
        model.importText()
        await waitUntil("the problem") { model.status == .failed(.tooLarge) }
        #expect(model.supportOffer == nil)

        let denied = ImportWorld(scanning: ScanningFake(access: .denied)).model()
        denied.scan()
        await waitUntil("the problem") { denied.status == .failed(.cameraDenied) }
        #expect(denied.supportOffer == nil)
        denied.contactSupport()
        #expect(denied.supportRequest == nil, "Nothing opens for a problem that offers nothing")
    }

    @Test("a camera that stopped and a file that could not be opened offer support with no CV to attach")
    func noCVWhereThereIsNone() async {
        let world = ImportWorld()
        let model = world.model()
        model.scanFailed()
        #expect(model.supportOffer == SupportOffer(cvKind: nil))
        #expect(model.supportOffer?.canAttachCV == false)

        model.fileNotOpened()
        #expect(model.supportOffer == SupportOffer(cvKind: nil))
        model.contactSupport()
        #expect(model.supportRequest?.offersCVSwitch == false)
    }

    @Test("a pasted text that could not be read offers support and no CV: it is the person's own text")
    func aPastedTextKeepsNothing() async {
        let world = ImportWorld(answers: [.failure(ImportFailure.unreadable)])
        let model = world.model()
        model.text = "Ada Ferro"
        model.importText()
        await waitUntil("the problem") { model.status == .failed(.unreadable) }
        #expect(model.supportOffer == SupportOffer(cvKind: nil))
        #expect(!model.keepsCV)
    }

    // MARK: Contact support, then the problem goes

    @Test("Contact Support takes the problem off and opens the request; the alert's closing then clears nothing")
    func contactSupportThenClearProblem() async {
        let world = ImportWorld(answers: [.failure(ImportFailure.noText)])
        let model = world.model()
        model.importFile(at: ImportValues.file)
        await waitUntil("the problem") { model.status == .failed(.noText) }

        model.contactSupport()

        #expect(model.status == .idle)
        #expect(model.supportRequest != nil)
        #expect(!model.clearProblem(), "The focus does not go back to the text box under the sheet")
    }

    // MARK: The switch and what the mail carries

    private func failedPDF(_ world: ImportWorld) async -> ImportViewModel {
        let model = world.model()
        model.importFile(at: ImportValues.file)
        await waitUntil("the problem") { model.status == .failed(.noText) }
        return model
    }

    @Test("the switch is off, and the mail has the support file only; nothing of the CV is written")
    func theSwitchIsOffByDefault() async throws {
        let world = ImportWorld(answers: [.failure(ImportFailure.noText)])
        let model = await failedPDF(world)
        model.contactSupport()
        let request = try #require(model.supportRequest)
        await request.support.load()
        #expect(request.offersCVSwitch)
        #expect(!request.attachesCV)
        #expect(world.support.copied.isEmpty && world.support.copiedCVs.isEmpty, "Nothing is written before Write")

        await request.write().value

        let mail = try #require(request.support.mail)
        #expect(mail.attachments.map(\.fileName) == ["PrestoCV-support.txt"])
        #expect(world.support.copiedCVs.isEmpty)
    }

    @Test("with the switch on the mail also has cv.pdf, application/pdf, the PDF that was read")
    func theSwitchAttachesThePDF() async throws {
        let world = ImportWorld(answers: [.failure(ImportFailure.noText)])
        let model = await failedPDF(world)
        model.contactSupport()
        let request = try #require(model.supportRequest)
        await request.support.load()
        request.setAttachesCV(true)
        #expect(request.attachesCV)

        await request.write().value

        let mail = try #require(request.support.mail)
        #expect(mail.attachments.map(\.fileName) == ["PrestoCV-support.txt", "cv.pdf"])
        #expect(mail.attachments.map(\.mimeType) == ["text/plain", "application/pdf"])
        #expect(mail.attachments[1].data == ImportValues.pdf)
        #expect(world.support.copiedCVs == [ImportValues.pdf])
    }

    @Test("a scan's pages are encoded only when the switch is on and Write is tapped")
    func aScanIsEncodedAtWrite() async throws {
        let world = ImportWorld(answers: [.failure(ImportFailure.noText)])
        let model = world.model()
        model.importScan(ScannedPagesStub(count: 2, bytes: Data("scanned pages".utf8)))
        await waitUntil("the problem") { model.status == .failed(.scanEmpty) }
        model.contactSupport()
        let request = try #require(model.supportRequest)
        await request.support.load()
        request.setAttachesCV(true)

        await request.write().value

        #expect(request.support.mail?.attachments.last?.data == Data("scanned pages".utf8))
    }

    @Test("pages that cannot be encoded again tell that the mail could not be prepared, and write nothing")
    func pagesThatFail() async throws {
        let world = ImportWorld(answers: [.failure(ImportFailure.unreadable)])
        let model = world.model()
        model.importScan(ScannedPagesStub(count: 2, bytes: nil))
        await waitUntil("the problem") { model.status == .failed(.scanUnreadable) }
        model.contactSupport()
        let request = try #require(model.supportRequest)
        await request.support.load()
        request.setAttachesCV(true)

        await request.write().value

        #expect(request.support.mail == nil)
        #expect(request.support.notice?.kind == .mailFailed)
        #expect(world.support.copied.isEmpty && world.support.copiedCVs.isEmpty)
    }

    @Test("without a CV the switch cannot be turned on")
    func noSwitchWithoutACV() async throws {
        let world = ImportWorld()
        let model = world.model()
        model.scanFailed()
        model.contactSupport()
        let request = try #require(model.supportRequest)
        request.setAttachesCV(true)
        #expect(!request.attachesCV)
    }

    @Test("with no account in Mail, the share carries the CV too when the switch is on")
    func theShareCarriesTheCV() async throws {
        let world = ImportWorld(answers: [.failure(ImportFailure.noText)], mail: false)
        let model = await failedPDF(world)
        model.contactSupport()
        let request = try #require(model.supportRequest)
        await request.support.load()
        request.setAttachesCV(true)

        await request.share().value

        let share = try #require(request.support.share)
        #expect(share.urls.map(\.lastPathComponent) == ["PrestoCV-support.txt", "cv.pdf"])
    }

    // MARK: How long the CV is kept

    @Test("the CV is kept from the failure only for a problem that offers it, and dropped at OK")
    func droppedAtOK() async {
        let world = ImportWorld(answers: [.failure(ImportFailure.noText)])
        let model = await failedPDF(world)
        #expect(model.keepsCV)

        _ = model.clearProblem()

        #expect(!model.keepsCV)
    }

    @Test("the CV is dropped when a new import starts, and when the screen is let go")
    func droppedAtANewImportAndAtDiscard() async {
        let world = ImportWorld(answers: [.failure(ImportFailure.noText), .success(ImportValues.outcome())])
        let model = await failedPDF(world)
        #expect(model.keepsCV)
        model.text = "Ada Ferro"
        model.importText()
        #expect(!model.keepsCV)

        let other = ImportWorld(answers: [.failure(ImportFailure.noText)])
        let second = await failedPDF(other)
        #expect(second.keepsCV)
        second.discard()
        #expect(!second.keepsCV)
    }

    @Test("Cancel on the sheet drops the CV and the request")
    func droppedAtCancel() async throws {
        let world = ImportWorld(answers: [.failure(ImportFailure.noText)])
        let model = await failedPDF(world)
        model.contactSupport()
        let request = try #require(model.supportRequest)
        #expect(!model.keepsCV, "The request holds it now")
        #expect(request.holdsCV)

        model.supportDismissed()

        #expect(model.supportRequest == nil)
        #expect(!request.holdsCV)
    }

    @Test("the screen let go drops the request's CV")
    func droppedWhenTheScreenGoes() async throws {
        let world = ImportWorld(answers: [.failure(ImportFailure.noText)])
        let model = await failedPDF(world)
        model.contactSupport()
        let request = try #require(model.supportRequest)

        model.discard()

        #expect(!request.holdsCV)
        #expect(model.supportRequest == nil)
    }

    @Test("when the mail ends the copies go; the CV is dropped and the sheet closes, but a mail that failed keeps both",
          arguments: [
        (SupportMailResult.sent, true), (.saved, true), (.cancelled, true), (.handedOver, true), (.failed, false),
    ])
    func droppedWhenTheMailEnds(result: SupportMailResult, closes: Bool) async throws {
        let world = ImportWorld(answers: [.failure(ImportFailure.noText)])
        let model = await failedPDF(world)
        model.contactSupport()
        let request = try #require(model.supportRequest)
        await request.support.load()
        request.setAttachesCV(true)
        await request.write().value
        let mail = try #require(request.support.mail)

        mail.end(result)

        #expect(request.holdsCV == !closes, "A failed mail keeps the CV in memory for a retry")
        #expect((model.supportRequest == nil) == closes)
        await waitUntil("both copies to be removed") { world.support.removed.count == 2 }
    }

    @Test("after a failed mail, writing again with the switch on attaches cv.pdf; closing the sheet then drops the CV")
    func aRetryAfterAFailedMailStillAttachesTheCV() async throws {
        let world = ImportWorld(answers: [.failure(ImportFailure.noText)])
        let model = await failedPDF(world)
        model.contactSupport()
        let request = try #require(model.supportRequest)
        await request.support.load()
        request.setAttachesCV(true)
        await request.write().value
        try #require(request.support.mail).end(.failed)
        #expect(request.attachesCV, "The switch stays as the person left it")
        #expect(request.offersCVSwitch)

        await request.write().value

        let retry = try #require(request.support.mail)
        #expect(retry.attachments.map(\.fileName) == ["PrestoCV-support.txt", "cv.pdf"])
        retry.end(.sent)
        #expect(model.supportRequest == nil)
        #expect(!request.holdsCV)
    }

    @Test("closing the sheet after a failed mail drops the CV")
    func closingAfterAFailureDropsTheCV() async throws {
        let world = ImportWorld(answers: [.failure(ImportFailure.noText)])
        let model = await failedPDF(world)
        model.contactSupport()
        let request = try #require(model.supportRequest)
        await request.support.load()
        request.setAttachesCV(true)
        await request.write().value
        try #require(request.support.mail).end(.failed)

        model.supportDismissed()

        #expect(!request.holdsCV)
        #expect(!request.attachesCV)
    }

    @Test("when the share ends the copies go; the CV is dropped and the sheet closes, but a share that failed keeps both",
          arguments: [(ShareResult.sent, true), (.cancelled, true), (.failed, false)])
    func droppedWhenTheShareEnds(result: ShareResult, closes: Bool) async throws {
        let world = ImportWorld(answers: [.failure(ImportFailure.noText)], mail: false)
        let model = await failedPDF(world)
        model.contactSupport()
        let request = try #require(model.supportRequest)
        await request.support.load()
        request.setAttachesCV(true)
        await request.share().value
        let share = try #require(request.support.share)

        share.end(result)

        #expect(request.holdsCV == !closes)
        #expect((model.supportRequest == nil) == closes)
        await waitUntil("both copies to be removed") { world.support.removed.count == 2 }
    }
}

/// Pages a test can watch: a weak reference to one says whether anything still holds the scan.
private final class WatchedPages: ScannedPages {
    let count = 2
    func pdf() async throws -> Data { Data("scan".utf8) }
}

/// A cancelled import lets go of its CV, and a late end of its task touches nothing of a newer import.
@MainActor
@Suite("The CV of a cancelled import")
struct CancelledImportCVTests {

    @Test("cancelling lets go of the scan at once; the task, ending late, keeps nothing")
    func cancelReleasesTheScan() async {
        let world = ImportWorld(answers: [.failure(ImportFailure.noText)])
        let model = world.model()
        weak var pages: WatchedPages?
        await world.hold(model) { model in
            let scanned = WatchedPages()
            pages = scanned
            model.importScan(scanned)
        }

        model.cancel()
        await world.importer.gate.open()                      // the old task ends, the model stays alive
        await settle()

        #expect(pages == nil, "Nothing holds the scan after the cancel")
        #expect(model.status == .idle)
        #expect(model.supportOffer == nil)
    }

    @Test("a new import after a cancel keeps its own CV when the old task ends late")
    func theOldTaskEndingLateKeepsTheNewCandidate() async throws {
        let world = ImportWorld(answers: [.failure(ImportFailure.noText)])
        let model = world.model()
        weak var old: WatchedPages?
        await world.hold(model) { model in
            let scanned = WatchedPages()
            old = scanned
            model.importScan(scanned)
        }
        model.cancel()
        model.importScan(WatchedPages())
        await waitUntil("both imports at the gate") { await world.importer.gate.waiting == 2 }

        await world.importer.gate.open()
        await waitUntil("the problem") { model.status == .failed(.scanEmpty) }
        await settle()

        #expect(old == nil, "The cancelled import's scan is gone")
        #expect(model.supportOffer == SupportOffer(cvKind: .scan), "The new import's scan is kept for support")
    }
}
