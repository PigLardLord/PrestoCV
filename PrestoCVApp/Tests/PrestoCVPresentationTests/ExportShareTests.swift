import Foundation
import Testing
@testable import PrestoCVPresentation

/// The end of the system's share sheet, as the sheet confirms it.
@MainActor
@Suite("Export sheet share")
struct ExportShareTests {

    /// A sheet that has made its PDF.
    private func exported(in world: SheetWorld) async -> ExportSheetViewModel {
        let sheet = world.sheet()
        sheet.start()
        await world.passThePause(thenExports: 1)
        await waitUntil("the PDF") { sheet.document != nil }
        return sheet
    }

    @Test("A PDF saved or sent is confirmed as such", arguments: [(ShareResult.saved, ShareOutcome.saved), (.sent, .sent)])
    func savedAndSentAreConfirmed(result: ShareResult, outcome: ShareOutcome) async throws {
        let world = SheetWorld()
        let sheet = await exported(in: world)
        let pdf = try #require(sheet.documentID)

        sheet.shareEnded(result, of: pdf)

        #expect(sheet.shareOutcome == outcome)
    }

    @Test("Each save that goes through is counted, for the haptic that confirms it; a send, a cancel, a failure are not")
    func eachSaveIsCounted() async throws {
        let world = SheetWorld()
        let sheet = await exported(in: world)
        let pdf = try #require(sheet.documentID)
        #expect(sheet.savesWentThrough == 0)

        sheet.shareEnded(.saved, of: pdf)
        #expect(sheet.savesWentThrough == 1)
        sheet.shareEnded(.sent, of: pdf)
        sheet.shareEnded(.cancelled, of: pdf)
        sheet.shareEnded(.failed, of: pdf)
        #expect(sheet.savesWentThrough == 1)
        sheet.shareEnded(.saved, of: pdf)
        #expect(sheet.savesWentThrough == 2, "a second save of the same PDF is confirmed too")
    }

    @Test("A PDF saved or sent is told of once, however often; one cancelled, failed or printed is not",
          arguments: [(ShareResult.saved, 1), (.sent, 1), (.cancelled, 0), (.failed, 0), (.other, 0)])
    func sharedPDFsAreToldOnce(result: ShareResult, told: Int) async throws {
        let world = SheetWorld()
        let sheet = await exported(in: world)
        let pdf = try #require(sheet.documentID)

        sheet.shareEnded(result, of: pdf)
        sheet.shareEnded(result, of: pdf)

        #expect(world.sharedPDFs == told)
    }

    @Test("A PDF sent after a newer one is on screen is still told of")
    func latePDFIsToldOf() async throws {
        let world = SheetWorld()
        let sheet = await exported(in: world)
        let first = try #require(sheet.documentID)
        sheet.select(language: SheetWorld.language("de"))
        await world.passThePause(thenExports: 2)
        await waitUntil("the newer PDF") { sheet.documentID != first && sheet.document != nil }

        sheet.shareEnded(.sent, of: first)

        #expect(world.sharedPDFs == 1)
    }

    @Test("A cancelled share changes nothing: no outcome, the same PDF and status")
    func cancelledShareChangesNothing() async throws {
        let world = SheetWorld()
        let sheet = await exported(in: world)
        let pdf = try #require(sheet.documentID)

        sheet.shareEnded(.cancelled, of: pdf)

        #expect(sheet.shareOutcome == nil)
        #expect(sheet.documentID == pdf)
        #expect(sheet.status == .done(pages: 1))
    }

    @Test("A share that went through to print, copy or another app confirms nothing and marks no failure")
    func otherShareConfirmsNothing() async throws {
        let world = SheetWorld()
        let sheet = await exported(in: world)

        sheet.shareEnded(.other, of: try #require(sheet.documentID))

        #expect(sheet.shareOutcome == nil)
        #expect(sheet.shareFailure == nil)
    }

    @Test("A share that failed is marked as failed, with no outcome")
    func failedShareIsMarked() async throws {
        let world = SheetWorld()
        let sheet = await exported(in: world)

        sheet.shareEnded(.failed, of: try #require(sheet.documentID))

        #expect(sheet.shareFailure != nil)
        #expect(sheet.shareOutcome == nil)
    }

    @Test("Each failure is a new value, so that the second one in a row is told too")
    func eachFailureIsNew() async throws {
        let world = SheetWorld()
        let sheet = await exported(in: world)
        let pdf = try #require(sheet.documentID)

        sheet.shareEnded(.failed, of: pdf)
        let first = sheet.shareFailure
        sheet.shareEnded(.failed, of: pdf)

        #expect(first != nil)
        #expect(sheet.shareFailure != nil)
        #expect(sheet.shareFailure != first)
    }

    @Test("A share that went through after a failed one clears the failure")
    func successClearsTheFailure() async throws {
        let world = SheetWorld()
        let sheet = await exported(in: world)
        let pdf = try #require(sheet.documentID)
        sheet.shareEnded(.failed, of: pdf)

        sheet.shareEnded(.saved, of: pdf)

        #expect(sheet.shareFailure == nil)
        #expect(sheet.shareOutcome == .saved)
    }

    @Test("A failed share of an earlier export marks nothing for the PDF made after it")
    func failureOfAnEarlierExportIsIgnored() async throws {
        let world = SheetWorld()
        let sheet = await exported(in: world)
        let first = try #require(sheet.documentID)

        sheet.refresh()
        await world.passThePause(thenExports: 2)
        await waitUntil("the second PDF") { sheet.document != nil }
        sheet.shareEnded(.failed, of: first)

        #expect(sheet.shareFailure == nil)
    }

    @Test("The next export clears the failure of the last share")
    func nextExportClearsTheFailure() async throws {
        let world = SheetWorld()
        let sheet = await exported(in: world)
        sheet.shareEnded(.failed, of: try #require(sheet.documentID))

        sheet.start()

        #expect(sheet.shareFailure == nil, "a failure is about the PDF it was shared from")
    }

    @Test("The next export clears the outcome of the last share")
    func nextExportResetsTheOutcome() async throws {
        let world = SheetWorld()
        let sheet = await exported(in: world)
        sheet.shareEnded(.saved, of: try #require(sheet.documentID))

        sheet.start()

        #expect(sheet.shareOutcome == nil, "an outcome is about the PDF it was shared from")
    }

    @Test("A share of an earlier export is not confirmed for a later export with the same bytes")
    func shareOfAnEarlierExportWithTheSameBytes() async throws {
        let world = SheetWorld()
        let sheet = await exported(in: world)
        let first = try #require(sheet.documentID)
        let firstDocument = try #require(sheet.document)

        sheet.refresh()
        await world.passThePause(thenExports: 2)
        await waitUntil("the second PDF") { sheet.document != nil }
        sheet.shareEnded(.saved, of: first)

        #expect(sheet.document == firstDocument, "the two PDFs hold the same bytes and pages")
        #expect(sheet.documentID != first)
        #expect(sheet.shareOutcome == nil)
        sheet.shareEnded(.saved, of: try #require(sheet.documentID))
        #expect(sheet.shareOutcome == .saved)
    }
}
