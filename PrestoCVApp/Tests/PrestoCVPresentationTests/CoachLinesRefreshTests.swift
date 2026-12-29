import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Synchronization
import Testing
import TradeCoach

/// When the coach's chat asks for the ready lines of our site (#868; ADR 0048, section 5): at its start, while it is on
/// screen and the app in front, and never before or after.
@MainActor
@Suite("The coach's chat and the refresh of its lines")
struct CoachLinesRefreshTests {
    private let editing = Editing()
    private let coach = CoachFake()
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

    @Test("When a refresh ends, the trades shown stay and the bank is read again for the next search")
    func linesArrive() async throws {
        let (_, chat) = try await opened()
        await waitUntil("the trades") { chat.trades?.state == .nothingToSearch }
        let searches = coach.trades.asked.withLock { $0.count }
        await coach.refreshGate.open()
        await waitUntil("the reading") { coach.trades.readings.withLock { $0 } == 1 }
        #expect(coach.trades.asked.withLock { $0.count } == searches, "No search the person did not make")
    }

    @Test("A bank with no updates is not read again, and is asked once")
    func noUpdates() async throws {
        coach.hasUpdates.withLock { $0 = false }
        let (shell, _) = try await opened()
        await coach.refreshGate.open()
        await waitUntil("the refresh") { await coach.refreshGate.waiting == 0 }
        // The refresh ended once coming back to the front asks for no other
        for _ in 0..<100 { await Task.yield() }
        shell.sceneChanged(isActive: true)
        for _ in 0..<100 { await Task.yield() }
        #expect(asked.count == 1)
        #expect(coach.trades.readings.withLock { $0 } == 0)
    }

    @Test("The app leaving the foreground cuts the refresh short, and it starts again when the app is back")
    func foreground() async throws {
        let (shell, _) = try await opened()
        shell.sceneChanged(isActive: false)
        await coach.refreshGate.releaseAll()
        await waitUntil("the end") { cutShort == 1 }
        // The answer of the refresh cut short comes back to the chat, which leaves it
        for _ in 0..<100 { await Task.yield() }
        #expect(coach.trades.readings.withLock { $0 } == 0)
        #expect(asked.count == 1)

        shell.sceneChanged(isActive: true)
        await waitUntil("the second refresh") { asked.count == 2 }
        await coach.refreshGate.open()
        await waitUntil("the reading") { coach.trades.readings.withLock { $0 } == 1 }
    }

    @Test("Closing the chat cuts the refresh short, and nothing asks for another")
    func closing() async throws {
        let (shell, _) = try await opened()
        shell.closeCoach()
        await coach.refreshGate.open()
        await waitUntil("the end") { cutShort == 1 }
        shell.sceneChanged(isActive: false)
        shell.sceneChanged(isActive: true)
        for _ in 0..<100 { await Task.yield() }
        #expect(asked.count == 1)
    }

    @Test("A chat that loads while the app is not in front asks for nothing until the app is back")
    func loadedInTheBackground() async throws {
        let shell = editing.shell(coach: coach)
        shell.showCoach()
        let chat = try #require(shell.coach)
        shell.sceneChanged(isActive: false)
        await chat.load()
        for _ in 0..<100 { await Task.yield() }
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
        for _ in 0..<100 { await Task.yield() }
        #expect(asked.isEmpty)
    }
}
