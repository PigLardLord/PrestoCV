import Foundation
import Synchronization
import Testing
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// The support port with files given in turn: each `file()` gives the next, and the last again once they run out. It
/// counts the clears and fails them when told to.
final class SupportFake: SupportFileReading {
    struct ClearFailed: Error {}
    struct CopyFailed: Error {}
    private struct State {
        var files: [SupportFile]
        var reads = 0
        var clears = 0
        var failsClear = false
        var cancelsClear = false
        var failsCopy = false
        var copied: [String] = []
        var copiedCVs: [Data] = []
        var removed: [SharedFile] = []
    }

    private let state: Mutex<State>
    /// Holds each `file()` call while closed
    let reading = Gate()
    /// Holds each `clear()` call while closed
    let clearing = Gate()
    /// Holds each `copy(of:)` call while closed, after the copy is written
    let copying = Gate()

    init(_ files: [SupportFile]) {
        state = Mutex(State(files: files))
    }

    var reads: Int { state.withLock { $0.reads } }
    var clears: Int { state.withLock { $0.clears } }
    /// The texts of the copies written, in order
    var copied: [String] { state.withLock { $0.copied } }
    /// The bytes of the CV copies written, in order
    var copiedCVs: [Data] { state.withLock { $0.copiedCVs } }
    /// The copies removed, in order
    var removed: [SharedFile] { state.withLock { $0.removed } }

    func failClear() { state.withLock { $0.failsClear = true } }
    func cancelClear() { state.withLock { $0.cancelsClear = true } }
    func failCopy() { state.withLock { $0.failsCopy = true } }

    func file() async -> SupportFile {
        let file = state.withLock { state in
            defer { state.reads += 1 }
            return state.files[min(state.reads, state.files.count - 1)]
        }
        await reading.pass()
        return file
    }

    func clear() async throws {
        state.withLock { $0.clears += 1 }
        await clearing.pass()
        if state.withLock({ $0.failsClear }) { throw ClearFailed() }
        if state.withLock({ $0.cancelsClear }) { throw CancellationError() }
    }

    /// Each copy is a file of its own, numbered from one, named as the adapter names it.
    func copy(of text: String) async throws -> SharedFile {
        let written = try state.withLock { state in
            if state.failsCopy { throw CopyFailed() }
            state.copied.append(text)
            return SharedFile(
                id: state.copied.count,
                url: URL(fileURLWithPath: "/copies/\(state.copied.count)/PrestoCV-support.txt", isDirectory: false)
            )
        }
        await copying.pass()
        return written
    }

    func copy(ofCV data: Data) async throws -> SharedFile {
        try state.withLock { state in
            if state.failsCopy { throw CopyFailed() }
            state.copiedCVs.append(data)
            return SharedFile(
                id: state.copied.count + state.copiedCVs.count,
                url: URL(fileURLWithPath: "/copies/cv\(state.copiedCVs.count)/cv.pdf", isDirectory: false)
            )
        }
    }

    func remove(_ copy: SharedFile) async {
        state.withLock { $0.removed.append(copy) }
    }
}

/// The answer of the device about writing a mail, which a test changes between two openings of the screen.
final class MailFake: MailAvailability {
    private let available: Mutex<Bool>

    init(_ available: Bool) {
        self.available = Mutex(available)
    }

    func set(_ answer: Bool) { available.withLock { $0 = answer } }

    func canWriteMail() -> Bool { available.withLock { $0 } }
}

extension SupportViewModel {
    /// The screen over `reading`, on a device that can write a mail or not, to help@example.org.
    static func over(_ reading: SupportFake, mail: Bool = true) -> SupportViewModel {
        SupportViewModel(
            reading: reading, mail: MailFake(mail), supportAddress: "help@example.org", subject: "PrestoCV support (1.1, 205)"
        )
    }
}

extension SupportFile {
    static let failedImport = SupportFile(
        text: "App: 1.1 (205)\nSystem: iOS 26.5\nDevice: iPhone\nEvents, newest first (UTC):\n"
            + "2026-12-07 18:42 error import.failed kind=text error=ImportError.tooLarge limit=characters elapsed=12.3ms\n",
        record: .events(1)
    )
    static let empty = SupportFile(text: "App: 1.1 (205)\nSystem: iOS 26.5\nDevice: iPhone\nEvents: none\n", record: .empty)
    static let unreadable = SupportFile(
        text: "App: 1.1 (205)\nSystem: iOS 26.5\nDevice: iPhone\nEvents: the record could not be read\n", record: .unreadable
    )
}

@MainActor
@Suite("Contact support")
struct SupportViewModelTests {

    @Test("The screen loads, then shows the file as it would be sent and what the record held")
    func showsTheFile() async {
        let support = SupportViewModel.over(SupportFake([.failedImport]))
        #expect(support.state == .loading)
        #expect(!support.offersClear)

        await support.load()

        #expect(support.state == .shown)
        #expect(support.file == SupportFile.failedImport.text)
        #expect(support.record == .holdsEvents)
        #expect(support.fileLanguage == "en", "The file is in English inside a screen in the person's language")
    }

