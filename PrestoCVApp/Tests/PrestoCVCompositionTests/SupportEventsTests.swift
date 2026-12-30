import DiagnosticLogging
import DiagnosticLoggingTestSupport
import Foundation
import PrestoCVApplication
import PrestoCVDomain
import PrestoCVWorkflowPorts
import Testing
@testable import PrestoCVComposition

/// What the app writes for the support file when the person's work is not stored or a PDF is not made (#671, ADR 0043): a
/// notice or an error with a step and a code, and never a word of the CV.
@Suite("The events of the support file")
struct SupportEventsTests {
    private static let secret = "Zebrafink"
    private static let step = Duration.milliseconds(7)

    private static var cv: CV { CV(id: CVID(UUID()), personal: PersonalDetails(fullName: secret)) }

    // MARK: A write that fails

    private struct Writer: CVAutosaveWriting {
        let outcome: Result<Void, any Error>

        func write(_ content: CV) async throws -> CV { try outcome.get(); return content }
        func changeLook(_ change: LookChange, of content: CV) async throws -> CV { try outcome.get(); return content }
        func setDocumentLanguage(_ language: DocumentLanguage?, of content: CV) async throws -> CV { try outcome.get(); return content }
    }

    private struct Editing: CVEditing {
        let writer: Writer
        var failure: EditFailure?

        func new() -> CV { SupportEventsTests.cv }
        func load(_ id: CVID) async throws(EditFailure) -> CV { SupportEventsTests.cv }
        func save(_ cv: CV) async throws(EditFailure) -> CV { if let failure { throw failure }; return cv }
        func rename(_ cv: CV, to title: String) async throws(EditFailure) -> CV { if let failure { throw failure }; return cv }
        func duplicate(_ cv: CV, title: String) async throws(EditFailure) -> CV { if let failure { throw failure }; return cv }
        func delete(_ cv: CV) async throws(EditFailure) { if let failure { throw failure } }
        func autosaveWriter(startingFrom stored: CV?) -> any CVAutosaveWriting { writer }
    }

    private static func writer(failing error: (any Error)?, logger: RecordingLogger) -> any CVAutosaveWriting {
        let outcome: Result<Void, any Error> = error.map { .failure($0) } ?? .success(())
        return LoggedEditing(Editing(writer: Writer(outcome: outcome)), logger: logger).autosaveWriter(startingFrom: nil)
    }

    @Test("a write the store refused logs an error with its step and its code", arguments: [
        (EditFailure.unavailable, "unavailable"), (.conflict(storedRevision: 3), "conflict"), (.deletedElsewhere, "deletedElsewhere"),
        (.tooLarge, "tooLarge"), (.cvTooLarge, "cvTooLarge"), (.textTooLong(.summary), "textTooLong"),
        (.notEnoughContent, "notEnoughContent"), (.tooManyEntries(.experiences), "tooManyEntries"),
        (.draftNotValid, "draftNotValid"),
    ])
    func writeFailed(failure: EditFailure, code: String) async throws {
        let logger = RecordingLogger()

        await #expect(throws: failure) { try await Self.writer(failing: failure, logger: logger).write(Self.cv) }

        let entry = try #require(logger.entry("editor.saveFailed"))
        #expect(entry.level == .error)
        #expect(entry.category == LogCategory("editor"))
        #expect(entry.line == "editor.saveFailed step=text error=\(code)")
    }

