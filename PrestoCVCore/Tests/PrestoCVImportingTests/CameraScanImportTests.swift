import DiagnosticLogging
import DiagnosticLoggingTestSupport
import DiagnosticTrace
import Foundation
import Testing
@testable import PrestoCVImporting

/// The pages a person scanned with the camera (#167): their count is bounded before they are encoded as a PDF and before
/// any page is recognised (R8), then the PDF they make is read as a scanned PDF is, by the text recognizer.
@Suite("Importing the pages of a camera scan")
struct CameraScanImportTests {

    private let limits = ImportLimits(
        maximumPDFBytes: 1_000, maximumPages: 3, maximumCharacters: 5_000,
        maximumWords: 1_000, maximumLines: 200, maximumCells: 400, maximumAnalysisSteps: 1_000_000
    )

    /// Counts the encodings of a scan's pages, and gives each the PDF it was given.
    actor Encoder {
        let pdf = Data([1])
        private(set) var calls = 0

        func encode() -> Data {
            calls += 1
            return pdf
        }
    }

    /// A page of a scan as the PDF reader sees it: no text.
    private static let drawnPage = ExtractedPage(width: 595, height: 842, words: [])

    private func importer(
        _ recognizer: ScriptedRecognizer, pages: Int = 1, logger: RecordingLogger = RecordingLogger()
    ) -> ImportCV {
        let reader = ScriptedPDFReader(layout: .pages(Array(repeating: Self.drawnPage, count: pages)))
        return ImportCV(
            pdfReader: reader, textRecognizer: recognizer, limits: limits, archiveLimits: .standard, logger: logger, clock: ContinuousClock(), tracer: NoTracer()
        )
    }

    /// An invented CV as the recognizer reads it from a scan, each word as sure as given.
    private static func page(sure: Double) -> ExtractedPage {
        var sketch = PageSketch()
        sketch.put("Lena Hartmann", x: 50, y: 50, size: 20)
        sketch.put("Elektrikerin", x: 50, y: 80)
        sketch.put("Berufserfahrung", x: 50, y: 120, size: 13)
        sketch.put("03/2019 – heute", x: 50, y: 140)
        sketch.put("Elektrikerin, Beispiel GmbH, Leipzig", x: 200, y: 140)
        sketch.put("Kenntnisse", x: 50, y: 170, size: 13)
        for line in 0..<5 {
            sketch.put("Wartung der Anlagen und Prüfung der Leitungen", x: 50, y: 190 + 14 * Double(line))
        }
        let page = sketch.page
        return ExtractedPage(width: page.width, height: page.height, words: page.words.map {
            ExtractedWord(text: $0.text, frame: $0.frame, fontSize: $0.fontSize, isBold: false, confidence: sure)
        })
    }

    // MARK: Read

    @Test("The pages scanned are encoded once and read by the recognizer, as a scanned PDF of them is")
    func scanReadsAsItsPDF() async throws {
        let recognizer = ScriptedRecognizer(layout: .pages([Self.page(sure: 1)]))
        let encoder = Encoder()

        let result = try await importer(recognizer).importScan(pages: 1) { await encoder.encode() }
        let asPDF = try await importer(ScriptedRecognizer(layout: .pages([Self.page(sure: 1)]))).importPDF(Data([1]))

        #expect(await encoder.calls == 1)
        #expect(await recognizer.calls.count == 1)
        #expect(result.cv.person.name?.value == "Lena Hartmann")
        #expect(result.cv.experience.first?.employer?.value == "Beispiel GmbH")
        #expect(result.cv == asPDF.cv)
    }

    /// The camera's pages are pictures, so the person checks every field of what was read from them (#682), even when
    /// the PDF reader finds text on them and the recognizer reads nothing.
    @Test("The pages of a camera scan are a scan, read by the recognizer or not")
    func cameraPagesAreAScan() async throws {
        var sketch = PageSketch()
        sketch.put("Lena Hartmann", x: 50, y: 50, size: 20, bold: true)
        sketch.put("Elektrikerin bei der Beispiel GmbH", x: 50, y: 80)
        let withText = ImportCV(
            pdfReader: ScriptedPDFReader(layout: .pages([sketch.page])), textRecognizer: ScriptedRecognizer(),
            limits: limits, archiveLimits: .standard, logger: SilentLogger(), clock: ContinuousClock(), tracer: NoTracer()
        )

        let recognised = try await importer(ScriptedRecognizer(layout: .pages([Self.page(sure: 1)])))
            .importScan(pages: 1) { Data([1]) }
        let read = try await withText.importScan(pages: 1) { Data([1]) }

        #expect(recognised.isScanned)
        #expect(read.cv.person.name?.value == "Lena Hartmann")
        #expect(read.isScanned)
    }

