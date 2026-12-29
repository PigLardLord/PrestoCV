internal import PrestoCVDomain
import PrestoCVWorkflowPorts
internal import TradeCVs

/// The refresh of the ready lines that a start of the coach asks for (#868; ADR 0048, section 5): once for the language
/// of the chat's CV, beside the chat, which never waits for it. It runs only while the chat is on screen and the app in
/// front: the app leaving the foreground cuts it short, and it starts again when the app is back. It shows nothing.
@MainActor
final class CoachLinesRefresh {
    /// What the chat's CV is written in, and its market when a session already has it.
    private struct Start: Equatable {
        let language: ExportLanguage
        let market: Market?
    }

    private let coach: any CoachInterviewing
    private var changed: (@MainActor () async -> Void)?
    /// The last start asked for, and whether its refresh ended.
    private var start: Start?
    private var isDone = false
    private var isInFront = true
    private var isOver = false
    /// The refresh going on, with the reading that follows it; nil when none does.
    private(set) var running: Task<Void, Never>?

    init(coach: any CoachInterviewing) { self.coach = coach }

    /// The chat starts, or goes on, in a language. The same language again asks for nothing. `changed` hears that a
    /// refresh ended, and that the lines may be others now. One cut short is not heard: the next one is.
    func begin(in language: ExportLanguage, market: Market?, changed: @escaping @MainActor () async -> Void) {
        guard start?.language != language else { return }
        cutShort()
        start = Start(language: language, market: market)
        self.changed = changed
        isDone = false
        run()
    }

    func sceneChanged(isActive: Bool) {
        isInFront = isActive
        if isActive { run() } else { cutShort() }
    }

    /// The chat closed: nothing is asked for after it.
    func end() {
        isOver = true
        cutShort()
    }

    private func cutShort() {
        running?.cancel()
        running = nil
    }

    private func run() {
        guard isInFront, !isOver, !isDone, running == nil, let start else { return }
        running = Task { [coach] in
            let wasAsked = await coach.refreshLines(for: start.language.language, market: start.market)
            guard !Task.isCancelled else { return }
            running = nil
            isDone = true
            if wasAsked { await changed?() }
        }
    }
}