    @Test("Clear is offered while the record holds events or cannot be read, and not when it is empty", arguments: [
        (SupportFile.failedImport, SupportRecord.holdsEvents, true), (.unreadable, .unreadable, true), (.empty, .empty, false),
    ])
    func clearIsOfferedWhenThereIsSomethingToEmpty(file: SupportFile, record: SupportRecord, offered: Bool) async {
        let support = SupportViewModel.over(SupportFake([file]))

        await support.load()

        #expect(support.record == record)
        #expect(support.offersClear == offered)
    }

    @Test("Writing without the file is a mail to the address with nothing else, and none when the address makes no link")
    func mailWithoutTheFile() {
        let support = SupportViewModel(
            reading: SupportFake([.empty]), mail: MailFake(true), supportAddress: "help+cv@example.org", subject: "Support"
        )
        let noLink = SupportViewModel(reading: SupportFake([.empty]), mail: MailFake(true), supportAddress: "//help", subject: "Support")

        #expect(support.mailWithoutFile?.absoluteString == "mailto:help+cv@example.org")
        #expect(noLink.mailWithoutFile == nil)
    }

    @Test("Clear empties the record, then shows the file as it now is, and counts the Clear for the view to tell")
    func clearEmptiesTheRecord() async {
        let reading = SupportFake([.failedImport, .empty])
        let support = SupportViewModel.over(reading)
        await support.load()

        await support.clear()

        #expect(reading.clears == 1)
        #expect(support.file == SupportFile.empty.text)
        #expect(support.record == .empty)
        #expect(!support.offersClear)
        #expect(support.cleared == 1)
        #expect(!support.clearFailed)
    }

    @Test("A Clear that fails leaves the file as it was and says so, until the next Clear")
    func aFailedClearSaysSo() async {
        let reading = SupportFake([.failedImport])
        reading.failClear()
        let support = SupportViewModel.over(reading)
        await support.load()

        await support.clear()

        #expect(support.clearFailed)
        #expect(support.file == SupportFile.failedImport.text)
        #expect(support.record == .holdsEvents)
        #expect(support.cleared == 0)
        #expect(reading.reads == 1)
    }

    @Test("A cancelled Clear is neither done nor failed: the file stays, and nothing is told")
    func aCancelledClearSaysNothing() async {
        let reading = SupportFake([.failedImport, .empty])
        reading.cancelClear()
        let support = SupportViewModel.over(reading)
        await support.load()

        await support.clear()

        #expect(!support.clearFailed)
        #expect(support.cleared == 0)
        #expect(support.file == SupportFile.failedImport.text)
        #expect(support.offersClear)
    }

    @Test("Each Clear that fails is counted, so that the view tells each one, and a Clear that works is not one of them")
    func eachFailedClearIsCounted() async {
        let reading = SupportFake([.failedImport])
        reading.failClear()
        let support = SupportViewModel.over(reading)
        await support.load()

        await support.clear()
        await support.clear()

        #expect(support.clearFailures == 2)
        #expect(support.cleared == 0)
    }

    @Test("A Clear is counted once the file shows what it left, so that the view can move the focus to the empty line it shows")
    func aClearIsCountedWhenTheFileShows() async {
        let reading = SupportFake([.failedImport, .empty])
        let support = SupportViewModel.over(reading)
        await support.load()
        await reading.reading.close()

        let clearing = Task { await support.clear() }
        while await reading.reading.waiting < 1 { await Task.yield() }
        #expect(support.cleared == 0)
        await reading.reading.open()
        await clearing.value

        #expect(support.cleared == 1)
        #expect(support.record == .empty)
    }

    @Test("A Clear while one runs does nothing")
    func oneClearAtATime() async throws {
        let reading = SupportFake([.failedImport, .empty])
        let support = SupportViewModel.over(reading)
        await support.load()
        await reading.clearing.close()

        let first = Task { await support.clear() }
        while await reading.clearing.waiting < 1 { await Task.yield() }
        await support.clear()
        await reading.clearing.open()
        await first.value

        #expect(reading.clears == 1)
        #expect(support.cleared == 1)
    }

    @Test("A read that a later one overtook shows nothing: the screen shows the latest file")
    func theLatestReadShows() async throws {
        let reading = SupportFake([.failedImport, .empty])
        let support = SupportViewModel.over(reading)
        await reading.reading.close()

        let older = Task { await support.load() }
        while await reading.reading.waiting < 1 { await Task.yield() }
        let newer = Task { await support.load() }
        while await reading.reading.waiting < 2 { await Task.yield() }
        await reading.reading.releaseNewest()
        await newer.value
        await reading.reading.open()
        await older.value

        #expect(support.file == SupportFile.empty.text)
        #expect(support.record == .empty)
    }
}