    /// On a phone, the recognizer is unsure of the words of a sharp CV as often as of a blurred one's (#677): the scan is read,
    /// and the person checks it in the review.
    @Test("A scan whose words the recognizer is unsure of is read, and gives its fields")
    func unsureScanIsRead() async throws {
        let recognizer = ScriptedRecognizer(layout: .pages([Self.page(sure: 0.3)]))
        let result = try await importer(recognizer).importScan(pages: 1) { Data([1]) }
        #expect(result.cv.person.name?.value == "Lena Hartmann")
        #expect(result.cv.experience.first?.employer?.value == "Beispiel GmbH")
    }

    // MARK: Refused

    @Test("More pages than the limit are refused before they are encoded and before any page is recognised")
    func pagesBoundedBeforeEncoding() async throws {
        let recognizer = ScriptedRecognizer(layout: .pages([Self.page(sure: 1)]))
        let encoder = Encoder()

        await #expect(throws: ImportError.tooManyPages) {
            try await importer(recognizer).importScan(pages: 4) { await encoder.encode() }
        }
        #expect(await encoder.calls == 0)
        #expect(await recognizer.calls.count == 0)
    }

    @Test("As many pages as the limit are read")
    func pagesAtTheLimitAreRead() async throws {
        let blank = ExtractedPage(width: 595, height: 842, words: [])
        let recognizer = ScriptedRecognizer(layout: .pages([Self.page(sure: 1), blank, blank]))
        let result = try await importer(recognizer, pages: 3).importScan(pages: 3) { Data([1]) }
        #expect(result.cv.person.name?.value == "Lena Hartmann")
    }

    @Test("A scan of no page has nothing to import, and nothing is encoded")
    func noPageIsEmpty() async throws {
        let encoder = Encoder()
        await #expect(throws: ImportError.empty) {
            try await importer(ScriptedRecognizer()).importScan(pages: 0) { await encoder.encode() }
        }
        #expect(await encoder.calls == 0)
    }

    @Test("A blank scan, where the recognizer reads no word, has no text")
    func blankScanHasNoText() async throws {
        let blank = ExtractedPage(width: 595, height: 842, words: [])
        let recognizer = ScriptedRecognizer(layout: .pages([blank, blank]))
        await #expect(throws: ImportError.noText) {
            try await importer(recognizer, pages: 2).importScan(pages: 2) { Data([1]) }
        }
    }

    @Test("Pages that cannot be encoded are an unreadable scan; a cancellation of the encoding passes")
    func encodingFailures() async throws {
        struct Broken: Error {}
        let recognizer = ScriptedRecognizer(layout: .pages([Self.page(sure: 1)]))
        await #expect(throws: ImportError.unreadable) {
            try await importer(recognizer).importScan(pages: 1) { throw Broken() }
        }
        await #expect(throws: CancellationError.self) {
            try await importer(recognizer).importScan(pages: 1) { throw CancellationError() }
        }
        #expect(await recognizer.calls.count == 0)
    }

    @Test("An import cancelled while its pages are encoded stops there: no page is recognised")
    func cancelledWhileEncoding() async throws {
        let recognizer = ScriptedRecognizer(layout: .pages([Self.page(sure: 1)]))
        await #expect(throws: CancellationError.self) {
            try await importer(recognizer).importScan(pages: 1) {
                withUnsafeCurrentTask { $0?.cancel() }
                return Data([1])
            }
        }
        #expect(await recognizer.calls.count == 0)
    }

    // MARK: Log

    @Test("A camera scan is logged as a scan, with counts only and no word of it")
    func loggedAsAScan() async throws {
        let marker = "Quorvex"
        var sketch = PageSketch()
        sketch.put("Lena \(marker)", x: 50, y: 50, size: 20)
        sketch.put("\(marker) Elektrikerin bei der Beispiel GmbH", x: 50, y: 80)
        sketch.put("\(marker) Wartung der Anlagen und Prüfung der Leitungen", x: 50, y: 100)
        let page = sketch.page
        let read = ExtractedPage(width: page.width, height: page.height, words: page.words.map {
            ExtractedWord(text: $0.text, frame: $0.frame, fontSize: $0.fontSize, isBold: false, confidence: 1)
        })
        let logger = RecordingLogger()

        _ = try await importer(ScriptedRecognizer(layout: .pages([read])), logger: logger).importScan(pages: 1) { Data([1]) }
        await #expect(throws: ImportError.tooManyPages) {
            try await importer(ScriptedRecognizer(), logger: logger).importScan(pages: 4) { Data([1]) }
        }

        #expect(logger.entry("import.finished")?.line.hasPrefix("import.finished kind=scan pages=1 ") == true)
        #expect(logger.entry("import.failed")?.line.hasPrefix("import.failed kind=scan error=ImportError.tooManyPages limit=pages") == true)
        for entry in logger.entries {
            #expect(!entry.line.localizedCaseInsensitiveContains(marker), "\(entry.line)")
        }
    }
}
