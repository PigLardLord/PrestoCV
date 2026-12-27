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

    /// What the person can open over the page while its PDF is still being made.
    enum Cover: CaseIterable, Sendable {
        case settings, newCV, allDesigns

        /// The designs open from the page, which an iPhone never shows.
        @MainActor static var ofThisDevice: [Cover] {
            ListDevice.current == .phone ? [.settings, .newCV] : allCases
        }
    }

    @Test("What is opened right after Export stays alone, with no share over it, and Export then shares again",
          arguments: await Cover.ofThisDevice)
    func aCoverStandsAlone(_ cover: Cover) async throws {
        let storage = "share-\(UUID().uuidString)"
        try await ShellInProcess.show([.foreman], storage: storage) { app in
            _ = try await app.openFirst()
            app.shell.previewRoomChanged(to: true)
            let preview = try #require(app.shell.preview)
            let page = app.screen.frontController
            app.shell.openExport()
            show(cover, true, in: app, preview)

            try await app.screen.wait("The PDF is made", seconds: 30) { preview.sheet.shareAvailability == .ready }
            try await app.screen.wait("The cover shows") {
                page?.presentedViewController != nil && shareSheet(in: app) == nil
            }
            try await app.screen.stays("No share comes over the cover") { shareSheet(in: app) == nil }
            // The folder of the shares is made with the first file, so an empty one had a file that is gone
            try await app.screen.wait("The file of the share was made, and is removed") {
                preview.sheet.openShare == nil && filesToShare(in: storage) == []
            }
            #expect(preview.sheet.shareFailure == nil, "Nothing went wrong")

            show(cover, false, in: app, preview)
            try await app.screen.wait("The page is in front again") { page?.presentedViewController == nil }
            app.shell.openExport()
            try await app.screen.wait("The share opens", seconds: 30) { shareSheet(in: app) != nil }
        }
    }

    @Test("The export sheet shares over itself: a share asked for inside a sheet opens")
    func theExportSheetShares() async throws {
        try await ShellInProcess.show([.foreman]) { app in
            _ = try await app.openFirst()
            app.shell.openExport()
            let export = try #require(app.shell.exportSheet)
            try await app.screen.wait("The PDF is made", seconds: 30) { export.shareAvailability == .ready }

            export.share()
            try await app.screen.wait("The share opens", seconds: 30) { shareSheet(in: app) != nil }
        }
    }

    // MARK: Helpers

    /// What the shares of the store `storage` hold now; nil when no share was ever written.
    private func filesToShare(in storage: String) -> [String]? {
        let root = ShellInProcess.storeFolder(of: storage).deletingLastPathComponent()
        let folder = root.appending(path: "Shares/ExportShare").path()
        do { return try FileManager.default.contentsOfDirectory(atPath: folder) } catch { return nil }
    }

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

    private func show(_ cover: Cover, _ isShown: Bool, in app: ShellInProcess, _ preview: LivePreviewViewModel) {
        switch cover {
        case .settings: app.shell.showsSettings = isShown
        case .newCV: app.shell.showsNewCV = isShown
        case .allDesigns: isShown ? preview.sheet.openAllDesigns() : preview.sheet.closeAllDesigns()
        }
    }

    private func shareSheet(in app: ShellInProcess) -> UIActivityViewController? {
        app.screen.frontController as? UIActivityViewController
    }
}
#endif
