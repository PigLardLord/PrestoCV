#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import SwiftUI
import Testing

/// The notice of the coach's questions left halfway (#719), on the welcome and over the list.
@MainActor
@Suite("The notice of the questions left halfway", .keyboardToItself)
struct CoachReminderViewTests {
    private let title = String(localized: "coach.unfinished.title")
    private let resume = String(localized: "coach.unfinished.resume")
    private let delete = String(localized: "coach.unfinished.delete.confirm")

    @Test("On the welcome it stands before the ways to start, and Resume goes on from the answers")
    func resumesFromTheWelcome() async throws {
        try await ShellInProcess.show([]) { app in
            try await leaveHalfway(app)
            let coach = String(localized: "start.coach")
            #expect(app.screen.frame(of: title).maxY <= app.screen.frame(of: coach).minY)
            #expect(app.screen.frame(of: resume).height >= TapTarget.minimumHeight)

            try app.screen.tap(resume)
            try await app.screen.wait("The chat goes on") { app.shell.coach?.status == .asking }
            #expect(app.shell.coach?.turns.first?.reply == .texts([.words("Marta Blu")]))
            #expect(app.shell.coach?.trades == nil, "It never goes back to the search")
        }
    }

    @Test("Over the list, Delete asks first, then the notice goes with the answers")
    func deletesFromTheList() async throws {
        try await ShellInProcess.show([.foreman]) { app in
            try await app.screen.wait(for: "Site Foreman")
            try await leaveHalfway(app)
            try app.screen.tap(delete)
            try await app.screen.waitToBeAsked(String(localized: "coach.unfinished.delete.title"))
            #expect(app.shell.reminder.shown == .halfway, "Nothing is deleted before the answer")

            try await app.screen.answer(delete)
            try await app.screen.wait("The notice goes") { !app.screen.shows(title) }
            app.shell.showCoach()
            try await app.screen.wait("The chat starts from nothing") { app.shell.coach?.status == .choosingLanguage }
            #expect(app.shell.coach?.turns.isEmpty == true)
        }
    }

    @Test("An App Store install shows none, whatever is kept")
    func hiddenInTheAppStore() async throws {
        let storage = "coach-\(UUID())"
        try await ShellInProcess.show([], storage: storage) { app in try await leaveHalfway(app) }
        let production = ["-PrestoCVNextDistribution", "production"]
        try await ShellInProcess.show([], storage: storage, arguments: production) { app in
            try await app.screen.wait(for: String(localized: "start.blank"))
            await app.shell.readReminder()
            try await app.screen.stays("No notice shows") { !app.screen.shows(title) }
        }
    }

    @Test("At the largest text its words and its buttons stay inside the phone's width")
    func largestText() async throws {
        try await ShellInProcess.show([], in: .phoneAtTheLargestText) { app in
            try await leaveHalfway(app)
            for piece in [title, resume, delete] {
                let frame = app.screen.frame(of: piece)
                #expect(
                    frame.minX >= 0 && frame.maxX <= ScreenShape.phoneAtTheLargestText.width && frame.width > 0,
                    "\(piece): \(frame)")
            }
        }
    }

    // MARK: Helpers

    /// Answers the coach's first question, closes the chat and waits for the notice.
    private func leaveHalfway(_ app: ShellInProcess) async throws {
        app.shell.showCoach()
        try await app.screen.wait("The chat is read") { app.shell.coach.map { $0.status != .loading } ?? false }
        let chat = try #require(app.shell.coach)
        try await app.pickTheLanguage()
        chat.trades?.goOnWithoutATrade()
        #expect(chat.status == .asking)
        chat.text = "Marta Blu"
        chat.sendText()
        app.shell.closeCoach()
        try await app.screen.wait("The chat is closed") {
            app.shell.coach == nil && !app.screen.shows(String(localized: "coach.skip"))
        }
        try await app.screen.wait(for: title)
    }
}
#endif
