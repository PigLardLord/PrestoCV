#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import SwiftUI
import Testing

/// The coach's chat on the screen (#719), from the welcome: the answers are written, tapped and sent as a person does.
@MainActor
@Suite("The coach's chat", .keyboardToItself)
struct CoachChatViewTests {
    /// No trade to search, whatever the app bundles for the market the tests run in
    private static let noTrades = ["-PrestoCVNextTrades", "empty"]
    private let name = String(localized: "coach.question.name")
    private let trade = String(localized: "coach.question.ownTrade")
    private let years = String(localized: "coach.question.years")
    private let send = String(localized: "coach.send")
    private let skip = String(localized: "coach.skip")
    private let close = String(localized: "coach.close")
    private let footnote = String(localized: "coach.footnote")

    @Test("The first question has the keyboard, and the answer sent stands above the next question")
    func firstAnswer() async throws {
        try await ShellInProcess.show([], arguments: Self.noTrades) { app in
            let chat = try await open(in: app)
            #expect(app.screen.shows(name))
            #expect(!app.screen.isEnabled(send), "Nothing is written")
            try app.screen.type("Marta Blu", into: name)
            try await app.screen.wait("Send is ready") { app.screen.isEnabled(send) }
            try app.screen.tap(send)
            try await app.screen.wait(for: trade)
            try await app.screen.wait("The answer stays in sight") { app.screen.shows("Marta Blu") }
            #expect(chat.turns.count == 1 && chat.text.isEmpty)
            try await app.screen.wait("The next field has the cursor") { app.screen.hasTheCursor(trade) }
        }
    }

    @Test("The return key sends the answer, with no line break in it")
    func returnSends() async throws {
        try await ShellInProcess.show([], arguments: Self.noTrades) { app in
            let chat = try await open(in: app)
            try app.screen.type("Marta Blu", into: name)
            try await app.screen.wait("The text is written") { chat.text == "Marta Blu" }
            try app.screen.typeReturn(into: name)
            try await app.screen.wait(for: trade)
            #expect(chat.turns.first?.reply == .texts([.words("Marta Blu")]))
        }
    }

    @Test("A list pasted in what the person does stays a list, and the return key still sends it")
    func pastedList() async throws {
        try await ShellInProcess.show([], arguments: Self.noTrades) { app in
            let chat = try await open(in: app)
            try await skipTo("coach.question.jobTasks", chat, in: app)
            let tasks = try #require(chat.question).words(in: .current).words(in: .current)
            try await app.screen.wait("The field has the cursor") { app.screen.hasTheCursor(tasks) }
            let list = "- Saldo telai\n- Controllo i giunti"
            try app.screen.type(list, into: tasks)
            try await app.screen.wait("The list is written") {
                chat.text == list && app.screen.text(in: tasks) == list
            }
            try app.screen.typeReturn(into: tasks)
            try await app.screen.wait("The list is sent") { chat.turns.last?.reply == .texts([.words(list)]) }
        }
    }

    @Test("A number that is none keeps the text, with the reason as the field's note")
    func wrongNumber() async throws {
        try await ShellInProcess.show([], arguments: Self.noTrades) { app in
            let chat = try await open(in: app)
            try await skipTo("coach.question.years", chat, in: app)
            chat.text = "tanti"
            try await app.screen.wait("Send is ready") { app.screen.isEnabled(send) }
            try app.screen.tap(send)
            try await app.screen.wait("The answer is refused") { chat.problem == .notANumber }
            #expect(chat.text == "tanti" && app.screen.shows(years))
            try await app.screen.waitForNote(String(localized: "coach.problem.notANumber"))
        }
    }

    @Test("Yes and no are answered with a tap, and a question that is skipped says so")
    func yesAndSkip() async throws {
        try await ShellInProcess.show([], arguments: Self.noTrades) { app in
            let chat = try await open(in: app)
            try await skipTo("coach.question.stillThere", chat, in: app)
            #expect(app.screen.shows(String(localized: "coach.skipped")))
            let yes = String(localized: "coach.yes")
            try await app.screen.wait(for: yes)
            #expect(app.screen.frame(of: yes).height >= TapTarget.minimumHeight)
            #expect(!app.screen.shows(send), "Nothing to write")
            #expect(!app.screen.shows(footnote), "It is about what is written")
            try app.screen.tap(yes)
            try await app.screen.wait("The answer is taken") { chat.turns.last?.reply == .yes }
        }
    }

