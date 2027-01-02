import PrestoCVCoreTestSupport
import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Synchronization
import Testing
import TradeCVs
import TradeCoach

/// When the coach's chat asks for the ready lines of our site (#868; ADR 0048, section 5): at its start, while it is on
/// screen and the app in front, and never before or after.
@MainActor
@Suite("The coach's chat and the refresh of its lines")
struct CoachLinesRefreshTests {
    private let editing = Editing()
    private let coach = CoachFake(trades: TradesFake([
        TradeEntry(trade: "cook", names: TradeNames(shown: "Cook", aliases: []), isCurated: true)
    ]))
    private var asked: [CoachFake.LinesRefresh] { coach.refreshes.withLock { $0 } }
    private var cutShort: Int { coach.cutShort.withLock { $0 } }

    /// The chat of a shell, loaded, with its refresh held.
    private func opened() async throws -> (shell: ShellNavigationModel, chat: CoachChatViewModel) {
        await coach.refreshGate.close()
        let shell = editing.shell(coach: coach)
        shell.showCoach()
        let chat = try #require(shell.coach)
        await chat.load()
        await waitUntil("the refresh") { await coach.refreshGate.waiting == 1 }
        return (shell, chat)
    }

    @Test("Nothing is asked for before the chat starts, whatever else the app does")
    func notBefore() async {
        let shell = editing.shell(coach: coach)
        shell.sceneChanged(isActive: true)
        await shell.readReminder()
        _ = coach.chat()
        #expect(asked.isEmpty)
    }

    @Test("A new chat refreshes the market of its language once, and does not wait for it")
    func newChat() async throws {
        let (_, chat) = try await opened()
        #expect(chat.status == .choosingTrade)
        chat.trades?.goOnWithoutATrade()
        #expect(chat.status == .asking)
        chat.changeTrade()
        await coach.refreshGate.open()
        await waitUntil("the reading") { coach.trades.readings.withLock { $0 } == 1 }
        #expect(asked == [CoachFake.LinesRefresh(language: "en", market: nil)])
    }

    @Test("A chat gone on with refreshes the market its session has")
    func resumed() async throws {
        let kept = try coach.applying(.answer(.text("Marta Galli")), to: CoachFake.session(over: nil))
        coach.kept.withLock { $0 = kept }
        let (_, chat) = try await opened()
        #expect(chat.status == .asking)
        #expect(asked == [CoachFake.LinesRefresh(language: "en", market: .italy)])
        await coach.refreshGate.open()
    }

    @Test("A chat whose CV changes language asks for the lines of the new one, in place of those of the one before")
    func anotherLanguage() async throws {
        let italian = CoachLanguage(language: .preferred(["it"]), country: "IT")
        let english = CoachLanguage(language: .preferred(["en"]), country: "GB")
        let chat = CoachChatViewModel(
            coach: coach, language: english.language, languages: [english, italian],
            makeTrades: { [trades = coach.trades] _ in trades }, words: { key, _ in key }, ready: {},
            clock: ManualClock(), pause: .seconds(1))
        await coach.refreshGate.close()
        await chat.load()
        #expect(asked.isEmpty, "The language is not chosen yet")
        chat.pick(english)
        await waitUntil("the first refresh") { asked.count == 1 }
        let first = try #require(chat.lines.running)
        chat.trades?.goOnWithoutATrade()
        chat.changeLanguage()
        chat.pick(italian)
        try await #require(chat.translating).value
        await coach.refreshGate.open()
        await first.value
        await waitUntil("the second refresh") { asked.count == 2 }
        #expect(asked == [
            CoachFake.LinesRefresh(language: "en", market: nil),
            CoachFake.LinesRefresh(language: "it", market: .italy),
        ])
        #expect(cutShort == 1)
    }

    @Test("When a refresh ends, the trades shown stay and the bank is read again for the next search")
    func linesArrive() async throws {
        let (_, chat) = try await opened()
        await waitUntil("the trades") { chat.trades?.state == .common }
        let searches = coach.trades.asked.withLock { $0.count }
        await coach.refreshGate.open()
        await waitUntil("the reading") { coach.trades.readings.withLock { $0 } == 1 }
        #expect(coach.trades.asked.withLock { $0.count } == searches, "No search the person did not make")
    }

    @Test("A bank with no updates is not read again, and is asked once")
    func noUpdates() async throws {
        coach.hasUpdates.withLock { $0 = false }
        let (shell, chat) = try await opened()
        let refresh = try #require(chat.lines.running)
        await coach.refreshGate.open()
        await refresh.value
        shell.sceneChanged(isActive: true)
        #expect(chat.lines.running == nil)
        #expect(asked.count == 1)
        #expect(coach.trades.readings.withLock { $0 } == 0)
    }

    @Test("The app leaving the foreground cuts the refresh short, and it starts again when the app is back")
    func foreground() async throws {
        let (shell, chat) = try await opened()
        let refresh = try #require(chat.lines.running)
        shell.sceneChanged(isActive: false)
        await coach.refreshGate.releaseAll()
        await refresh.value
        #expect(cutShort == 1)
        #expect(coach.trades.readings.withLock { $0 } == 0)
        #expect(asked.count == 1)

        shell.sceneChanged(isActive: true)
        await waitUntil("the second refresh") { asked.count == 2 }
        await coach.refreshGate.open()
        await waitUntil("the reading") { coach.trades.readings.withLock { $0 } == 1 }
    }

    @Test("Closing the chat cuts the refresh short, and nothing asks for another")
    func closing() async throws {
        let (shell, chat) = try await opened()
        let refresh = try #require(chat.lines.running)
        shell.closeCoach()
        await coach.refreshGate.open()
        await refresh.value
        #expect(cutShort == 1)
        chat.sceneChanged(isActive: false)
        chat.sceneChanged(isActive: true)
        #expect(chat.lines.running == nil)
        #expect(asked.count == 1)
    }

    @Test("A chat that loads while the app is not in front asks for nothing until the app is back")
    func loadedInTheBackground() async throws {
        let shell = editing.shell(coach: coach)
        shell.showCoach()
        let chat = try #require(shell.coach)
        shell.sceneChanged(isActive: false)
        await chat.load()
        #expect(chat.lines.running == nil)
        #expect(asked.isEmpty)
        shell.sceneChanged(isActive: true)
        await waitUntil("the refresh") { asked.count == 1 }
    }

    @Test("A chat closed before it could start asks for nothing")
    func closedBeforeItStarts() async throws {
        let shell = editing.shell(coach: coach)
        shell.showCoach()
        let chat = try #require(shell.coach)
        shell.closeCoach()
        await chat.load()
        #expect(chat.lines.running == nil)
        #expect(asked.isEmpty)
    }
}
