#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import SwiftUI
import Testing
import UIKit

/// The search of the trade a new chat starts from (#718), from the welcome, on the invented trades of the fixture.
@MainActor
@Suite("The search of the trade on the screen", .keyboardToItself)
struct TradeSearchViewTests {
    private static let invented = ["-PrestoCVNextTrades", "invented"]
    private let field = String(localized: "coach.trades.search")
    private let clear = String(localized: "coach.trades.search.clear")
    private let common = String(localized: "coach.trades.common")
    private let none = String(localized: "coach.trades.none")
    private let notListed = String(localized: "coach.trades.notListed")
    private let ownTrade = String(localized: "coach.question.ownTrade")
    private let skip = String(localized: "coach.skip")
    private let change = String(localized: "coach.change.title")
    private let cancel = String(localized: "coach.change.cancel")

    /// The smallest iPhone at the largest text.
    private static let smallAtTheLargestText = ScreenShape(
        width: 375, height: 667, textSize: .accessibilityExtraExtraExtraLarge)

    @Test("The search opens with the cursor in its field, the common trades, and the way without a trade last")
    func opens() async throws {
        try await ShellInProcess.show([], arguments: Self.invented) { app in
            _ = try await search(in: app)
            try await app.screen.wait(for: common)
            try await app.screen.wait("The field has the cursor") { app.screen.hasTheCursor(field) }
            #expect(app.screen.prompt(in: field) == field)
            #expect(app.screen.shows(ownTrade) && app.screen.shows(common))
            #expect(!app.screen.shows(clear), "Nothing is typed")
            #expect(app.screen.frame(of: notListed).minY > app.screen.frame(of: "Warehouse worker").maxY)
        }
    }

    @Test("A trade found by another name says so, and the X shows the common trades again and keeps the cursor")
    func finds() async throws {
        try await ShellInProcess.show([], arguments: Self.invented) { app in
            _ = try await search(in: app)
            try app.screen.type("chef", into: field)
            let other = "Chef"
            let row = "Cook, \(String(localized: "coach.trades.also \(other)"))"
            try await app.screen.wait(for: row)
            #expect(!app.screen.shows(common) && app.screen.shows(notListed))
            try app.screen.type("cook", into: field)
            try await app.screen.wait("Its own name needs no other") {
                // The whole name: "Cooker assembler" starts with it too
                app.screen.names.contains("Cook") && !app.screen.names.contains(row)
            }

            try app.screen.tap(clear)

            try await app.screen.wait(for: common)
            #expect(app.screen.hasTheCursor(field) && !app.screen.shows(clear))
        }
    }

    @Test("A trade picked starts the chat, whose first question has the cursor")
    func picks() async throws {
        try await ShellInProcess.show([], arguments: Self.invented) { app in
            let chat = try await search(in: app)
            try await app.screen.wait(for: "Nurse")
            try app.screen.tap("Nurse")
            try await app.screen.wait(for: skip)
            #expect(chat.status == .asking)
            let name = String(localized: "coach.question.name")
            try await app.screen.wait("The question has the cursor") { app.screen.hasTheCursor(name) }
        }
    }

