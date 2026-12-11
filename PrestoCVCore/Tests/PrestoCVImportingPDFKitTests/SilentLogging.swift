#if canImport(PDFKit)
import DiagnosticLogging
import DiagnosticTrace
import Foundation
import PrestoCVImporting
import PrestoCVImportingPDFKit

extension PDFKitTextExtractor {
    /// The reader of the tests that do not look at its log.
    init() {
        self.init(logger: SilentLogger())
    }
}

/// A text recognizer that reads no word: the scans of these tests have no text for it, and Vision's are read by its own
/// tests.
struct NoRecognition: TextRecognizing {
    func layout(ofScannedPDF data: Data, limits: ImportLimits) async throws -> ExtractedLayout { .pages([]) }
}

extension ImportCV {
    /// The import of the tests that do not look at its log or its trace.
    init(pdfReader: any PDFTextExtracting, limits: ImportLimits) {
        self.init(
            pdfReader: pdfReader, textRecognizer: NoRecognition(), limits: limits, archiveLimits: .standard, logger: SilentLogger(),
            clock: ContinuousClock(),
            tracer: NoTracer()
        )
    }
}
#endif
