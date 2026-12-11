import Foundation
import Testing
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// Writing to support from the Contact support screen (#621): with the file attached when this device can write a mail,
/// else the address to copy and the file to share; the attachment is the file as the screen shows it, and its copy goes
/// once the composer or the share sheet is done.
@MainActor
@Suite("Contact support: writing")
struct SupportMailTests {

    // MARK: What the screen offers

    @Test("On a device that can write a mail the screen offers the mail with the file; on one that cannot, the address and the share")
    func offersFollowTheDevice() async {
        let mail = SupportViewModel.over(SupportFake([.failedImport]), mail: true)
        let noMail = SupportViewModel.over(SupportFake([.failedImport]), mail: false)
        #expect(!mail.offersMailWithFile && !mail.offersAddressAndShare, "Nothing is offered before the file shows")

        await mail.load()
        await noMail.load()

        #expect(mail.offersMailWithFile)
        #expect(!mail.offersAddressAndShare)
        #expect(!noMail.offersMailWithFile)
        #expect(noMail.offersAddressAndShare)
        #expect(mail.mailWithoutFile != nil && noMail.mailWithoutFile != nil, "Writing without the file stays offered")
    }

    @Test("The device is asked again each time the screen opens: an account added or removed meanwhile counts")
    func theDeviceIsAskedAtEachOpening() async {
        let device = MailFake(true)
        let support = SupportViewModel(
            reading: SupportFake([.failedImport]), mail: device, supportAddress: "help@example.org", subject: "Support"
        )
        await support.load()
        #expect(support.offersMailWithFile)

        device.set(false)
        await support.load()

        #expect(!support.offersMailWithFile)
        #expect(support.offersAddressAndShare)
    }

    // MARK: The mail with the file

    @Test("The mail goes to the support address with the subject, and attaches a copy of the file as the screen shows it")
    func theMailAttachesTheFileShown() async throws {
        let reading = SupportFake([.failedImport, .empty])
        let support = SupportViewModel.over(reading)
        await support.load()

        await support.writeWithFile().value

        let mail = try #require(support.mail)
        #expect(mail.recipient == "help@example.org")
        #expect(mail.subject == "PrestoCV support (1.1, 205)")
        #expect(mail.attachment.data == Data(SupportFile.failedImport.text.utf8))
        #expect(mail.attachment.fileName == "PrestoCV-support.txt")
        #expect(mail.attachment.url.path == "/copies/1/PrestoCV-support.txt")
        #expect(mail.attachments == [mail.attachment], "One attachment today: the support file, first in the list")
        #expect(mail.attachment.mimeType == "text/plain")
        #expect(reading.copied == [SupportFile.failedImport.text])
        #expect(reading.reads == 1, "The file is the one shown, not read again")
    }

    @Test("How the composer ends: in the outbox and not prepared are told, a draft, a cancel and a Mac's hand-over are not; the copy goes", arguments: [
        (SupportMailResult.sent, SupportNotice.Kind?.some(.mailSent)), (.failed, .mailFailed), (.saved, nil), (.cancelled, nil),
        (.handedOver, nil),
    ])
    func theComposersEnd(result: SupportMailResult, told: SupportNotice.Kind?) async throws {
        let reading = SupportFake([.failedImport])
        let support = SupportViewModel.over(reading)
        await support.load()
        await support.writeWithFile().value
        let mail = try #require(support.mail)

        mail.end(result)

        #expect(support.mail == nil)
        #expect(support.notice?.kind == told)
        await waitUntil("the copy to be removed") { reading.removed.count == 1 }
        #expect(reading.removed.map(\.id) == [1])
    }

