#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import SwiftUI
import Testing

/// The coach's first question on the screen (#968): the language of the CV, answered with a tap and changed from the
/// chat.
@MainActor
@Suite("The language of the CV in the coach's chat", .keyboardToItself)
struct CoachLanguageViewTests {
    private let question = String(localized: "coach.question.cvLanguage")
    private let field = String(localized: "coach.trades.search")
    private let skip = String(localized: "coach.skip")
    private let cancel = String(localized: "coach.change.cancel")

    @Test("A new chat asks for the language alone, with no keyboard, and the one picked opens the search",
          arguments: [ScreenShape.phone.width, 1024])
    func first(width: CGFloat) async throws {
        let trades = ["-PrestoCVNextTrades", "invented"]   // in every language
        try await ShellInProcess.show([], arguments: trades, in: ScreenShape(width: width)) { app in
            let chat = try await open(in: app)
            for offered in chat.languages {
                #expect(app.screen.shows(name(of: offered)), "\(offered.language.tag)")
                #expect(app.screen.frame(of: name(of: offered)).height >= TapTarget.minimumHeight)
            }
            #expect(chat.languages.count > 1)
            #expect(!app.screen.shows(field) && !app.screen.shows(skip) && !app.screen.shows(cancel))

            try await app.pickTheLanguage(at: 1)
            try await app.pickTheQuestionsLanguage(ofTheCV: false)

            try await app.screen.wait("The search has the cursor") { app.screen.hasTheCursor(field) }
            #expect(chat.language == chat.languages[1].language)
        }
    }

    @Test("In a language the app has no trades for the chat asks at once, with no trade above the answers")
    func noTrades() async throws {
        try await ShellInProcess.show([]) { app in
            let chat = try await open(in: app)
            let french = try #require(chat.languages.firstIndex { $0.language.tag == "fr" })
            try await app.pickTheLanguage(at: french)
            try await app.pickTheQuestionsLanguage(ofTheCV: false)

            let name = String(localized: "coach.question.name")
            try await app.screen.wait("The first question has the cursor") { app.screen.hasTheCursor(name) }
            #expect(chat.status == .asking && chat.language.tag == "fr" && app.screen.shows(skip))
            let notListed = String(localized: "coach.trades.notListed")
            #expect(!app.screen.shows(notListed) && !app.screen.shows(field), "Nobody searched a trade")

            chat.text = "Marta Blu"
            chat.sendText()
            let job = String(localized: "coach.question.ownTrade")
            try await app.screen.wait("The job has the cursor, empty") {
                app.screen.hasTheCursor(job) && chat.text.isEmpty
            }
            chat.text = "Foraine"
            chat.sendText()
            try await app.screen.wait(for: "Foraine")
            try app.screen.tap("Foraine")
            try await app.screen.wait("The job opens again, with the way out") {
                app.screen.text(in: job) == "Foraine" && app.screen.shows(cancel)
            }
            #expect(chat.status == .asking && !app.screen.shows(notListed))
        }
    }

    @Test("The language stands above the trade, and a tap on it asks again, with the one in use marked")
    func changes() async throws {
        try await ShellInProcess.show([], arguments: ["-PrestoCVNextTrades", "invented"]) { app in
            let chat = try await open(in: app)
            try await app.pickTheLanguage()
            try await app.screen.wait("The search opens") { chat.trades != nil }
            chat.trades?.goOnWithoutATrade()
            try await app.screen.wait(for: skip)
            let notListed = String(localized: "coach.trades.notListed")
            try await app.screen.wait(for: notListed)
            let (first, second) = (name(of: chat.languages[0]), name(of: chat.languages[1]))
            try await app.screen.wait(for: first)
            #expect(app.screen.frame(of: first).minY < app.screen.frame(of: notListed).minY)

            try app.screen.tap(first)
            try await app.screen.wait(for: second)
            // The bar draws its button in a later pass than the page draws the languages.
            try await app.screen.wait("Cancel is in the bar, in place of Skip") {
                app.screen.shows(cancel) && !app.screen.shows(skip)
            }
            // The answer above has the name of the language in use too: every element is read, not the first of a name.
            let marked = VoiceOverTree.elements(under: app.screen.front)
                .filter { $0.accessibilityTraits.contains(.selected) }.map(\.accessibilityLabel)
            #expect(marked == [first])

            try app.screen.tap(second)
            try await app.pickTheQuestionsLanguage(ofTheCV: false)
            try await app.screen.wait("The chat goes on, with a CV in the other language") {
                chat.status == .asking && app.screen.shows(second)
            }
            #expect(chat.language == chat.languages[1].language)
        }
    }

    @Test("At the largest text each language stands on a line of its own")
    func largestText() async throws {
        let shape = ScreenShape(width: 375, height: 667, textSize: .accessibilityExtraExtraExtraLarge)
        try await ShellInProcess.show([], in: shape) { app in
            let chat = try await open(in: app)
            let frames = chat.languages.prefix(2).map { app.screen.frame(of: name(of: $0)) }
            #expect(frames[0].maxY <= frames[1].minY, "\(frames)")
        }
    }

    @Test("The flag takes room before the words, and none at the accessibility text sizes")
    func flag() throws {
        func width(_ flag: String?, at size: DynamicTypeSize) throws -> CGFloat {
            let columns = try drawnColumns(of: QuickPick(verbatim: "Italiano", flag: flag) {}, at: size)
            return CGFloat(columns.count)
        }
        let (plain, flagged) = (try width(nil, at: .large), try width("🇮🇹", at: .large))
        #expect(flagged > plain)
        let (largePlain, largeFlagged) = (try width(nil, at: .accessibility1), try width("🇮🇹", at: .accessibility1))
        #expect(largeFlagged == largePlain)
    }

    /// Opens the coach from the welcome and waits for its first question.
    private func open(in app: ShellInProcess) async throws -> CoachChatViewModel {
        let way = String(localized: "start.coach")
        try await app.screen.wait(for: way)
        try app.screen.tap(way)
        try await app.screen.wait(for: question)
        let chat = try #require(app.shell.coach)
        #expect(chat.status == .choosingLanguage)
        return chat
    }

    private func name(of offered: CoachLanguage) -> String { LanguageName.alone(offered.language.tag, in: .current) }
}
#endif
