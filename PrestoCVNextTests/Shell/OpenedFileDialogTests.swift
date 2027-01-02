#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import SwiftUI
import Testing

/// The question about a file opened in the app while the open CV holds a text that cannot be stored, over the app's own
/// shell. That the system hands the file over is in the UI tests.
@MainActor
@Suite("A file opened over edits that cannot be stored asks before it discards them", .keyboardToItself)
struct OpenedFileDialogTests {
    private let discard = String(localized: "import.opened.discard")
    private let keepEditing = String(localized: "import.opened.keepEditing")
    private let tooLong = String(repeating: "Ines ", count: 20_000)

    /// The question about `file` over a new CV whose name is too long to store, shown while `body` runs.
    private func ask(
        about file: URL, _ body: (ScreenInProcess, ShellNavigationModel, EditorViewModel) async throws -> Void
    ) async throws {
        let composition = try await ScreenInProcess.composition(["-PrestoCVNextEmptyStorage"])
        let list = composition.screens.makeCVList(
            untitled: "Untitled", barUntitled: "Untitled", barNewCV: "New CV",
            numbered: { title, number in "\(title) \(number)" })
        let shell = composition.screens.makeShell(
            list: list, firstRun: composition.screens.makeFirstRun(), copyTitle: { title in "\(title) copy" },
            fileNamePattern: { language in ExportTitlePattern.pattern(in: language) },
            coachWords: { key, _ in key }, languageComesBefore: { $0.tag < $1.tag },
            clipboard: SystemClipboard(),
            support: { composition.settings.makeSupport { version, build in "\(version) \(build)" } })
        #expect(shell.open(.blank) == .left)
        let editor = try #require(shell.editor)
        await editor.load()
        editor.content.fullName = tooLong
        #expect(!shell.canLeave)
        let view = Text(verbatim: "The editor").modifier(OpenedFileDialog(shell: shell))
        try await ScreenInProcess.show(view) { screen in
            try await screen.wait(for: "The editor")
            _ = shell.receive(file: file)
            try await screen.wait("The question shows") { screen.shows(discard) }
            try await body(screen, shell, editor)
        }
    }

    @Test("It names the file's kind and why the text cannot be stored", arguments: ["Ines.pdf", "Archive.zip"])
    func theQuestion(name: String) async throws {
        try await ask(about: URL(filePath: "/nowhere/\(name)")) { screen, _, _ in
            let reason = String(localized: "editor.status.textTooLong")
            let isPDF = name.hasSuffix(".pdf")
            let title: LocalizedStringResource = isPDF ? "import.opened.title" : "import.opened.archive.title"
            let message: LocalizedStringResource =
                isPDF ? "import.opened.message \(reason)" : "import.opened.archive.message \(reason)"
            #expect(screen.shows(String(localized: title)))
            // VoiceOver reads the message's two lines as one
            let read = String(localized: message).replacingOccurrences(of: "\n", with: " ")
            #expect(screen.shows(read), "The question reads \(screen.names)")
        }
    }

    @Test("Keep editing lets the file go and keeps the text")
    func keepsTheText() async throws {
        try await ask(about: URL(filePath: "/nowhere/Ines.pdf")) { screen, shell, editor in
            try screen.tap(keepEditing)
            try await screen.wait("The question goes") { shell.question == nil && screen.shows("The editor") }
            #expect(shell.editor === editor)
            #expect(editor.content.fullName == tooLong)
            #expect(shell.importer == nil)
        }
    }

    @Test("Discard leaves the editor and imports the file")
    func discardsTheText() async throws {
        try await ask(about: URL(filePath: "/nowhere/Ines.pdf")) { screen, shell, _ in
            try screen.tap(discard)
            try await screen.wait("The import opens") { shell.importer != nil }
            #expect(shell.editor == nil)
            #expect(shell.question == nil)
            // There is no such file: the import tells it, so it did open the file the question was about
            try await screen.wait("The file is read") { shell.importer?.status == .failed(.fileNotRead) }
        }
    }
}
#endif
