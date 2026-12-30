@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Testing

/// The notice of the questions left halfway (#719): when it shows, and what deleting the answers says.
@MainActor
@Suite("The notice of the coach's questions left halfway")
struct CoachReminderTests {
    private let coach = CoachFake()

    private func leaveHalfway() { coach.kept.withLock { $0 = CoachFake.session(over: nil) } }

    @Test("it shows while a session is kept, and none shows without one")
    func shows() async {
        let reminder = coach.reminder()
        await reminder.read()
        #expect(reminder.shown == nil)

        leaveHalfway()
        await reminder.read()
        #expect(reminder.shown == .halfway)

        coach.kept.withLock { $0 = nil }
        await reminder.read()
        #expect(reminder.shown == nil)
    }

    @Test("deleting removes the session, takes the notice away and says so")
    func deletes() async {
        leaveHalfway()
        let reminder = coach.reminder()
        await reminder.read()
        await reminder.delete()
        #expect(coach.kept.withLock { $0 } == nil)
        #expect(reminder.shown == nil)
        #expect(reminder.outcome == .deleted)
    }

    @Test("a look at the answers while they are being deleted does not bring the notice back", arguments: [false, true])
    func readWhileDeleting(fails: Bool) async {
        leaveHalfway()
        coach.discardError.withLock { $0 = fails ? .writeFailed : nil }
        let reminder = coach.reminder()
        await reminder.read()
        await coach.discardGate.close()
        let deleting = Task { await reminder.delete() }
        await waitUntil("the deletion") { await coach.discardGate.waiting == 1 }

        await reminder.read()
        await coach.discardGate.open()
        await deleting.value

        #expect(reminder.shown == (fails ? .notDeleted : nil))
        #expect(reminder.outcome == (fails ? .notDeleted : .deleted))
    }

    @Test("answers that could not be deleted keep the notice, which says so, and can be deleted again")
    func notDeleted() async {
        leaveHalfway()
        coach.discardError.withLock { $0 = .writeFailed }
        let reminder = coach.reminder()
        await reminder.read()
        await reminder.delete()
        #expect(reminder.shown == .notDeleted)
        #expect(reminder.outcome == .notDeleted)

        coach.discardError.withLock { $0 = nil }
        await reminder.delete()
        #expect(reminder.shown == nil)
        #expect(reminder.outcome == .deleted)
    }

    @Test("answers that cannot be read are said so until the person hides it or opens the chat")
    func unreadable() async {
        coach.beginError.withLock { $0 = .corrupt(quarantined: true) }
        let reminder = coach.reminder()
        await reminder.read()
        #expect(reminder.shown == .unreadable)

        // The damaged file was set aside: the next read finds none
        coach.beginError.withLock { $0 = nil }
        await reminder.read()
        #expect(reminder.shown == .unreadable, "The person was not told yet")
        reminder.chatOpened()
        #expect(reminder.shown == nil)

        coach.beginError.withLock { $0 = .unreadable }
        await reminder.read()
        reminder.hide()
        #expect(reminder.shown == nil)
        await reminder.read()
        #expect(reminder.shown == nil, "Hidden for this launch")
    }

    @Test("a read that ends after the notice was cleared shows nothing")
    func lateRead() async {
        leaveHalfway()
        let reminder = coach.reminder()
        await coach.halfwayGate.close()
        let reading = Task { await reminder.read() }
        await waitUntil("the read") { coach.halfwayReads.withLock { $0 } == 1 }
        reminder.clear()
        await coach.halfwayGate.open()
        await reading.value
        #expect(reminder.shown == nil)
    }

    /// Starts a read that finds a damaged file, and holds its answer until the gate opens.
    private func heldFailure(of reminder: CoachReminderViewModel) async -> Task<Void, Never> {
        coach.beginError.withLock { $0 = .corrupt(quarantined: true) }
        await coach.halfwayGate.close()
        let reading = Task { await reminder.read() }
        await waitUntil("the read") { coach.halfwayReads.withLock { $0 } == 1 }
        // The damaged file was set aside: the next read finds none
        coach.beginError.withLock { $0 = nil }
        return reading
    }

    @Test("a damaged file found by a read that a newer one overtook is said all the same")
    func overtakenFailure() async {
        let reminder = coach.reminder()
        let first = await heldFailure(of: reminder)
        let second = Task { await reminder.read() }
        await waitUntil("the newer read") { coach.halfwayReads.withLock { $0 } == 2 }
        await coach.halfwayGate.open()
        await first.value
        await second.value
        #expect(reminder.shown == .unreadable)
    }

    @Test("a damaged file found by a read is not said once the notice was cleared, deleted or the chat opened",
          arguments: ["clear", "delete", "chat"])
    func endedFailure(by end: String) async {
        let reminder = coach.reminder()
        let reading = await heldFailure(of: reminder)
        switch end {
        case "clear": reminder.clear()
        case "delete": await reminder.delete()
        default: reminder.chatOpened()
        }
        await coach.halfwayGate.open()
        await reading.value
        #expect(reminder.shown == nil)
    }

    @Test("a fact to know is information, a failure is a problem")
    func tones() {
        #expect(CoachReminder.halfway.tone == .information)
        #expect(CoachReminder.notDeleted.tone == .problem)
        #expect(CoachReminder.unreadable.tone == .problem)
    }
}
