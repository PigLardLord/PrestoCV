import Foundation
import Synchronization
import Testing
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// The support port with files given in turn: each `file()` gives the next, and the last again once they run out. It
/// counts the clears and fails them when told to.
final class SupportFake: SupportFileReading {
    struct ClearFailed: Error {}
    private struct State {
        var files: [SupportFile]
        var reads = 0
        var clears = 0
        var failsClear = false
    }

    private let state: Mutex<State>
    /// Holds each `file()` call while closed
    let reading = Gate()
    /// Holds each `clear()` call while closed
    let clearing = Gate()

    init(_ files: [SupportFile]) {
        state = Mutex(State(files: files))
    }

    var reads: Int { state.withLock { $0.reads } }
    var clears: Int { state.withLock { $0.clears } }

    func failClear() { state.withLock { $0.failsClear = true } }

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
        let support = SupportViewModel(reading: SupportFake([.failedImport]), supportAddress: "help@example.org")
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
        let support = SupportViewModel(reading: SupportFake([file]), supportAddress: "help@example.org")

        await support.load()

        #expect(support.record == record)
        #expect(support.offersClear == offered)
    }

    @Test("Writing without the file is a mail to the address with nothing else, and none when the address makes no link")
    func mailWithoutTheFile() {
        let support = SupportViewModel(reading: SupportFake([.empty]), supportAddress: "help+cv@example.org")
        let noLink = SupportViewModel(reading: SupportFake([.empty]), supportAddress: "//help")

        #expect(support.mailWithoutFile?.absoluteString == "mailto:help+cv@example.org")
        #expect(noLink.mailWithoutFile == nil)
    }

    @Test("Clear empties the record, then shows the file as it now is, and counts the Clear for the view to tell")
    func clearEmptiesTheRecord() async {
        let reading = SupportFake([.failedImport, .empty])
        let support = SupportViewModel(reading: reading, supportAddress: "help@example.org")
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
        let support = SupportViewModel(reading: reading, supportAddress: "help@example.org")
        await support.load()

        await support.clear()

        #expect(support.clearFailed)
        #expect(support.file == SupportFile.failedImport.text)
        #expect(support.record == .holdsEvents)
        #expect(support.cleared == 0)
        #expect(reading.reads == 1)
    }

    @Test("Each Clear that fails is counted, so that the view tells each one, and a Clear that works is not one of them")
    func eachFailedClearIsCounted() async {
        let reading = SupportFake([.failedImport])
        reading.failClear()
        let support = SupportViewModel(reading: reading, supportAddress: "help@example.org")
        await support.load()

        await support.clear()
        await support.clear()

        #expect(support.clearFailures == 2)
        #expect(support.cleared == 0)
    }

    @Test("A Clear is counted once the file shows what it left, so that the view can move the focus to the empty line it shows")
    func aClearIsCountedWhenTheFileShows() async {
        let reading = SupportFake([.failedImport, .empty])
        let support = SupportViewModel(reading: reading, supportAddress: "help@example.org")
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
        let support = SupportViewModel(reading: reading, supportAddress: "help@example.org")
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
        let support = SupportViewModel(reading: reading, supportAddress: "help@example.org")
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