    @Test("The result is published only once the composer has closed: finishing opens no second mail and tells nothing, the end tells once and moves the focus to the notice")
    func theResultComesAfterTheComposerClosed() async throws {
        let reading = SupportFake([.failedImport])
        let support = SupportViewModel.over(reading)
        await support.load()
        await support.writeWithFile().value
        let mail = try #require(support.mail)

        mail.finish(.sent)

        #expect(support.mail == nil, "The composer is closing")
        #expect(support.notice == nil && support.focus == nil, "Nothing is told while the screen changes")
        await support.writeWithFile().value
        #expect(support.mail == nil && reading.copied.count == 1, "No second composer opens while the first one closes")

        mail.end(.cancelled)

        #expect(support.notice?.kind == .mailSent, "The result finish recorded is the one told")
        #expect(support.focus?.target == .notice)
        let told = support.focus
        mail.end(.failed)
        #expect(support.focus == told && support.notice?.kind == .mailSent, "Told once")
    }

    @Test("A notice the focus moves to is not announced as well, since the focus reads it; one that moves no focus is", arguments: [
        SupportMailResult.sent, .failed,
    ])
    func aFocusedNoticeIsNotAnnounced(result: SupportMailResult) async throws {
        let reading = SupportFake([.failedImport])
        let support = SupportViewModel.over(reading)
        await support.load()
        await support.writeWithFile().value

        try #require(support.mail).end(result)

        #expect(support.notice != nil && support.focus?.target == .notice)
        #expect(support.announcement == nil, "Read once, by the focus")

        reading.failCopy()
        await support.writeWithFile().value
        #expect(support.announcement?.kind == .mailFailed, "A notice with no focus move is announced")
    }

    @Test("When the composer ends with nothing to tell, the focus goes to the row that writes", arguments: [
        SupportMailResult.saved, .cancelled, .handedOver,
    ])
    func theFocusGoesToTheWritingRow(result: SupportMailResult) async throws {
        let support = SupportViewModel.over(SupportFake([.failedImport]))
        await support.load()
        await support.writeWithFile().value
        #expect(support.focus == nil)

        try #require(support.mail).end(result)

        #expect(support.notice == nil)
        #expect(support.focus?.target == .writing)
    }

    @Test("Each end of a composer is a new move of the focus, so that the view makes it again")
    func eachEndMovesTheFocusAgain() async throws {
        let support = SupportViewModel.over(SupportFake([.failedImport]))
        await support.load()
        await support.writeWithFile().value
        try #require(support.mail).end(.cancelled)
        let first = support.focus

        await support.writeWithFile().value
        try #require(support.mail).end(.cancelled)

        #expect(first?.target == .writing && support.focus?.target == .writing)
        #expect(support.focus != first)
    }

    @Test("A second end of the same mail does nothing: one notice, one removal")
    func oneEndPerMail() async throws {
        let reading = SupportFake([.failedImport])
        let support = SupportViewModel.over(reading)
        await support.load()
        await support.writeWithFile().value
        let mail = try #require(support.mail)

        mail.end(.sent)
        let told = support.notice
        mail.end(.failed)
        await settle()

        #expect(support.notice == told)
        #expect(reading.removed.count == 1)
    }

    @Test("A copy that cannot be written opens no composer and tells that the email could not be prepared")
    func aCopyThatFailsTellsIt() async {
        let reading = SupportFake([.failedImport])
        reading.failCopy()
        let support = SupportViewModel.over(reading)
        await support.load()

        await support.writeWithFile().value

        #expect(support.mail == nil)
        #expect(support.notice?.kind == .mailFailed)
    }

    @Test("Each failure is a new notice, so that the view tells it again; a new mail takes the last notice away")
    func eachFailureIsANewNotice() async throws {
        let reading = SupportFake([.failedImport])
        let support = SupportViewModel.over(reading)
        await support.load()
        await support.writeWithFile().value
        try #require(support.mail).end(.failed)
        let first = support.notice

        await support.writeWithFile().value
        #expect(support.notice == nil, "A new mail takes the last notice away")
        try #require(support.mail).end(.failed)

        #expect(first?.kind == .mailFailed && support.notice?.kind == .mailFailed)
        #expect(support.notice != first)
    }