    @Test("Several qualities are chosen with a tap and sent together")
    func qualities() async throws {
        try await ShellInProcess.show([], arguments: Self.noTrades) { app in
            let chat = try await open(in: app)
            try await skipTo("coach.question.qualities", chat, in: app)
            let precision = String(localized: "coach.quality.precision")
            let teamwork = String(localized: "coach.quality.teamwork")
            try await app.screen.wait(for: precision)
            try app.screen.tap(precision)
            try app.screen.tap(teamwork)
            try await app.screen.wait("Both are chosen") {
                app.screen.isSelected(precision) && app.screen.isSelected(teamwork)
            }
            try await app.screen.wait("Send is ready") { app.screen.isEnabled(send) }
            try app.screen.tap(send)
            try await app.screen.wait("Both are sent") {
                chat.turns.last?.reply == .texts([.key("coach.quality.precision"), .key("coach.quality.teamwork")])
            }
        }
    }

    @Test("Words of one's own among several qualities keep the cursor in the field, for the next ones")
    func ownQualities() async throws {
        try await ShellInProcess.show([], arguments: Self.noTrades) { app in
            let chat = try await open(in: app)
            try await skipTo("coach.question.qualities", chat, in: app)
            let qualities = String(localized: "coach.question.qualities")
            try await app.screen.wait("The field is there") { app.screen.text(in: qualities) != nil }
            #expect(!app.screen.hasTheCursor(qualities), "The choices come first")
            try app.screen.type("Ordine", into: qualities)
            try await app.screen.wait("The words are written") { chat.text == "Ordine" }
            try app.screen.typeReturn(into: qualities)
            try await app.screen.wait("The words are among the choices") { app.screen.isSelected("Ordine") }
            try await app.screen.wait("The cursor is still there") { app.screen.hasTheCursor(qualities) }
        }
    }

    @Test("An address with a mistake is said with its field, and what was typed stays")
    func wrongAddress() async throws {
        try await ShellInProcess.show([], arguments: Self.noTrades) { app in
            let chat = try await open(in: app)
            try await skipTo("coach.question.email", chat, in: app)
            chat.text = "marta@example"
            try await app.screen.wait("Send is ready") { app.screen.isEnabled(send) }
            try app.screen.tap(send)
            try await app.screen.waitForNote(String(localized: "coach.problem.notAnEmail"))
            #expect(app.screen.text(in: String(localized: "coach.question.email")) == "marta@example")
        }
    }

    @Test("Answers that cannot be kept are said beside the question asked, and the chat goes on")
    func notKept() async throws {
        try await showWithNoRoomToKeep(in: .phone) { app, chat in
            try await skipTo("coach.question.stillThere", chat, in: app)
            try await app.screen.wait("The notice stands above the question, in sight") {
                let said = app.screen.frame(of: notKeptNotice)
                let asked = app.screen.frame(of: String(localized: "coach.question.stillThere"))
                return said.height > 0 && said.minY >= 0 && said.maxY <= asked.minY
            }
        }
    }

    @Test("At the largest text the chat goes up to the notice that answers are not kept, and stays there")
    func notKeptAtTheLargestText() async throws {
        try await showWithNoRoomToKeep(in: Self.smallAtTheLargestText) { app, chat in
            try await skipTo("coach.question.ownTrade", chat, in: app)
            try await app.screen.wait("The notice starts in sight: \(app.screen.frame(of: notKeptNotice))") {
                app.screen.hasTheCursor(trade) && isInSightFromItsStart(notKeptNotice, in: app)
            }
            // The keyboard that rises after the notice takes room from the chat: here the window gets shorter instead
            app.screen.window.frame.size.height -= 150
            try await app.screen.stays("The notice stays in sight") { isInSightFromItsStart(notKeptNotice, in: app) }
        }
    }

    @Test("The X closes the chat, and the same way in goes on from the question left open")
    func goesOn() async throws {
        try await ShellInProcess.show([], arguments: Self.noTrades) { app in
            _ = try await open(in: app)
            try app.screen.type("Marta Blu", into: name)
            try await app.screen.wait("Send is ready") { app.screen.isEnabled(send) }
            try app.screen.tap(send)
            try await app.screen.wait(for: trade)
            try app.screen.tap(close)
            try await app.screen.wait("The chat is closed") { app.shell.coach == nil && !app.screen.shows(trade) }
            let again = try await open(in: app)
            #expect(again.turns.count == 1)
            try await app.screen.wait(for: trade)
            #expect(app.screen.shows("Marta Blu"))
        }
    }

    @Test("At the largest text the question, the answers and the button stay inside the phone's width")
    func largestText() async throws {
        try await ShellInProcess.show([], arguments: Self.noTrades, in: .phoneAtTheLargestText) { app in
            let chat = try await open(in: app)
            try await skipTo("coach.question.qualities", chat, in: app)
            let width = ScreenShape.phoneAtTheLargestText.width
            let quality = String(localized: "coach.quality.calm-in-emergencies")
            try await app.screen.wait(for: quality)
            for piece in [String(localized: "coach.question.qualities"), quality, send, skip] {
                let frame = app.screen.frame(of: piece)
                #expect(frame.minX >= 0 && frame.maxX <= width && frame.width > 0, "\(piece): \(frame)")
            }
        }
    }

