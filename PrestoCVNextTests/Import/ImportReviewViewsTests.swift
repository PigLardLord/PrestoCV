#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import SwiftUI
import Testing

/// The review of an import: the notice above the form and the sheet it opens, up to the first edit, which ends it. That
/// both stay in reach upright, on its side and at the largest text size is in `ImportReviewUITests`.
@MainActor
@Suite("The review of an import says what to check and gives back what fits no field", .keyboardToItself)
struct ImportReviewViewsTests {
    private let checkTitle = String(localized: "import.review.checkTitle")
    private let notImportedTitle = String(localized: "import.review.notImportedTitle")
    private let copy = String(localized: "import.review.copy")
    private let review = String(localized: "import.notice.review.label")
    private let dismiss = String(localized: "import.notice.dismiss.label")

    /// A role to check, a language whose level is no CEFR level, and lines that fit no field.
    private let toCheckAndCopy = """
        Ines Calloway
        Baker
        Leeds

        Experience
        Baker, Example Bakery, 2019 – 2024
        Made the bread of the day.

        Languages
        French, fluent

        Hobbies: chess, sailing
        """

    /// What of `toCheckAndCopy` fits no field.
    private let notImported = "Leeds\nHobbies: chess\nsailing\nFrench — fluent"

    /// Why the role is to check.
    private let needsACheck = String(localized: "import.review.reason.order")

    /// A CV whose every line fits a field, with the role to check.
    private let toCheck = """
        Ines Calloway
        ines@example.com

        Experience
        Baker, Example Bakery, 2019 – 2024
        Made the bread of the day.
        """

    /// The review the app's own import makes of `text`.
    private func review(of text: String) async throws -> ImportReviewViewModel {
        let composition = try await ScreenInProcess.composition(["-PrestoCVNextEmptyStorage"])
        let importer = composition.screens.makeImport(support: { composition.settings.makeSupport { _, _ in "" } })
        importer.text = text
        importer.importText()
        for _ in 0..<200 where importer.result == nil { try await Task.sleep(for: .milliseconds(25)) }
        let result = try #require(importer.result, "The text is read: \(importer.status)")
        return ImportReviewViewModel(review: result.review)
    }

    @Test("The notice opens the review, and Dismiss ends it")
    func theNotice() async throws {
        let model = try await review(of: toCheckAndCopy)
        try await ScreenInProcess.show(ImportReviewNotice(review: model)) { screen in
            try await screen.wait(for: String(localized: "import.notice.checkAndCopy"))
            try screen.tap(review)
            #expect(model.isSheetShown)
            try screen.tap(dismiss)
            try await screen.wait("The notice goes") { screen.names.isEmpty }
        }
    }

    @Test("The sheet tells each value to check, its place, its text and why")
    func theValuesToCheck() async throws {
        let model = try await review(of: toCheckAndCopy)
        try await ScreenInProcess.show(ImportReviewSheet(review: model, isNarrow: true)) { screen in
            try await screen.wait(for: checkTitle)
            let role = [
                String(localized: "import.review.field.experience \(1)"), "Baker — Example Bakery",
                String(localized: "import.review.reason.order"),
            ]
            let language = [
                String(localized: "import.review.field.languageNotKept \(1)"), "French — fluent",
                String(localized: "import.review.reason.levelNotCEFR"),
            ]
            for entry in [role, language] {
                let row = screen.names.first { name in entry.allSatisfy(name.contains) }
                let name = try #require(row, "\(entry) is one row of \(screen.names)")
                let places = entry.compactMap { name.range(of: $0)?.lowerBound }
                #expect(places == places.sorted(), "The row says where, what, then why: \(name)")
            }
        }
    }

    @Test("The sheet has the values to check, then the text not imported, each under its title")
    func theSheetInOrder() async throws {
        let model = try await review(of: toCheckAndCopy)
        try await ScreenInProcess.show(ImportReviewSheet(review: model, isNarrow: true)) { screen in
            try await screen.wait(for: checkTitle)
            let parts = [
                checkTitle, String(localized: "import.review.field.experience \(1)"),
                String(localized: "import.review.field.languageNotKept \(1)"),
                String(localized: "import.review.footer.tap"), notImportedTitle, notImported,
                String(localized: "import.review.notImportedFooter"),
            ]
            let names = screen.names
            #expect(parts.allSatisfy { screen.shows($0) }, "The sheet reads \(names)")
            // The names come in the order UIKit keeps its views, so the frames tell what stands above what
            let places = parts.map { screen.frame(of: $0).minY }
            #expect(zip(places, places.dropFirst()).allSatisfy { $0 < $1 }, "\(parts) stand at \(places)")
            let entries = names.filter { name in
                let place = screen.frame(of: name).minY
                return place > places[0] && place < places[3]
            }
            #expect(entries.count == 2, "Two values to check, and no more: \(entries)")
        }
    }