    @Test("While a mail is open, asking again opens no second one; nor before the file shows, nor without Mail")
    func oneMailAtATime() async {
        let reading = SupportFake([.failedImport])
        let support = SupportViewModel.over(reading)
        await support.writeWithFile().value
        #expect(support.mail == nil, "Not before the file shows")
        await support.load()

        await support.writeWithFile().value
        await support.writeWithFile().value

        #expect(reading.copied.count == 1)

        let noMail = SupportViewModel.over(SupportFake([.failedImport]), mail: false)
        await noMail.load()
        await noMail.writeWithFile().value
        #expect(noMail.mail == nil, "Not on a device that cannot write a mail")
    }

    @Test("A mail that goes without an end, as when the screen goes, still removes its copy")
    func aMailThatGoesRemovesItsCopy() async {
        let reading = SupportFake([.failedImport])
        var support: SupportViewModel? = SupportViewModel.over(reading)
        await support?.load()
        await support?.writeWithFile().value
        #expect(support?.mail != nil)

        support = nil

        await waitUntil("the copy to be removed") { reading.removed.count == 1 }
    }

    @Test("A mail whose copy is being written when the screen is left is dropped, its copy removed, though the model stays")
    func aMailPreparedAfterTheScreenLeftIsDropped() async {
        let reading = SupportFake([.failedImport])
        let support = SupportViewModel.over(reading)
        await support.load()
        await reading.copying.close()

        let writing = support.writeWithFile()
        while await reading.copying.waiting < 1 { await Task.yield() }
        support.screenDeparted()
        await reading.copying.open()
        await writing.value

        #expect(support.mail == nil, "No composer is shown for a screen that is gone")
        await waitUntil("the copy to be removed") { reading.removed.count == 1 }
        #expect(support.notice == nil)
    }

    @Test("A share whose copy is being written when the screen is left is dropped, its copy removed, though the model stays")
    func aSharePreparedAfterTheScreenLeftIsDropped() async {
        let reading = SupportFake([.failedImport])
        let support = SupportViewModel.over(reading, mail: false)
        await support.load()
        await reading.copying.close()

        let writing = support.shareFile()
        while await reading.copying.waiting < 1 { await Task.yield() }
        support.screenDeparted()
        await reading.copying.open()
        await writing.value

        #expect(support.share == nil, "No share sheet is shown for a screen that is gone")
        await waitUntil("the copy to be removed") { reading.removed.count == 1 }
        #expect(support.notice == nil)
    }

    @Test("A copy begun before the screen was left is not shown on the screen that opened again meanwhile")
    func aQuickReturnDoesNotShowTheOldCopy() async {
        let reading = SupportFake([.failedImport])
        let support = SupportViewModel.over(reading)
        await support.load()
        await reading.copying.close()

        let writing = support.writeWithFile()
        while await reading.copying.waiting < 1 { await Task.yield() }
        support.screenDeparted()
        await support.load()
        await reading.copying.open()
        await writing.value

        #expect(support.mail == nil)
        await waitUntil("the old copy to be removed") { reading.removed.count == 1 }
    }

    @Test("A mail or a share asked for, then the screen left before its preparation starts, is never made: no copy, nothing shown")
    func aTapThenDepartureBeforeThePreparationStarts() async {
        let readingMail = SupportFake([.failedImport])
        let withMail = SupportViewModel.over(readingMail)
        await withMail.load()
        let readingShare = SupportFake([.failedImport])
        let withShare = SupportViewModel.over(readingShare, mail: false)
        await withShare.load()

        let writing = withMail.writeWithFile()
        let sharing = withShare.shareFile()
        withMail.screenDeparted()
        withShare.screenDeparted()
        await writing.value
        await sharing.value

        #expect(withMail.mail == nil && withShare.share == nil)
        #expect(readingMail.copied.isEmpty && readingShare.copied.isEmpty, "No copy of the file is written for a gone screen")
    }

    @Test("A tap, a departure and a return before the preparation starts do not show the old tap's mail on the new opening")
    func aTapThenDepartureAndReturnBeforeThePreparationStarts() async {
        let reading = SupportFake([.failedImport])
        let support = SupportViewModel.over(reading)
        await support.load()

        let writing = support.writeWithFile()
        support.screenDeparted()
        await support.load()
        await writing.value

        #expect(support.mail == nil)
        #expect(reading.copied.isEmpty)
    }