    @Test("At the largest text a question taller than the room is read from its first line, a chat taken up again too")
    func tallQuestion() async throws {
        try await ShellInProcess.show([], arguments: Self.noTrades, in: Self.smallAtTheLargestText) { app in
            let chat = try await open(in: app)
            try await skipTo("coach.question.qualities", chat, in: app)
            let qualities = String(localized: "coach.question.qualities")
            try await app.screen.wait("The question starts in sight") { isInSightFromItsStart(qualities, in: app) }
            try app.screen.tap(close)
            try await app.screen.wait("The chat is closed") { app.shell.coach == nil }
            _ = try await open(in: app)
            try await app.screen.wait(for: qualities)
            try await app.screen.wait("The question starts in sight again") { isInSightFromItsStart(qualities, in: app) }
        }
    }

    @Test("The line on what becomes of the answers stands in the bar, and among the messages at the largest text",
          arguments: [false, true])
    func footnotePlace(atTheLargestText isLargest: Bool) async throws {
        let shape: ScreenShape = isLargest ? .phoneAtTheLargestText : .phone
        try await ShellInProcess.show([], arguments: Self.noTrades, in: shape) { app in
            let chat = try await open(in: app)
            #expect(app.screen.shows(footnote))
            try await skipTo("coach.question.years", chat, in: app)
            let line = app.screen.frame(of: footnote)
            let asked = app.screen.frame(of: years)
            #expect(line.height > 0)
            #expect(isLargest ? line.maxY <= asked.minY : line.minY >= asked.maxY, "\(line) and \(asked)")
        }
    }

    // MARK: Changing an answer

    @Test("A tap on an answer opens it again with its words, and the new one takes its place")
    func changesAnAnswer() async throws {
        try await ShellInProcess.show([], arguments: Self.noTrades) { app in
            let chat = try await openAndAnswerTheName(in: app)
            let answer = try #require(app.screen.element("Marta Blu"))
            #expect(answer.accessibilityTraits.contains(.button))
            let hint = try #require(answer.accessibilityHint)
            #expect(hint == String(localized: "coach.change.hint"))
            #expect(app.screen.frame(of: "Marta Blu").height >= TapTarget.minimumHeight)
            #expect(app.screen.shows(String(localized: "coach.change.howTo")))

            try app.screen.tap("Marta Blu")
            try await app.screen.wait("The answer is in the field") { app.screen.text(in: name) == "Marta Blu" }
            try await app.screen.wait("The field has the cursor") { app.screen.hasTheCursor(name) }
            // The bar draws its button in a later pass than the page draws the field.
            try await app.screen.wait("Cancel is in the bar, in place of Skip") {
                app.screen.shows(cancel) && !app.screen.shows(skip)
            }

            chat.text = "Marta Verdi"
            try await app.screen.wait("The words are in the field") { app.screen.text(in: name) == "Marta Verdi" }
            try app.screen.tap(send)
            try await app.screen.wait("The new answer shows") {
                app.screen.shows("Marta Verdi") && !app.screen.shows("Marta Blu")
            }
            try await app.screen.wait("The question it was at has the cursor") { app.screen.hasTheCursor(trade) }
            try await app.screen.wait("Skip is back in the bar") {
                app.screen.shows(skip) && !app.screen.shows(cancel)
            }
        }
    }

    @Test("Cancel leaves the answer, and what was half written in the open question")
    func cancelsAChange() async throws {
        try await ShellInProcess.show([], arguments: Self.noTrades) { app in
            let chat = try await openAndAnswerTheName(in: app)
            chat.text = "Cuo"
            try app.screen.tap("Marta Blu")
            try await app.screen.wait(for: cancel)
            try app.screen.tap(cancel)
            try await app.screen.wait("The half answer is back") { app.screen.text(in: trade) == "Cuo" }
            #expect(app.screen.shows("Marta Blu"))
        }
    }

