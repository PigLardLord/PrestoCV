import Foundation
import Observation
import PrestoCVCoreTestSupport
import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Testing
@testable import PrestoCVComposition

/// The events of the support file, through a real composition (#671, ADR 0043): the decorators and the store's logger are
/// wired in `Composition.make`, so a decorator left out of it (or the store's logger) is a test that fails here, which
/// `SupportEventsTests` over each piece cannot tell.
@MainActor
@Suite("The events reach the support file")
struct SupportFileEventsTests {
    private static let secret = "Zebrafink"
    private static let subject: @Sendable (String, String) -> String = { _, _ in "Support" }

    /// A composition whose store fails its first write, over a store folder that holds a damaged file whose text names `secret`.
    private static func composition(_ paths: AppPaths, failingWrites: Int) async throws -> Composition {
        try FileManager.default.createDirectory(at: paths.store, withIntermediateDirectories: true)
        try Data("{ \"note\": \"\(secret)\" }".utf8).write(to: paths.store.appendingPathComponent("damaged.cv.json"))
        let state = await Composition.make(
            CompositionTests.inputs(
                paths, compileRules: CompositionTests.counting(CompositionTests.CompileCounter()),
                wrapStore: { FailingWritesStore(inner: $0, count: failingWrites) }
            )
        )
        return try CompositionTests.ready(state)
    }

    /// The text of the support file, as the Contact support screen shows it
    private static func supportFile(_ composition: Composition) async -> String {
        let support = composition.settings.makeSupport(subject: subject)
        await support.load()
        return support.file
    }

    private static func lines(_ file: String, _ event: String) -> [String] {
        file.split(separator: "\n").map(String.init).filter { $0.contains(" \(event)") }
    }

    @Test("A write that fails and a damaged file set aside are in the support file, none of their words", .timeLimit(.minutes(1)))
    func failedSaveAndDamagedFile() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let composition = try await Self.composition(paths, failingWrites: 1)
        let list = composition.screens.makeCVList(
            untitled: "Untitled", barUntitled: "Untitled", barNewCV: "New", numbered: { title, number in "\(title) (\(number))" }
        )
        await list.load()
        let editor = composition.screens.makeEditor(start: .blank, copyTitle: { "Copy of \($0)" }, storeChanged: {})
        await editor.load()
        var content = editor.content
        content.title = "Night Shift Nurse"
        content.fullName = Self.secret
        editor.content = content

        await editor.saveNow()

        let file = await Self.supportFile(composition)
        #expect(Self.lines(file, "editor.saveFailed").count == 1, "the file is \(file)")
        #expect(Self.lines(file, "store.quarantined").count == 1, "the file is \(file)")
        #expect(!file.contains(Self.secret))
        #expect(!file.contains("Night Shift Nurse"))
    }

    @Test("A PDF that is made is in the support file", .timeLimit(.minutes(1)), .printsForReal)
    func exportFinished() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let composition = try await Self.composition(paths, failingWrites: 0)
        _ = try await composition.repository.create(FixtureCV.full())
        let list = composition.screens.makeCVList(
            untitled: "Untitled", barUntitled: "Untitled", barNewCV: "New", numbered: { title, number in "\(title) (\(number))" }
        )
        await list.load()
        let reference = try #require(list.rows.first?.reference)
        let editor = composition.screens.makeEditor(start: .stored(reference), copyTitle: { "Copy of \($0)" }, storeChanged: {})
        await editor.load()
        let english = try #require(ExportLanguage("en"))
        let made = composition.screens.makeExportSheet(
            for: editor, appLanguage: english, fileNamePattern: { _ in "CV %@" },
            onLanguageChosen: { _ in }, onLanguageFound: { _ in }, onLookChosen: { _, _ in }
        )
        let sheet = try #require(made)

        sheet.start()
        for await exporting in Observations({ sheet.status == .exporting }) where !exporting { break }
        #expect(sheet.document != nil, "the export ended with \(sheet.status)")

        let file = await Self.supportFile(composition)
        #expect(Self.lines(file, "export.finished").count == 1, "the file is \(file)")
        #expect(!file.contains(Self.secret))
    }
}
