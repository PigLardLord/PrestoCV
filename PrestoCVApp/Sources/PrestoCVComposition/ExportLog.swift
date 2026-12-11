import DiagnosticLogging
import PrestoCVDomain
import PrestoCVExportFiles
import PrestoCVWorkflowPorts

/// The exporter of the app with its outcome in the log (ADR 0030, ADR 0043): a PDF made, or why none was. The exporter
/// package logs nothing of its own, so the outcome is written here, where the app calls it, as a code and counts only:
/// never the person's name, a file name or a word of the document.
///
/// Both outcomes are notices, which the support record keeps: a PDF that is wrong, cut or never made is what a mail to
/// support is about, and the pages and the time say which. A task that is cancelled is no outcome and logs nothing.
struct LoggedExporter: CVExporting {
    private let inner: any CVExporting
    private let logger: any DiagnosticLogger
    private let clock: any Clock<Duration>

    init(_ inner: any CVExporting, logger: any DiagnosticLogger, clock: any Clock<Duration>) {
        self.inner = inner
        self.logger = logger
        self.clock = clock
    }

    @concurrent func export(_ snapshot: CV, language: DocumentLanguage) async throws -> ExportOutcome {
        let stopwatch = Stopwatch(started: clock)
        do {
            let outcome = try await inner.export(snapshot, language: language)
            let (pages, required) = (outcome.pageCount, outcome.requiredPages)
            logger.notice(.export, "export.finished", .count("pages", pages), .count("required", required), .duration("elapsed", stopwatch.elapsed))
            return outcome
        } catch let cancelled as CancellationError {
            throw cancelled
        } catch {
            logger.error(.export, "export.failed", .token("error", Self.code(of: error)), .duration("elapsed", stopwatch.elapsed))
            throw error
        }
    }

    /// The failure as a word chosen here: the exporter's own failures by case, any other error as `other`.
    static func code(of error: any Error) -> StaticString {
        guard let failure = error as? ExportFailure else { return "other" }
        switch failure {
        case .unsupportedLanguage: return "unsupportedLanguage"
        case .notReady: return "notReady"
        case .invalidDocument: return "invalidDocument"
        case .incomplete: return "incomplete"
        case .textNotVisible: return "textNotVisible"
        case .renderingFailed: return "renderingFailed"
        case .designsUnavailable: return "designsUnavailable"
        }
    }
}