    @Test("A change that leaves answers out of the CV says how many, in sight, before it is taken",
          arguments: [false, true])
    func saysWhatAChangeLeavesOut(atTheLargestText isLargest: Bool) async throws {
        let shape: ScreenShape = isLargest ? Self.smallAtTheLargestText : .phone
        try await ShellInProcess.show([], arguments: Self.noTrades, in: shape) { app in
            let chat = try await open(in: app)
            try await skipTo("coach.question.earlierJobs", chat, in: app)
            let yes = String(localized: "coach.yes")
            try await app.screen.wait(for: yes)
            try app.screen.tap(yes)
            try await app.screen.wait("The job is asked") { chat.question?.key != "coach.question.earlierJobs" }
            chat.text = "Aiuto cuoco"
            chat.sendText()
            chat.change(try #require(chat.turns.first { $0.question.key == "coach.question.earlierJobs" }))
            let no = String(localized: "coach.no")
            try await app.screen.wait("The answer given is marked") { chat.given == .yes && app.screen.shows(no) }

            chat.answer(yes: false)
            let count = try #require(chat.notice?.leavesOut)
            #expect(count == 1)
            let said = String(localized: "coach.change.losing \(count)")
            let anyway = String(localized: "coach.change.anyway")
            try await app.screen.wait("The notice comes in sight") {
                let top = app.screen.frame(of: said).minY
                return app.screen.frame(of: said).height > 0 && top >= 0 && top < app.screen.window.bounds.height
            }
            #expect(app.screen.shows(String(localized: "coach.change.leave")))
            try app.screen.tap(anyway)
            try await app.screen.wait("The change is taken") { !chat.isChanging && !app.screen.shows(said) }
            #expect(chat.turns.last?.reply == .no)
        }
    }

    // MARK: Helpers

    private var cancel: String { String(localized: "coach.change.cancel") }

    /// Opens the chat, answers the name and waits for the trade.
    private func openAndAnswerTheName(in app: ShellInProcess) async throws -> CoachChatViewModel {
        let chat = try await open(in: app)
        try app.screen.type("Marta Blu", into: name)
        try await app.screen.wait("Send is ready") { app.screen.isEnabled(send) }
        try app.screen.tap(send)
        try await app.screen.wait(for: trade)
        try await app.screen.wait("The answer shows") { app.screen.shows("Marta Blu") }
        return chat
    }

    /// The smallest iPhone at the largest text, where a question can be taller than the room.
    private static let smallAtTheLargestText = ScreenShape(
        width: 375, height: 667, textSize: .accessibilityExtraExtraExtraLarge)

    private var notKeptNotice: String { String(localized: "coach.notKept") }

    /// Whether the first line of `words` stands under the bar, with the room between two messages at most taken by its
    /// softened edge.
    private func isInSightFromItsStart(_ words: String, in app: ShellInProcess) -> Bool {
        let top = app.screen.frame(of: words).minY
        return top >= app.screen.frame(of: skip).maxY - Spacing.large && top < Self.smallAtTheLargestText.height / 2
    }

    /// Opens a new chat where a file stands in the place of the session's folder: it can be neither read nor written
    /// over.
    private func showWithNoRoomToKeep(
        in shape: ScreenShape, _ body: (ShellInProcess, CoachChatViewModel) async throws -> Void
    ) async throws {
        let storage = "coach-\(UUID())"
        try await ShellInProcess.show([], storage: storage, arguments: Self.noTrades, in: shape) { app in
            let folder = ShellInProcess.storeFolder(of: storage).deletingLastPathComponent().appending(path: "Coach")
            try Data().write(to: folder)
            let way = String(localized: "start.coach")
            try await app.screen.wait(for: way)
            try app.screen.tap(way)
            let again = String(localized: "coach.startAgain")
            try await app.screen.wait(for: again)
            try app.screen.tap(again)
            let chat = try #require(app.shell.coach)
            try await app.pickTheLanguage()
            try await app.screen.wait("The chat asks") { chat.status == .asking }
            try await app.screen.wait(for: skip)
            try await body(app, chat)
        }
    }

    /// Opens the chat from the welcome and waits for its question: with no trade to search, a new one goes to it as
    /// soon as the language is picked.
    private func open(in app: ShellInProcess) async throws -> CoachChatViewModel {
        let way = String(localized: "start.coach")
        try await app.screen.wait(for: way)
        try app.screen.tap(way)
        try await app.screen.wait("The chat is read") { app.shell.coach.map { $0.status != .loading } ?? false }
        let chat = try #require(app.shell.coach)
        if chat.status == .choosingLanguage {
            try await app.pickTheLanguage()
            try await app.screen.wait("The chat asks") { chat.status == .asking }
        }
        try await app.screen.wait(for: skip)
        return chat
    }

    /// Skips the questions before the one with `key`, with the button of the bar, and waits for the screen to ask it:
    /// the view model moves on at each tap, before the screen is drawn again.
    private func skipTo(_ key: String, _ chat: CoachChatViewModel, in app: ShellInProcess) async throws {
        while let asked = chat.question, asked.key != key {
            try app.screen.tap(skip)
            try await app.screen.wait("The question after \(asked.key)") { chat.question != asked }
        }
        let asked = try #require(chat.question)
        #expect(asked.key == key)
        try await app.screen.wait(for: asked.words(in: .current).words(in: .current))
    }
}
#endif