    @Test("Nothing is prepared while the screen is not open, whatever the model still holds")
    func nothingIsPreparedAfterTheDeparture() async {
        let reading = SupportFake([.failedImport])
        let support = SupportViewModel.over(reading)
        await support.load()
        support.screenDeparted()

        await support.writeWithFile().value

        #expect(support.mail == nil && reading.copied.isEmpty)
    }

    @Test("Two taps in flight make one copy, and a departure drops it")
    func twoTapsInFlight() async {
        let reading = SupportFake([.failedImport])
        let support = SupportViewModel.over(reading)
        await support.load()
        await reading.copying.close()

        let first = support.writeWithFile()
        let second = support.writeWithFile()
        while await reading.copying.waiting < 1 { await Task.yield() }
        support.screenDeparted()
        await reading.copying.open()
        await first.value
        await second.value

        #expect(support.mail == nil)
        #expect(reading.copied.count == 1)
        await waitUntil("the copy to be removed") { reading.removed.count == 1 }
    }

    @Test("A composer open when the screen is left still ends as it should: its copy goes and its result is told")
    func anOpenMailEndsAfterTheDeparture() async throws {
        let reading = SupportFake([.failedImport])
        let support = SupportViewModel.over(reading)
        await support.load()
        await support.writeWithFile().value
        let mail = try #require(support.mail)
        #expect(mail.presented())

        support.screenDeparted()
        mail.end(.sent)

        #expect(support.notice?.kind == .mailSent)
        await waitUntil("the copy to be removed") { reading.removed.count == 1 }
    }

    @Test("A mail set as the screen is left, before a presenter took it, loses its copy (#663)")
    func aMailSetThenTheScreenLeft() async throws {
        let reading = SupportFake([.failedImport])
        let support = SupportViewModel.over(reading)
        await support.load()
        await support.writeWithFile().value
        _ = try #require(support.mail)

        support.screenDeparted()
        await support.writeWithFile().value
        await Task.yield()

        #expect(support.notice == nil)
        #expect(reading.copied.count == 1, "No second mail is prepared")
        #expect(support.mail == nil)
        await waitUntil("the copy to be removed") { reading.removed.count == 1 }
    }

    @Test("A share set as the screen is left, before a presenter took it, loses its copy (#663)")
    func aShareSetThenTheScreenLeft() async throws {
        let reading = SupportFake([.failedImport])
        let support = SupportViewModel.over(reading, mail: false)
        await support.load()
        await support.shareFile().value
        _ = try #require(support.share)

        support.screenDeparted()
        await support.shareFile().value
        await Task.yield()

        #expect(support.notice == nil)
        #expect(reading.copied.count == 1, "No second share is prepared")
        #expect(support.share == nil)
        await waitUntil("the copy to be removed") { reading.removed.count == 1 }
    }

    @Test("A share a presenter took keeps its copy when the screen is left, until its sheet ends")
    func anOpenShareKeepsItsCopy() async throws {
        let reading = SupportFake([.failedImport])
        let support = SupportViewModel.over(reading, mail: false)
        await support.load()
        await support.shareFile().value
        let share = try #require(support.share)
        #expect(share.presented())

        support.screenDeparted()
        await Task.yield()

        #expect(support.share === share)
        #expect(reading.removed.isEmpty)
        share.end(.sent)
        await waitUntil("the copy to be removed") { reading.removed.count == 1 }
    }

    @Test("A presenter that comes after the departure is refused, for a mail and for a share")
    func aLatePresenterIsRefused() async throws {
        let readingMail = SupportFake([.failedImport])
        let withMail = SupportViewModel.over(readingMail)
        await withMail.load()
        await withMail.writeWithFile().value
        let mail = try #require(withMail.mail)
        let readingShare = SupportFake([.failedImport])
        let withShare = SupportViewModel.over(readingShare, mail: false)
        await withShare.load()
        await withShare.shareFile().value
        let share = try #require(withShare.share)

        withMail.screenDeparted()
        withShare.screenDeparted()

        #expect(!mail.presented())
        #expect(!share.presented())
    }

