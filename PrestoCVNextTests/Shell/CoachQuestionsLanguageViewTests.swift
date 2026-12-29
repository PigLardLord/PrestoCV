#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import SwiftUI
import Testing
import UIKit

/// The coach's second question on the screen (#968): the language of the questions, which the whole chat then follows.
/// The CV is in Italian and the app in the simulator's language.
@MainActor
@Suite("The language of the questions on the screen", .keyboardToItself)
struct CoachQuestionsLanguageViewTests {
    private let question = String(localized: "coach.question.questionsLanguage")

    /// The smallest iPhone at the largest text.
    private static let smallAtTheLargestText = ScreenShape(
        width: 375, height: 667, textSize: .accessibilityExtraExtraExtraLarge)

    @Test("Asked in the CV's language, the search, the bar and the questions are in it, for VoiceOver too")
    func followsTheCV() async throws {
        try await ShellInProcess.show([]) { app in
            let chat = try await openWithACV(in: "it", app)
            try await app.pickTheQuestionsLanguage(ofTheCV: true)
            try await app.screen.wait(for: italian("coach.trades.notListed", chat))
            #expect(app.screen.shows(italian("coach.question.ownTrade", chat)), "The title")
            #expect(app.screen.hasTheCursor(italian("coach.trades.search", chat)))
            try app.screen.tap(italian("coach.trades.notListed", chat))

            let name = italian("coach.question.name", chat)
            try await app.screen.wait("The first question has the cursor") { app.screen.hasTheCursor(name) }
            for key in ["coach.skip", "coach.close", "coach.send", "coach.footnote", "coach.change.howTo"] {
                let words = italian(key, chat)
                #expect(app.screen.shows(words), "\(key)")
                #expect(voice(of: words, in: app) == "it", "\(key)")
            }
            #expect(voice(of: name, in: app) == "it")
            // The two questions on the languages stay in the app's
            #expect(app.screen.shows(question) && app.screen.shows(String(localized: "coach.question.cvLanguage")))
            #expect(voice(of: question, in: app) != "it")
        }
    }

    @Test("Asked in the app's language, the chat says to answer in the CV's, and what is typed is no trade")
    func staysInTheApps() async throws {
        try await ShellInProcess.show([], arguments: ["-PrestoCVNextTrades", "invented"]) { app in
            let chat = try await openWithACV(in: "it", app)
            let note = String(localized: "coach.questionsLanguage.always \(sentenceName(of: "it"))")
            #expect(app.screen.shows(note))
            try await app.pickTheQuestionsLanguage(ofTheCV: false)
            let search = String(localized: "coach.trades.search")
            try await app.screen.wait("The search has the cursor") { app.screen.hasTheCursor(search) }
            try app.screen.type("chef", into: search)
            let line = String(localized: "coach.trades.also \("Chef")")
            try await app.screen.wait(for: "Cook, \(line)")
            #expect(voice(of: "Cook, \(line)", in: app) == "it", "The trade is named in the CV's language")
            #expect(voice(of: "Cook, \(line)", at: line, in: app) != "it", "The words before the name are the chat's")
            #expect(voice(of: "Cook, \(line)", at: "Chef", in: app) == "it", "The other name is the CV's too")
            try app.screen.type("Escape room host", into: search)
            try await app.screen.wait(for: String(localized: "coach.trades.none"))
            #expect(!app.screen.names.contains { $0.contains("Escape room host") && $0 != search })
            let notListed = String(localized: "coach.trades.notListed")
            #expect(app.screen.names.count { $0.hasPrefix(notListed) } == 1)
            try app.screen.tap(notListed)
            try await app.screen.wait(for: String(localized: "coach.footnote.writeIn \(sentenceName(of: "it"))"))
            #expect(chat.status == .asking)

            chat.text = "Marta Blu"
            chat.sendText()
            try await app.screen.wait(for: "Marta Blu")
            #expect(voice(of: "Marta Blu", in: app) == "it", "An answer is in the CV's language")
            #expect(voice(of: String(localized: "coach.footnote.writeIn \(sentenceName(of: "it"))"), in: app) != "it")
        }
    }

