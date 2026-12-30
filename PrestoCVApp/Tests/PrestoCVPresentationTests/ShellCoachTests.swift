import Foundation
import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Testing

/// The coach's chat over the shell (#719): it opens from the ways to start, keeps what is open under it, and hands its
/// CV to the editor, which stores it like any draft.
@MainActor
@Suite("The shell's coach")
struct ShellCoachTests {
    private let editing = Editing()
    private let coach = CoachFake()

    private func shell() -> ShellNavigationModel { editing.shell(coach: coach) }

    private func finished(in shell: ShellNavigationModel) async throws -> CoachChatViewModel {
        #expect(shell.start(at: .coach) == .left)
        let chat = try #require(shell.coach)
        await chat.loadToTheQuestions()
        chat.write("Marta Galli")
        chat.skip(to: "no such question")
        await waitUntil("the CV") { chat.status == .finished }
        return chat
    }

    @Test("the coach is the first way to start where it is offered, and leads to the chat")
    func offered() async {
        let firstRun = Browsing().firstRun(coach: coach, offersScan: true)
        await coach.offerGate.close()
        let loading = Task { await firstRun.load() }
        await waitUntil("the other ways") { firstRun.state == .firstRun }
        #expect(firstRun.entries.first == .importCV, "The other ways do not wait for the answer")

        await coach.offerGate.open()
        await loading.value

        #expect(firstRun.entries.prefix(3) == [.coach, .importCV, .scan])
        guard case .coach? = firstRun.start(.coach) else { Issue.record("no chat"); return }
    }

    @Test("a build that does not offer the coach shows the ways it always had")
    func hidden() async {
        let firstRun = Browsing().firstRun(coach: CoachFake(isOffered: false))
        await firstRun.load()
        #expect(!firstRun.entries.contains(.coach))
    }

    @Test("closing the chat leaves what was open, and the next chat goes on from its answers")
    func closes() async throws {
        let shell = shell()
        let cv = try await editing.storedCV()
        shell.open(.stored(CVReference(id: cv.id)))
        shell.start(at: .coach)
        let chat = try #require(shell.coach)
        shell.start(at: .coach)
        #expect(shell.coach === chat, "One chat shows")
        await chat.loadToTheQuestions()
        await coach.keepGate.close()
        chat.write("Marta Galli")

        shell.closeCoach()
        #expect(shell.coach == nil)
        #expect(shell.selection == CVReference(id: cv.id))
        shell.start(at: .coach)
        let next = try #require(shell.coach)
        let loading = Task { await next.load() }
        await settle()
        #expect(next.status == .loading, "It waits for the answers still being kept")
        await coach.keepGate.open()
        await loading.value
        #expect(next.turns.count == 1)
    }

    @Test("the last answer closes the chat and opens the CV, whose session is kept until the CV is stored")
    func finishes() async throws {
        let shell = shell()
        let chat = try await finished(in: shell)
        let id = try #require(chat.result?.cv.id)

        shell.coachStatusChanged()

        #expect(shell.coach == nil)
        let editor = try #require(shell.editor)
        await editor.load()
        #expect(editor.content.fullName == "Marta Galli")
        await chat.settled()
        #expect(coach.stored.withLock { $0 }.isEmpty)

        shell.deselect()
        await waitUntil("the CV in the store") { await editing.storedName(of: CV(id: id)) == "Marta Galli" }
        await waitUntil("the end of the session") { coach.stored.withLock { $0.contains(id) } }
    }

    @Test("the lines of the trade are read again once the CV is stored, when the coach's record is beside it")
    func readsTheLinesOnceStored() async throws {
        let bank = OfferingFake()
        let shell = editing.shell(coach: coach, bank: bank)
        let chat = try await finished(in: shell)
        let id = try #require(chat.result?.cv.id)
        shell.coachStatusChanged()
        let editor = try #require(shell.editor), page = try #require(shell.readyLines)
        await editor.load()
        await page.load()
        #expect(page.card == nil)
        bank.offers { [coach] job, _ in
            coach.stored.withLock { $0.contains(id) } ? CookLines.offer(CookLines.all(job: job)) : .none
        }
        await editor.saveNow()
        await waitUntil("the card") { page.card != nil }
    }