    @Test("Leaving twice, or with nothing open, removes nothing more; an end after the departure removes nothing twice")
    func departuresRemoveOnce() async throws {
        let reading = SupportFake([.failedImport])
        let support = SupportViewModel.over(reading)
        await support.load()
        support.screenDeparted()
        #expect(reading.removed.isEmpty)

        await support.load()
        await support.writeWithFile().value
        let mail = try #require(support.mail)
        support.screenDeparted()
        support.screenDeparted()
        mail.end(.cancelled)
        await waitUntil("the copy to be removed") { reading.removed.count == 1 }
        await Task.yield()

        #expect(reading.removed.count == 1)
        #expect(support.notice == nil)
    }

    @Test("A mail already open when the screen is left keeps its copy until the composer ends")
    func anOpenMailKeepsItsCopy() async throws {
        let reading = SupportFake([.failedImport])
        let support = SupportViewModel.over(reading)
        await support.load()
        await support.writeWithFile().value
        let mail = try #require(support.mail)
        #expect(mail.presented())

        support.screenDeparted()
        await Task.yield()

        #expect(support.mail === mail)
        #expect(reading.removed.isEmpty)
        mail.end(.sent)
        await waitUntil("the copy to be removed") { reading.removed.count == 1 }
    }

    @Test("The composer's end as MessageUI reports it: only its sent is sent, and an error or an unknown value is a failure", arguments: [
        (0, false, SupportMailResult.cancelled), (1, false, .saved), (2, false, .sent), (3, false, .failed), (4, false, .failed),
        (2, true, .failed), (0, true, .failed), (-1, false, .failed),
    ])
    func theComposersReport(raw: Int, failed: Bool, result: SupportMailResult) {
        #expect(SupportMailResult(composerResult: raw, failed: failed) == result)
    }

    // MARK: Without Mail

    @Test("Sharing the file hands the share sheet a copy of the file as shown; its end removes the copy and tells nothing")
    func sharingTheFile() async throws {
        let reading = SupportFake([.failedImport])
        let support = SupportViewModel.over(reading, mail: false)
        await support.load()

        await support.shareFile().value

        let share = try #require(support.share)
        #expect(share.fileName == "PrestoCV-support.txt")
        #expect(share.url.path == "/copies/1/PrestoCV-support.txt")
        #expect(share.urls == [share.url], "The share sheet reads every file of the share, the support file first")
        #expect(reading.copied == [SupportFile.failedImport.text])

        share.end(.sent)

        #expect(support.share == nil)
        #expect(support.notice == nil)
        await waitUntil("the copy to be removed") { reading.removed.count == 1 }
    }

    @Test("A share that fails, or whose copy cannot be written, tells that the file could not be shared")
    func aFailedShareTellsIt() async throws {
        let reading = SupportFake([.failedImport])
        let support = SupportViewModel.over(reading, mail: false)
        await support.load()
        await support.shareFile().value

        try #require(support.share).end(.failed)
        #expect(support.notice?.kind == .shareFailed)

        reading.failCopy()
        let first = support.notice
        await support.shareFile().value
        #expect(support.share == nil)
        #expect(support.notice?.kind == .shareFailed && support.notice != first)
    }

    @Test("Copy address gives the support address, and the screen says it was copied")
    func copyAddress() async {
        let support = SupportViewModel.over(SupportFake([.failedImport]), mail: false)
        await support.load()
        #expect(!support.didCopyAddress)
        #expect(support.copyConfirmation == nil)

        let copied = support.addressToCopy()

        #expect(copied == "help@example.org")
        #expect(support.didCopyAddress)
        #expect(support.copyConfirmation != nil, "The view announces the copy")
    }

    @Test("Each copy of the address is a new confirmation, so that the view announces each one")
    func eachCopyIsConfirmed() async {
        let support = SupportViewModel.over(SupportFake([.failedImport]), mail: false)
        await support.load()

        _ = support.addressToCopy()
        let first = support.copyConfirmation
        _ = support.addressToCopy()

        #expect(support.copyConfirmation != first)
    }
}
