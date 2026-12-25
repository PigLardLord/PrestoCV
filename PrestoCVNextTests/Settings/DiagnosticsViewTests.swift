#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import PrestoCVWorkflowPorts
import SwiftUI
import Testing

/// The runs a TestFlight install records, as the app makes them. The gate that hides them from an App Store install,
/// and the way in from Settings, are in `DiagnosticsUITests`.
@MainActor
@Suite("Diagnostics lists the runs and shares the chosen one", .keyboardToItself)
struct DiagnosticsViewTests {
    private let draft = String(localized: "diagnostics.run.draft")
    private let textImport = String(localized: "diagnostics.run.import")
    private let share = String(localized: "diagnostics.share")

    /// Diagnostics of a TestFlight install over an empty store, with the launch arguments of `fixtures`.
    private func open(
        _ fixtures: [String], _ body: (ScreenInProcess, DiagnosticsViewModel) async throws -> Void
    ) async throws {
        let base = ["-PrestoCVNextEmptyStorage", "-PrestoCVNextDistribution", "sandbox"]
        let diagnostics = try await ScreenInProcess.composition(base + fixtures).settings.makeDiagnostics()
        try await ScreenInProcess.show(NavigationStack { DiagnosticsView(diagnostics: diagnostics) }) { screen in
            try await screen.wait(for: String(localized: "diagnostics.notice"))
            try await body(screen, diagnostics)
        }
    }

    @Test("With no run it says so and shares nothing")
    func noRun() async throws {
        try await open([]) { screen, _ in
            #expect(screen.shows(String(localized: "diagnostics.empty")))
            #expect(!screen.shows(share))
        }
    }

    @Test("Each run says how it ended, and choosing one shows its summary and prepares its files")
    func theRuns() async throws {
        try await open(["-PrestoCVNextTraceRuns"]) { screen, diagnostics in
            try await screen.wait(for: draft)
            let finished = try #require(screen.names.first { $0.hasPrefix(draft) })
            #expect(finished.contains(String(localized: "diagnostics.run.outcome.finished")))
            let failed = try #require(screen.names.first { $0.hasPrefix(textImport) })
            #expect(failed.contains(String(localized: "diagnostics.run.outcome.failed")))
            try await screen.wait("The files of the newest run are ready") { !diagnostics.shareFiles.isEmpty }
            try await screen.wait(for: share)
            let first = diagnostics.summary
            #expect(screen.names.contains(first))

            try screen.tap(textImport)
            let run = try #require(diagnostics.rows.first { $0.kind == .textImport }).id
            try await screen.wait("The import is chosen") { diagnostics.selection == run }
            try await screen.wait("Its summary shows") {
                diagnostics.summary != first && screen.names.contains(diagnostics.summary)
            }
        }
    }

    @Test("Leaving the screen removes the files it prepared")
    func leaving() async throws {
        let fixtures = ["-PrestoCVNextEmptyStorage", "-PrestoCVNextDistribution", "sandbox", "-PrestoCVNextTraceRuns"]
        let diagnostics = try await ScreenInProcess.composition(fixtures).settings.makeDiagnostics()
        let place = Place()
        try await ScreenInProcess.show(Leaving(place: place, diagnostics: diagnostics)) { screen in
            try await screen.wait("The files are ready") { !diagnostics.shareFiles.isEmpty }
            let files = diagnostics.shareFiles
            #expect(files.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
            let run = try #require(diagnostics.selection)
            place.isLeft = true
            try await screen.wait("The files are removed") {
                files.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) }
            }
            // A closed screen makes no copy for a late choice; one that only read its runs again would
            await diagnostics.select(run)
            #expect(diagnostics.shareFiles.isEmpty)
        }
    }

    @Test("Files that could not be prepared are told, with nothing to share")
    func failedCopies() async throws {
        let diagnostics = DiagnosticsViewModel(reading: RunWithoutCopies())
        try await ScreenInProcess.show(NavigationStack { DiagnosticsView(diagnostics: diagnostics) }) { screen in
            try await screen.wait(for: String(localized: "diagnostics.share.failed"))
            #expect(screen.shows(draft), "The run stays in the list")
            #expect(!screen.names.contains(share))
        }
    }
}

/// One run whose files cannot be copied, as on a full disk.
private struct RunWithoutCopies: DiagnosticsReading {
    private struct DiskFull: Error {}
    private let run = DiagnosticRun(
        id: UUID(), kind: .aiDraft, started: Date(timeIntervalSince1970: 0), outcome: .finished, summary: "One draft")

    func isAvailable() async -> Bool { true }
    func runs() async -> [DiagnosticRun] { [run] }
    func shareCopies(of id: UUID) async throws -> [URL] { throw DiskFull() }
    func discardCopies() async {}
}

@MainActor
@Observable
private final class Place {
    var isLeft = false
}

/// Diagnostics until the person leaves it.
private struct Leaving: View {
    let place: Place
    let diagnostics: DiagnosticsViewModel

    var body: some View {
        NavigationStack {
            if !place.isLeft { DiagnosticsView(diagnostics: diagnostics) }
        }
    }
}
#endif
