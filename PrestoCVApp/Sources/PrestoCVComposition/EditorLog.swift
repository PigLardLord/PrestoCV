import DiagnosticLogging
import PrestoCVApplication
import PrestoCVDomain
import PrestoCVWorkflowPorts

extension LogCategory {
    /// The editor of a CV: what it could not store.
    static let editor = LogCategory("editor")
}

/// The editing of the app with each failed store of a CV in the log (ADR 0030, ADR 0043). The editor shows a failed
/// write only as a status on screen, so without this the support file cannot tell "my change is gone" from a screen that
/// never lost it. The line holds the step that failed and a code, never the CV or the file.
///
/// Every other call goes to the editing it wraps.
struct LoggedEditing: CVEditing {
    private let inner: any CVEditing
    private let logger: any DiagnosticLogger

    init(_ inner: any CVEditing, logger: any DiagnosticLogger) {
        self.inner = inner
        self.logger = logger
    }

    func new() -> CV { inner.new() }
    @concurrent func load(_ id: CVID) async throws(EditFailure) -> CV { try await inner.load(id) }
    @concurrent func save(_ cv: CV) async throws(EditFailure) -> CV { try await logged("save") { () async throws(EditFailure) in try await inner.save(cv) } }
    @concurrent func rename(_ cv: CV, to title: String) async throws(EditFailure) -> CV {
        try await logged("rename") { () async throws(EditFailure) in try await inner.rename(cv, to: title) }
    }
    @concurrent func duplicate(_ cv: CV, title: String) async throws(EditFailure) -> CV {
        try await logged("duplicate") { () async throws(EditFailure) in try await inner.duplicate(cv, title: title) }
    }
    @concurrent func delete(_ cv: CV) async throws(EditFailure) {
        try await logged("delete") { () async throws(EditFailure) in try await inner.delete(cv) }
    }

    /// Runs one of the editing's own actions and logs the failure as `editor.actionFailed`, then throws it as it is.
    @concurrent private func logged<T>(_ action: StaticString, _ operation: () async throws(EditFailure) -> T) async throws(EditFailure) -> T {
        do {
            return try await operation()
        } catch {
            logger.error(.editor, "editor.actionFailed", .token("action", action), .token("error", LoggedAutosaveWriter.code(of: error)))
            throw error
        }
    }

    func autosaveWriter(startingFrom stored: CV?) -> any CVAutosaveWriting {
        LoggedAutosaveWriter(inner.autosaveWriter(startingFrom: stored), logger: logger)
    }
}

/// The writer of the open CV that logs a write that failed. A cancelled write is no failure and logs nothing.
struct LoggedAutosaveWriter: CVAutosaveWriting {
    private let inner: any CVAutosaveWriting
    private let logger: any DiagnosticLogger

    init(_ inner: any CVAutosaveWriting, logger: any DiagnosticLogger) {
        self.inner = inner
        self.logger = logger
    }

    @concurrent func write(_ content: CV) async throws -> CV {
        try await logged("text") { try await inner.write(content) }
    }

    @concurrent func changeLook(_ change: LookChange, of content: CV) async throws -> CV {
        try await logged("look") { try await inner.changeLook(change, of: content) }
    }

    @concurrent func setDocumentLanguage(_ language: DocumentLanguage?, of content: CV) async throws -> CV {
        try await logged("language") { try await inner.setDocumentLanguage(language, of: content) }
    }

    @concurrent private func logged<T>(_ step: StaticString, _ operation: () async throws -> T) async throws -> T {
        do {
            return try await operation()
        } catch let cancelled as CancellationError {
            throw cancelled
        } catch {
            logger.error(.editor, "editor.saveFailed", .token("step", step), .token("error", Self.code(of: error)))
            throw error
        }
    }

    /// The failure as a word chosen here: the editing's own failures by case, any other error as `other`.
    static func code(of error: any Error) -> StaticString {
        guard let failure = error as? EditFailure else { return "other" }
        switch failure {
        case .conflict: return "conflict"
        case .deletedElsewhere: return "deletedElsewhere"
        case .tooLarge: return "tooLarge"
        case .notEnoughContent: return "notEnoughContent"
        case .textTooLong: return "textTooLong"
        case .tooManyEntries: return "tooManyEntries"
        case .cvTooLarge: return "cvTooLarge"
        case .unavailable: return "unavailable"
        case .draftNotValid: return "draftNotValid"
        }
    }
}
