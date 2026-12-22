#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import SwiftUI
import Testing

/// The review of an import: the notice above the form and the sheet it opens. That the shell shows them, and that the
/// first edit ends the review, are in `ImportReviewUITests`.
@MainActor
@Suite("The review of an import says what to check and gives back what fits no field")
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
        try await ScreenInProcess.show(ImportReviewSheet(review: model)) { screen in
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
                #expect(row != nil, "\(entry) is one row of \(screen.names)")
            }
        }
    }

    @Test("Copy all copies the text that fits no field and says so, and Done closes the sheet", .pasteboardToItself)
    func theTextNotImported() async throws {
        let model = try await review(of: toCheckAndCopy)
        model.openSheet()
        try await ScreenInProcess.show(ImportReviewSheet(review: model)) { screen in
            try await screen.wait(for: notImportedTitle)
            #expect(screen.shows("Leeds\nHobbies: chess\nsailing\nFrench — fluent"))
            UIPasteboard.general.string = ""
            try screen.tap(copy)
            #expect(UIPasteboard.general.string == "Leeds\nHobbies: chess\nsailing\nFrench — fluent")
            try await screen.wait(for: String(localized: "import.review.copied"))
            #expect(!screen.shows(copy))
            try screen.tap(String(localized: "import.done"))
            #expect(!model.isSheetShown)
        }
    }

    @Test("A CV whose every line fits a field has nothing to copy")
    func nothingToCopy() async throws {
        let model = try await review(of: toCheck)
        try await ScreenInProcess.show(ImportReviewSheet(review: model)) { screen in
            try await screen.wait(for: checkTitle)
            #expect(!screen.shows(notImportedTitle))
            #expect(!screen.shows(copy))
        }
    }
}
#endif