    @Test("a look or a language that could not be stored names its own step")
    func otherSteps() async throws {
        let logger = RecordingLogger()
        let writer = Self.writer(failing: EditFailure.unavailable, logger: logger)

        _ = try? await writer.changeLook(LookChange(shown: DesignChoice(design: "classic", palette: "forest", fonts: "serif")!, parts: [.design]), of: Self.cv)
        _ = try? await writer.setDocumentLanguage(nil, of: Self.cv)

        #expect(logger.entries.map(\.line) == [
            "editor.saveFailed step=look error=unavailable", "editor.saveFailed step=language error=unavailable",
        ])
    }

    @Test("an error the editing does not know is logged as other, and the error goes on")
    func unknownError() async throws {
        struct Strange: Error {}
        let logger = RecordingLogger()

        await #expect(throws: Strange.self) { try await Self.writer(failing: Strange(), logger: logger).write(Self.cv) }

        #expect(logger.entry("editor.saveFailed")?.line == "editor.saveFailed step=text error=other")
    }

    @Test("a write that is cancelled, and one that succeeds, log nothing")
    func quiet() async throws {
        let logger = RecordingLogger()

        await #expect(throws: CancellationError.self) { try await Self.writer(failing: CancellationError(), logger: logger).write(Self.cv) }
        try await Self.writer(failing: nil, logger: logger).write(Self.cv)

        #expect(logger.entries.isEmpty)
    }

    @Test("the calls that succeed go to the editing it wraps, and log nothing")
    func passesThrough() async throws {
        let logger = RecordingLogger()
        let editing = LoggedEditing(Editing(writer: Writer(outcome: .success(()))), logger: logger)
        let cv = Self.cv

        #expect(try await editing.save(cv) == cv)
        #expect(try await editing.rename(cv, to: "x") == cv)
        #expect(logger.entries.isEmpty)
    }

    @Test("a save, rename, duplicate or delete the store refused logs an error with its action and its code")
    func actionFailed() async throws {
        let logger = RecordingLogger()
        let editing = LoggedEditing(Editing(writer: Writer(outcome: .success(())), failure: .unavailable), logger: logger)
        let cv = Self.cv

        await #expect(throws: EditFailure.unavailable) { _ = try await editing.save(cv) }
        await #expect(throws: EditFailure.unavailable) { _ = try await editing.rename(cv, to: Self.secret) }
        await #expect(throws: EditFailure.unavailable) { _ = try await editing.duplicate(cv, title: Self.secret) }
        await #expect(throws: EditFailure.unavailable) { try await editing.delete(cv) }

        #expect(logger.entries.map(\.line) == [
            "editor.actionFailed action=save error=unavailable", "editor.actionFailed action=rename error=unavailable",
            "editor.actionFailed action=duplicate error=unavailable", "editor.actionFailed action=delete error=unavailable",
        ])
        #expect(logger.entries.allSatisfy { $0.level == .error && $0.category == LogCategory("editor") })
    }

    @Test("a load that fails is not a lost change: it logs nothing")
    func loadQuiet() async {
        let logger = RecordingLogger()
        let editing = LoggedEditing(Editing(writer: Writer(outcome: .success(()))), logger: logger)

        _ = try? await editing.load(Self.cv.id)

        #expect(logger.entries.isEmpty)
    }

    // MARK: An export

    private struct Exporter: CVExporting {
        let outcome: Result<ExportOutcome, any Error>

        func export(_ snapshot: CV, language: DocumentLanguage) async throws -> ExportOutcome { try outcome.get() }
    }

    private static func exporter(_ outcome: Result<ExportOutcome, any Error>, logger: RecordingLogger) -> LoggedExporter {
        LoggedExporter(Exporter(outcome: outcome), logger: logger, clock: TickingClock(step: step))
    }

    private static let english = DocumentLanguage.english

    @Test("a PDF that was made logs a notice with its pages, the pages it needs and the time it took")
    func exported() async throws {
        let logger = RecordingLogger()
        let outcome = ExportOutcome(pdf: Data([1]), pageCount: 2, requiredPages: 3)

        let result = try await Self.exporter(.success(outcome), logger: logger).export(Self.cv, language: Self.english)

        #expect(result.pageCount == 2)
        let entry = try #require(logger.entry("export.finished"))
        #expect(entry.level == .notice)
        #expect(entry.category == LogCategory("export"))
        #expect(entry.line == "export.finished pages=2 required=3 elapsed=7.0ms")
        #expect(logger.entries.count == 1)
    }

    @Test("a PDF that was not made logs an error with its code and the time, and the failure goes on", arguments: [
        (ExportFailure.renderingFailed, "renderingFailed"), (.incomplete(missing: 4), "incomplete"),
        (.textNotVisible(lines: 2), "textNotVisible"), (.designsUnavailable, "designsUnavailable"), (.notReady, "notReady"),
        (.invalidDocument, "invalidDocument"), (.unsupportedLanguage, "unsupportedLanguage"),
    ])
    func exportFailed(failure: ExportFailure, code: String) async throws {
        let logger = RecordingLogger()

        await #expect(throws: failure) {
            try await Self.exporter(.failure(failure), logger: logger).export(Self.cv, language: Self.english)
        }

        let entry = try #require(logger.entry("export.failed"))
        #expect(entry.level == .error)
        #expect(entry.line == "export.failed error=\(code) elapsed=7.0ms")
        #expect(logger.entry("export.finished") == nil)
    }

    @Test("a cancelled export logs nothing, and an error of the renderer is logged as other")
    func cancelledAndOther() async throws {
        struct Strange: Error {}
        let logger = RecordingLogger()

        await #expect(throws: CancellationError.self) {
            try await Self.exporter(.failure(CancellationError()), logger: logger).export(Self.cv, language: Self.english)
        }
        #expect(logger.entries.isEmpty)
        await #expect(throws: Strange.self) {
            try await Self.exporter(.failure(Strange()), logger: logger).export(Self.cv, language: Self.english)
        }
        #expect(logger.entry("export.failed")?.line == "export.failed error=other elapsed=7.0ms")
    }

    // MARK: No word of the CV

    @Test("no line of these events holds a word of the CV")
    func noContent() async {
        let logger = RecordingLogger()
        _ = try? await Self.writer(failing: EditFailure.unavailable, logger: logger).write(Self.cv)
        _ = try? await Self.exporter(.failure(ExportFailure.incomplete(missing: 1)), logger: logger).export(Self.cv, language: Self.english)
        _ = try? await Self.exporter(.success(ExportOutcome(pdf: Data([1]), pageCount: 1, requiredPages: 1)), logger: logger)
            .export(Self.cv, language: Self.english)

        #expect(logger.entries.count == 3)
        for entry in logger.entries { #expect(!entry.line.contains(Self.secret)) }
    }
}
