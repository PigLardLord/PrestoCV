import Observation
import PrestoCVWorkflowPorts

/// What the notice of the coach's questions says (#719).
public enum CoachReminder: Hashable, Sendable {
    /// The person left the questions halfway: they can go on, or delete the answers.
    case halfway
    /// The answers left halfway could not be deleted: they are still there.
    case notDeleted
    /// The answers left halfway cannot be read: the person can start again.
    case unreadable
}

/// How the last deletion ended, for VoiceOver to say.
public enum CoachReminderOutcome: Hashable, Sendable {
    case deleted
    case notDeleted
}

/// The notice "You left the questions unfinished" (#719), over the list and among the ways to start. It shows while a
/// session of the coach is kept that has something left to give. When to read is the shell's, which knows the chat
/// (`ShellNavigationModel.readReminder()`).
@MainActor
@Observable
public final class CoachReminderViewModel {
    /// What the notice says, nil while there is none.
    public private(set) var shown: CoachReminder?
    /// How the last deletion ended, nil until the first and while one runs.
    public private(set) var outcome: CoachReminderOutcome?

    @ObservationIgnored private let coach: any CoachInterviewing
    /// Whether the person hid the notice of answers that cannot be read, for this launch.
    @ObservationIgnored private var hidesUnreadable = false
    /// Counts what changes the notice: a read that ends after a newer change shows nothing.
    @ObservationIgnored private var generation = 0
    /// Counts what ends the notice: clearing it, a deletion, the chat opening. A read that found answers it cannot read
    /// says so even after a newer read, unless one of these came in between.
    @ObservationIgnored private var endings = 0
    /// How many deletions run now.
    @ObservationIgnored private var deletions = 0

    public init(coach: any CoachInterviewing) {
        self.coach = coach
    }

    /// Looks whether a session is left halfway. Answers that cannot be read stay said until the person hides it or
    /// opens the chat: the store sets a damaged file aside as it reads it, so a later read finds none. While a
    /// deletion runs nothing is read: a read would find the answers about to go, and the deletion says what shows.
    func read() async {
        guard deletions == 0 else { return }
        generation += 1
        let mine = generation
        let begunAfter = endings
        do {
            let isLeft = try await coach.isLeftHalfway()
            guard mine == generation else { return }
            if isLeft {
                shown = .halfway
            } else if shown != .unreadable {
                shown = nil
            }
        } catch {
            // Said whatever a newer read finds: this one set the damaged file aside, and the newer finds none
            guard begunAfter == endings else { return }
            shown = hidesUnreadable ? nil : .unreadable
        }
    }

    /// Deletes the answers, on the person's word.
    func delete() async {
        generation += 1
        let mine = generation
        endings += 1
        deletions += 1
        defer { deletions -= 1 }
        outcome = nil
        do {
            try await coach.discard()
            outcome = .deleted
        } catch {
            outcome = .notDeleted
        }
        guard mine == generation else { return }
        shown = outcome == .deleted ? nil : .notDeleted
    }

    /// Hides the notice of answers that cannot be read, for this launch.
    public func hide() {
        guard shown == .unreadable else { return }
        hidesUnreadable = true
        clear()
    }

    /// The chat opened: it goes on with the answers, or says itself that they cannot be read.
    func chatOpened() {
        endings += 1
        if shown == .unreadable { clear() }
    }

    /// Takes the notice away, and lets no read that still runs bring it back.
    func clear() {
        generation += 1
        endings += 1
        shown = nil
    }
}