    @Test("A CV that changes language says what stays in the one before, then marks it until it is written again",
          arguments: [false, true])
    func marksWhatStays(atTheLargestText isLargest: Bool) async throws {
        try await ShellInProcess.show([], in: isLargest ? Self.smallAtTheLargestText : .phone) { app in
            try await open(app)
            let chat = try #require(app.shell.coach)
            chat.pick(try #require(chat.languages.first { $0.language == chat.appLanguage }))
            chat.trades?.goOnWithoutATrade()
            for words in ["Marta Blu", "Ride operator"] {
                chat.text = words
                chat.sendText()
            }
            chat.changeLanguage()
            chat.pick(try offered("it", chat))
            let apps = sentenceName(of: chat.appLanguage.tag)
            let said = String(localized: "coach.change.staying \(1) \(apps)")
            try await app.screen.wait("The notice comes in sight") {
                let frame = app.screen.frame(of: said)
                return frame.height > 0 && frame.minY >= 0 && frame.minY < app.screen.window.bounds.height
            }
            #expect(app.screen.shows(String(localized: "coach.change.rewriting.one \(sentenceName(of: "it"))")))

            try app.screen.tap(String(localized: "coach.change.anyway"))
            try await app.pickTheQuestionsLanguage(ofTheCV: false)
            let mark = String(localized: "coach.change.rewrite \(apps)")
            try await app.screen.wait("The mark is read with the answer") {
                app.screen.names.contains { $0.hasPrefix("Ride operator") && $0.contains(mark) }
            }
            #expect(!app.screen.names.contains { $0.hasPrefix("Marta Blu") && $0.contains(mark) }, "A name is no words")
            try app.screen.tap("Ride operator")
            try await app.screen.wait("The answer opens again") { chat.isChanging && chat.text == "Ride operator" }
            chat.text = "Giostraia"
            chat.sendText()
            try await app.screen.wait("The mark goes") { !app.screen.names.contains { $0.contains(mark) } }
        }
    }

    // MARK: Helpers

    private func open(_ app: ShellInProcess) async throws {
        let way = String(localized: "start.coach")
        try await app.screen.wait(for: way)
        try app.screen.tap(way)
        try await app.screen.wait("The chat asks for the language") { app.shell.coach?.status == .choosingLanguage }
    }

    /// Opens a new chat and picks the language of the CV; it then asks for that of the questions.
    private func openWithACV(in tag: String, _ app: ShellInProcess) async throws -> CoachChatViewModel {
        try await open(app)
        let chat = try #require(app.shell.coach)
        try await app.pickTheLanguage(at: try #require(chat.languages.firstIndex(of: try offered(tag, chat))))
        try await app.screen.wait(for: question)
        #expect(chat.status == .choosingQuestionsLanguage && chat.trades == nil)
        return chat
    }

    private func offered(_ tag: String, _ chat: CoachChatViewModel) throws -> CoachLanguage {
        try #require(chat.languages.first { $0.language.tag == tag })
    }

    private func italian(_ key: String, _ chat: CoachChatViewModel) -> String {
        chat.languages.first { $0.language.tag == "it" }.map { CoachCVWords.text(for: key, in: $0.language) } ?? key
    }

    private func sentenceName(of tag: String) -> String { LanguageName.inSentence(tag, in: .current) }

    /// The language VoiceOver reads the element called `name` in, from its start or from the last `part` of it; nil for
    /// that of the device.
    private func voice(of name: String, at part: String? = nil, in app: ShellInProcess) -> String? {
        guard let label = app.screen.element(name)?.accessibilityAttributedLabel else { return nil }
        let place = part.map { (label.string as NSString).range(of: $0, options: .backwards).location } ?? 0
        guard place < label.length else { return nil }
        let tag = label.attribute(.accessibilitySpeechLanguage, at: place, effectiveRange: nil) as? String
        return tag.map { String($0.prefix { $0 != "-" }) }
    }
}
#endif
