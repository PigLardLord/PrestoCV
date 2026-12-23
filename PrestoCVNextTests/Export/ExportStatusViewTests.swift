#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import SwiftUI
import Testing

/// The line under the PDF that tells where the export stands: its words for every status, and "Try again" where the
/// designs can be checked once more.
@MainActor
@Suite("The status of an export says why there is no PDF")
struct ExportStatusViewTests {

    @Test("Every status that stops or shortens the PDF has its own words", arguments: [
        (ExportStatus.exporting, "Preparing your PDF…"),
        (.truncated(pages: 2, required: 3), "Your CV needs 3 pages, but the limit is 2. Shorten it and try again."),
        (.unsupportedLanguage, "The PDF cannot be made in the language of this CV."),
        (
            .invalid,
            "Some text in this CV cannot go into a PDF. Shorten very long texts and remove unusual characters."
        ),
        (.incomplete(missing: 1), "1 text of your CV is missing from the PDF."),
        (.incomplete(missing: 4), "4 texts of your CV are missing from the PDF."),
        (.textNotVisible(lines: 1), "1 line of the PDF is outside its page or too small to read."),
        (.textNotVisible(lines: 5), "5 lines of the PDF are outside their page or too small to read."),
        (.designsUnavailable, "The templates did not pass their check, so this PDF cannot be made."),
        (.failed, "The PDF could not be created. Please try again."),
    ])
    func words(status: ExportStatus, expected: String) throws {
        var words = try #require(status.words)
        words.locale = Locale(identifier: "en")
        #expect(String(localized: words) == expected)
    }

    @Test("A status with nothing to say has no words", arguments: [ExportStatus.idle, .done(pages: 2), .notReady])
    func silent(status: ExportStatus) {
        #expect(status.words == nil)
    }

    @Test("Without a design that prints, Try again asks for the check once")
    func retry() async throws {
        let asked = Asked()
        let view = ExportStatusView(status: .designsUnavailable) { asked.times += 1 }
        try await ScreenInProcess.show(view) { screen in
            try await screen.wait(for: String(localized: "export.designs.unavailable"))
            try screen.tap(String(localized: "export.designs.retry"))
            #expect(asked.times == 1)
        }
    }

    @Test("A failed export tells it, with no Try again of the designs")
    func failed() async throws {
        try await ScreenInProcess.show(ExportStatusView(status: .failed) {}) { screen in
            try await screen.wait(for: String(localized: "export.error.failed"))
            #expect(!screen.shows(String(localized: "export.designs.retry")))
        }
    }

    private final class Asked {
        var times = 0
    }
}
#endif
