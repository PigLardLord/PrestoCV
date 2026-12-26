#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import Testing
import UIKit

/// The system's own share sheet over the page beside the form (#926): the stand-in of the UI tests closes with the
/// model, so only the system's sheet shows whether the share stays in step with the screen. The app does not close it
/// for a file that arrives: SwiftUI takes it away as it shows what follows, and these tests hold that. The room for the
/// page is given to the shell by the test, as the window is as narrow as a phone's.
@MainActor
@Suite("The system's share sheet stays in step with the screen", .keyboardToItself)
struct ShareInStepTests {
    private let file = URL(filePath: "/nowhere/Ines.pdf")

    @Test("A file that arrives over a text that cannot be stored closes the share, and its question shows")
    func theQuestionTakesThePlaceOfTheShare() async throws {
        try await sharing(changedElsewhere: true) { app, share in
            app.shell.receive(file: file)

            try await app.screen.waitToBeAsked(String(localized: "import.opened.title"))
            #expect(share.presentingViewController == nil, "The share is gone")
            #expect(app.shell.question != nil, "The question still waits for its answer")
        }
    }

    @Test("A file that arrives over a stored CV closes the share, and the import shows")
    func theImportTakesThePlaceOfTheShare() async throws {
        try await sharing(changedElsewhere: false) { app, share in
            app.shell.receive(file: file)

            try await app.screen.wait("The share is gone") { share.presentingViewController == nil }
            #expect(app.shell.importer != nil)
        }
    }

    @Test("Settings opened right after Export stands alone, with no share over it")
    func settingsStandAlone() async throws {
        try await ShellInProcess.show([.foreman]) { app in
            _ = try await app.openFirst()
            app.shell.previewRoomChanged(to: true)
            let preview = try #require(app.shell.preview)
            app.shell.openExport()
            app.shell.showsSettings = true

            try await app.screen.wait("The PDF is made", seconds: 30) { preview.sheet.shareAvailability == .ready }
            try await app.screen.wait(for: String(localized: "settings.title"))
            try await app.screen.stays("No share comes over Settings") { shareSheet(in: app) == nil }
        }
    }

    // MARK: Helpers

    /// Opens the foreman's CV with its page, taps Export, and runs `body` once the system's share sheet is up.
    private func sharing(
        changedElsewhere: Bool, _ body: (ShellInProcess, UIActivityViewController) async throws -> Void
    ) async throws {
        let change = changedElsewhere ? ["-PrestoCVNextOtherWindow", "conflict"] : []
        try await ShellInProcess.show([.foreman], arguments: change) { app in
            let editor = try await app.openFirst()
            if changedElsewhere {
                editor.content.fullName = "Dario Venn Orsini"
                await editor.saveNow()
                #expect(!app.shell.canLeave)
            }
            app.shell.previewRoomChanged(to: true)
            app.shell.openExport()
            try await app.screen.wait("The share opens", seconds: 30) {
                shareSheet(in: app)?.isBeingPresented == false
            }
            try await body(app, try #require(shareSheet(in: app)))
        }
    }

    private func shareSheet(in app: ShellInProcess) -> UIActivityViewController? {
        app.screen.frontController as? UIActivityViewController
    }
}
#endif
