import DiagnosticLogging
import DiagnosticTrace
import PrestoCVImporting

extension ImportCV {
    /// The import of the tests that do not look at its log or its trace, nor at the recognition of a scan.
    init(pdfReader: any PDFTextExtracting, limits: ImportLimits) {
        self.init(
            pdfReader: pdfReader, textRecognizer: ScriptedRecognizer(), limits: limits, archiveLimits: .standard, logger: SilentLogger(), clock: ContinuousClock(),
            tracer: NoTracer()
        )
    }
}