    @Test("At the largest text a trade's long name stands in the field, with its question in sight and Send ready")
    func longNameAtTheLargestText() async throws {
        try await ShellInProcess.show([], arguments: Self.invented, in: Self.smallAtTheLargestText) { app in
            let chat = try await search(in: app)
            let trade = "Raw materials stock specialist"
            chat.trades?.query = trade
            try await app.screen.wait("The trade is found") { chat.trades?.rows.first?.name == trade }
            chat.trades?.pick(try #require(chat.trades?.rows.first))
            chat.text = "Marta Blu"
            chat.sendText()
            let question = String(localized: "coach.question.roleForm")
            let send = String(localized: "coach.send")

            try await app.screen.wait("The field holds the name and has the cursor") {
                chat.text == trade && app.screen.hasTheCursor(question)
            }
            try await app.screen.wait("The question starts in sight, over the field") {
                let asked = app.screen.frame(of: question)
                return asked.height > 0 && asked.minY >= 0 && asked.minY < app.screen.frame(of: send).minY
            }
            #expect(app.screen.isInSight(question) && app.screen.isEnabled(send))
            #expect(app.screen.frame(of: send).maxX <= Self.smallAtTheLargestText.width)
        }
    }

    @Test("With no match the text typed goes on as the trade")
    func goesOnWithOwnWords() async throws {
        try await ShellInProcess.show([], arguments: Self.invented) { app in
            let chat = try await search(in: app)
            let words = "Escape room host"
            try app.screen.type(words, into: field)
            try await app.screen.wait(for: none)
            let search = try #require(chat.trades)
            try await app.screen.wait("The view tells it") { search.state == .noMatch && !search.announcesNoMatch }
            #expect(app.screen.shows(notListed))
            try app.screen.tap(String(localized: "coach.trades.goOn \(words)"))
            try await app.screen.wait(for: skip)
            chat.skip()
            #expect(chat.text == words)
        }
    }

    @Test("A tap on the trade above the answers opens the search again, and another trade says what it leaves out",
          arguments: [false, true])
    func changesTheTrade(atTheLargestText isLargest: Bool) async throws {
        let shape = isLargest ? Self.smallAtTheLargestText : .phone
        try await ShellInProcess.show([], arguments: Self.invented, in: shape) { app in
            let chat = try await search(in: app)
            chat.trades?.query = "nurse"
            try await app.screen.wait("The nurse is found") { chat.trades?.rows.first?.name == "Nurse" }
            chat.trades?.pick(try #require(chat.trades?.rows.first))
            chat.text = "Marta Blu"
            chat.sendText()
            #expect(chat.text == "Nurse")
            chat.sendText()
            let turns = chat.turns
            #expect(chat.trade == .words("Nurse") && turns.count == 2)

            // Above the answers, out of sight at the largest text: a tap reaches it all the same
            chat.changeTrade()
            try await app.screen.wait("The search is back, with the way out") {
                app.screen.shows(change) && app.screen.shows(cancel) && !app.screen.shows(skip)
            }
            let search = try #require(chat.trades)
            try await app.screen.wait("The trades are read") { search.state == .common }
            // From the end of the list, where the notice over it is out of sight; a tall window shows it whole
            if isLargest { try await scrollToTheEnd(in: app) }
            search.pick(try #require(search.rows.first { $0.name == "Cook" }))
            let said = String(localized: "coach.change.losing \(1)")
            try await app.screen.wait("The notice comes in sight") {
                let frame = app.screen.frame(of: said)
                return frame.height > 0 && frame.minY >= 0 && frame.minY < app.screen.window.bounds.height
            }
            try await app.screen.wait("The keyboard goes") { !app.screen.hasTheCursor(field) }
            #expect(chat.turns == turns, "Nothing changed yet")

            try app.screen.tap(String(localized: "coach.change.anyway"))
            try await app.screen.wait("The chat goes on, with its bar") {
                app.screen.shows(skip) && !app.screen.shows(cancel)
            }
            #expect(chat.trade == .words("Cook") && chat.turns.count == 1)
        }
    }

    @Test("The trade stands above the first question, and Cancel in the search leaves it")
    func leavesTheTrade() async throws {
        try await ShellInProcess.show([], arguments: Self.invented) { app in
            let chat = try await search(in: app)
            try await app.screen.wait(for: "Nurse")
            try app.screen.tap("Nurse")
            try await app.screen.wait(for: skip)
            let name = String(localized: "coach.question.name")
            try await app.screen.wait("The trade shows above the question") {
                let trade = app.screen.frame(of: "Nurse")
                return trade.height >= TapTarget.minimumHeight && trade.maxY <= app.screen.frame(of: name).minY
            }
            #expect(app.screen.shows(String(localized: "coach.change.howTo")))

            try app.screen.tap("Nurse")
            try await app.screen.wait("The search is back, with the way out") {
                chat.status == .choosingTrade && app.screen.shows(cancel)
            }
            try app.screen.tap(cancel)
            try await app.screen.wait("The question is back") {
                chat.status == .asking && app.screen.shows(skip) && !app.screen.shows(change)
            }
            #expect(chat.trade == .words("Nurse"))
        }
    }

    @Test("With trades that could not be read the field and the way without a trade are all there is")
    func unreadableBank() async throws {
        try await ShellInProcess.show([], arguments: ["-PrestoCVNextTrades", "unreadable"]) { app in
            let chat = try await search(in: app)
            try await app.screen.wait("The bank is read") { chat.trades?.state == .nothingToSearch }
            #expect(!app.screen.shows(common) && !app.screen.shows(none))
            let words = "Cook"
            try app.screen.type(words, into: field)
            try await app.screen.wait(for: String(localized: "coach.trades.goOn \(words)"))
            #expect(!app.screen.shows(none), "Nothing was searched")
        }
    }

    @Test("While the trades are read the screen says so, and the person can go on")
    func reading() async throws {
        try await ShellInProcess.show([], arguments: ["-PrestoCVNextTrades", "held"]) { app in
            let chat = try await search(in: app)
            try await app.screen.wait(for: String(localized: "coach.trades.reading"))
            try await app.screen.wait(for: notListed)
            try app.screen.tap(notListed)
            try await app.screen.wait(for: skip)
            #expect(chat.status == .asking)
        }
    }

    @Test("At the largest text the field, its X and the rows stay inside the phone's width")
    func largestText() async throws {
        let shape = ScreenShape(width: 375, height: 6000, textSize: .accessibilityExtraExtraExtraLarge)
        try await ShellInProcess.show([], arguments: Self.invented, in: shape) { app in
            _ = try await search(in: app)
            try app.screen.type("warehouse", into: field)
            let row = "Raw materials stock specialist"
            try await app.screen.wait(for: row)
            for piece in [field, clear, row, notListed] {
                let frame = app.screen.frame(of: piece)
                #expect(frame.minX >= 0 && frame.maxX <= shape.width, "\(piece): \(frame)")
            }
            #expect(app.screen.frame(of: clear).height >= TapTarget.minimumHeight)
            #expect(app.screen.frame(of: clear).width >= TapTarget.minimumHeight)
        }
    }

    /// No keyboard takes room in a test: the window gets as much shorter instead.
    @Test("On the smallest iPhone at the largest text, with a keyboard's room gone, every row can be reached")
    func smallestPhoneWithTheKeyboard() async throws {
        let shape = Self.smallAtTheLargestText
        try await ShellInProcess.show([], arguments: Self.invented, in: shape) { app in
            _ = try await search(in: app)
            try await app.screen.wait("The field has the cursor") { app.screen.hasTheCursor(field) }
            app.screen.window.frame.size.height -= 260
            let room = app.screen.window.bounds.height
            try await app.screen.wait("The field and the first trade stay in sight") {
                let (typed, first) = (app.screen.frame(of: field), app.screen.frame(of: "Bricklayer"))
                return typed.height > 0 && typed.minY >= 0 && typed.maxY < room
                    && first.height > 0 && first.minY < room
            }
            try await scrollToTheEnd(in: app)
            for piece in [field, notListed] {
                let frame = app.screen.frame(of: piece)
                #expect(frame.minX >= 0 && frame.maxX <= shape.width, "\(piece): \(frame)")
            }
        }
    }

    @Test("On a wide screen the field and the rows stand in one column of a comfortable width, in the middle")
    func wideScreen() async throws {
        let shape = ScreenShape(width: 1024, height: 1366)
        try await ShellInProcess.show([], arguments: Self.invented, in: shape) { app in
            _ = try await search(in: app)
            try await app.screen.wait(for: "Bricklayer")
            let middle = app.screen.front.convert(app.screen.front.bounds, to: nil).midX
            try await app.screen.wait("The rows take their column") {
                app.screen.frame(of: "Bricklayer").width <= ReadableWidth.maximum
            }
            for piece in [field, "Bricklayer", notListed] {
                let frame = app.screen.frame(of: piece)
                #expect(frame.width > 0, "\(piece) is there")
                #expect(frame.minX >= middle - ReadableWidth.maximum / 2 - 1, "\(piece): \(frame)")
                #expect(frame.maxX <= middle + ReadableWidth.maximum / 2 + 1, "\(piece): \(frame)")
            }
        }
    }

    /// Scrolls the list until its last row, the way without a trade, stands whole between the field and the window's end.
    private func scrollToTheEnd(in app: ShellInProcess) async throws {
        let form = try #require(Self.form(under: app.screen.front))
        try await app.screen.wait("The way without a trade is reached") {
            // Again at each look: the rows above are measured as they come
            form.contentOffset.y = form.contentSize.height + form.adjustedContentInset.bottom - form.bounds.height
            let last = app.screen.frame(of: notListed)
            return last.height > 0 && last.maxY <= app.screen.window.bounds.height
                && last.maxY > app.screen.frame(of: field).maxY
        }
    }

    /// The list of the search: SwiftUI draws a form as a collection view.
    private static func form(under view: UIView) -> UICollectionView? {
        if let form = view as? UICollectionView { return form }
        for below in view.subviews {
            if let form = form(under: below) { return form }
        }
        return nil
    }

    /// Starts the coach from the welcome and waits for its search.
    private func search(in app: ShellInProcess) async throws -> CoachChatViewModel {
        let way = String(localized: "start.coach")
        try await app.screen.wait(for: way)
        try app.screen.tap(way)
        try await app.pickTheLanguage()
        // Not for a row: a list draws those in the room alone, and on a small screen the last one lies under the trades.
        // Nor for the field's name: VoiceOver has it up to a tenth of a second before the field is in the window
        try await app.screen.wait("The field has the cursor") { app.screen.hasTheCursor(field) }
        let chat = try #require(app.shell.coach)
        #expect(chat.status == .choosingTrade)
        return chat
    }
}
#endif