    @Test("A tap on a value closes the sheet with the value chosen")
    func choosingAValue() async throws {
        let model = try await review(of: toCheckAndCopy)
        model.openSheet()
        try await ScreenInProcess.show(ImportReviewSheet(review: model, isNarrow: true)) { screen in
            try await screen.wait(for: checkTitle)
            let row = try #require(screen.names.first { $0.contains("Baker — Example Bakery") }, "\(screen.names)")
            try screen.tap(row)
            #expect(!model.isSheetShown)
        }
    }

    @Test("Copy copies the text that fits no field and says so, and Done closes the sheet", .pasteboardToItself)
    func theTextNotImported() async throws {
        let model = try await review(of: toCheckAndCopy)
        model.openSheet()
        try await ScreenInProcess.show(ImportReviewSheet(review: model, isNarrow: true)) { screen in
            try await screen.wait(for: notImportedTitle)
            #expect(screen.shows(notImported))
            #expect(screen.names.contains(copy), "The button reads its word alone: \(screen.names)")
            UIPasteboard.general.string = ""
            try screen.tap(copy)
            #expect(UIPasteboard.general.string == notImported)
            try await screen.wait(for: String(localized: "import.review.copied"))
            #expect(screen.names.contains(String(localized: "import.review.copied")), "\(screen.names)")
            #expect(!screen.shows(copy))
            UIPasteboard.general.string = ""
            #expect(screen.isEnabled(String(localized: "import.review.copied")))
            try screen.tap(String(localized: "import.review.copied"))
            #expect(UIPasteboard.general.string == notImported, "It copies again")
            #expect(screen.shows(String(localized: "import.review.copied")))
            try screen.tap(String(localized: "import.done"))
            #expect(!model.isSheetShown)
        }
    }

    @Test("A CV whose every line fits a field has nothing to copy")
    func nothingToCopy() async throws {
        let model = try await review(of: toCheck)
        try await ScreenInProcess.show(ImportReviewSheet(review: model, isNarrow: true)) { screen in
            try await screen.wait(for: checkTitle)
            let entries = screen.names.filter { $0.contains(needsACheck) }
            #expect(entries.count == 1, "One value to check: \(screen.names)")
            #expect(!screen.shows(String(localized: "import.review.field.languageNotKept \(1)")))
            #expect(!screen.shows(notImportedTitle))
            #expect(!screen.shows(copy))
        }
    }

    @Test("A tap on a value of the review opens the page of its row, whose field takes it")
    func aValueLeadsToItsField() async throws {
        try await ShellInProcess.show([]) { app in
            try await app.screen.wait(for: String(localized: "start.import"))
            try app.screen.tap(String(localized: "start.import"))
            try await app.screen.wait("The import opens") { app.shell.importer != nil }
            try await app.screen.wait(for: String(localized: "import.pdf.button"))
            app.shell.importer?.text = toCheckAndCopy
            try await app.screen.tap(exactly: String(localized: "import.button"))
            let editor = try await app.openEditor()
            try await app.screen.wait(for: review)
            try app.screen.tap(review)
            try await app.screen.wait("The review shows the role") {
                app.screen.names.contains { $0.contains("Baker — Example Bakery") }
            }
            let row = try #require(app.screen.names.first { $0.contains("Baker — Example Bakery") })
            try app.screen.tap(row)

            try await app.screen.wait("The page of the role opens") { editor.openedEntry != nil }
            #expect(app.shell.reviewSheet == nil)
            try await app.screen.wait("Its field takes the place asked for") { editor.spotToShow == nil }
        }
    }

    @Test("The first edit of the draft ends the review: its notice goes")
    func theFirstEditEndsTheReview() async throws {
        let fullName = String(localized: "editor.field.fullName")
        try await ShellInProcess.show([]) { app in
            try await app.screen.wait(for: String(localized: "start.import"))
            try app.screen.tap(String(localized: "start.import"))
            try await app.screen.wait("The import opens") { app.shell.importer != nil }
            try await app.screen.wait(for: String(localized: "import.pdf.button"))
            app.shell.importer?.text = toCheckAndCopy
            try await app.screen.tap(exactly: String(localized: "import.button"))
            let editor = try await app.openEditor()
            try await app.screen.wait(for: review)
            try await app.screen.openDetails(of: editor)
            #expect(app.screen.text(in: fullName) == "Ines Calloway")

            try app.screen.type("Ines Calloway Reed", into: fullName)
            try await app.screen.leaveDetails(of: editor)
            try await app.screen.wait("The notice goes") {
                !app.screen.shows(review) && !app.screen.reads(String(localized: "import.notice.checkAndCopy"))
            }
            #expect(editor.content.fullName == "Ines Calloway Reed")
        }
    }
}
#endif