    @Test("the profile is proposed once the CV is stored, from the answers kept beside it, whose words are the CV's")
    func proposesTheProfileOnceStored() async throws {
        let composing = ComposingFake()
        composing.isRecorded.withLock { $0 = false }
        let shell = editing.shell(coach: coach, composing: composing)
        let chat = try await finished(in: shell)
        shell.coachStatusChanged()
        let editor = try #require(shell.editor), profile = try #require(shell.proposedProfile)
        await editor.load()
        await profile.load()
        #expect(profile.rowLine == nil)
        composing.isRecorded.withLock { $0 = true }
        await editor.saveNow()
        await waitUntil("the row") { profile.rowLine == .toDecide }
        #expect(coach.qualityWhenStored.withLock { $0 } == "en<coach.quality.precision>")
        await chat.settled()
    }

    @Test("a chat that is not finished stays when its status changes")
    func stays() async throws {
        let shell = shell()
        shell.start(at: .coach)
        let chat = try #require(shell.coach)
        await chat.loadToTheQuestions()
        shell.coachStatusChanged()
        #expect(shell.coach === chat)
        #expect(shell.editor == nil)
    }

    @Test("a file opened from another app closes the chat, so that its import shows")
    func openedFile() async throws {
        let shell = shell()
        shell.start(at: .coach)
        shell.receive(file: URL(filePath: "/tmp/cv.pdf"))
        #expect(shell.coach == nil)
        #expect(shell.importer != nil)
    }

    // MARK: The notice of the questions left halfway

    @Test("closing the chat halfway shows the notice once the last answer is kept, and the next chat goes on")
    func remindsOnceClosed() async throws {
        let shell = shell()
        await shell.readReminder()
        #expect(shell.reminder.shown == nil)
        shell.start(at: .coach)
        let chat = try #require(shell.coach)
        await chat.loadToTheQuestions()
        await coach.keepGate.close()
        chat.write("Marta Galli")

        shell.closeCoach()
        await settle()
        #expect(shell.reminder.shown == nil, "The answer is still being kept")
        await coach.keepGate.open()
        await waitUntil("the notice") { shell.reminder.shown == .halfway }

        shell.showCoach()
        let next = try #require(shell.coach)
        await next.load()
        #expect(next.turns.count == 1)
        #expect(next.status == .asking && next.trades == nil, "It never goes back to the search")
    }

    @Test("a chat closed with nothing answered leaves no notice")
    func nothingAnswered() async throws {
        let shell = shell()
        shell.start(at: .coach)
        await shell.coach?.loadToTheQuestions()
        shell.closeCoach()
        await waitUntil("the read") { coach.halfwayReads.withLock { $0 } == 1 }
        await settle()
        #expect(shell.reminder.shown == nil)
    }

    @Test("a finished chat takes the notice away, and none comes while its CV is open and not stored")
    func finishedChat() async throws {
        let shell = shell()
        coach.kept.withLock { $0 = CoachFake.session(over: nil) }
        await shell.readReminder()
        #expect(shell.reminder.shown == .halfway)

        _ = try await finished(in: shell)
        shell.coachStatusChanged()
        #expect(shell.reminder.shown == nil)
        await shell.readReminder()
        await settle()
        #expect(shell.reminder.shown == nil)
    }

    @Test("while the chat shows nothing is read, since it holds the answers")
    func notWhileTheChatShows() async {
        let shell = shell()
        shell.start(at: .coach)
        await shell.readReminder()
        #expect(coach.halfwayReads.withLock { $0 } == 0)
    }

    @Test("deleting waits for the answer still being kept, so that none comes back")
    func deletesTheLastAnswerToo() async throws {
        let shell = shell()
        shell.start(at: .coach)
        let chat = try #require(shell.coach)
        await chat.loadToTheQuestions()
        await coach.keepGate.close()
        chat.write("Marta Galli")
        shell.closeCoach()

        let deleting = Task { await shell.deleteCoachAnswers() }
        await settle()
        await coach.keepGate.open()
        await deleting.value

        #expect(coach.saved.withLock { $0.count } == 1)
        #expect(coach.kept.withLock { $0 } == nil)
        #expect(shell.reminder.outcome == .deleted)
        await settle()
        #expect(shell.reminder.shown == nil)
    }
}
