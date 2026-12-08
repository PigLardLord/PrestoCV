import DiagnosticLogging
import DiagnosticLoggingTestSupport
import DiagnosticTrace
import Foundation
import Testing
@testable import PrestoCVImporting

/// A text recognizer that hands over a layout it was given, or throws, and counts the PDFs it was asked to read.
struct ScriptedRecognizer: TextRecognizing {
    actor Calls {
        private(set) var count = 0
        func record() { count += 1 }
    }

    var layout: ExtractedLayout = .pages([])
    var error: (any Error & Sendable)?
    /// Cancels the task that asked, before it answers: the recognizer's own error then comes while the import is cancelled.
    var cancelsFirst = false
    let calls = Calls()

    func layout(ofScannedPDF data: Data, limits: ImportLimits) async throws -> ExtractedLayout {
        await calls.record()
        if cancelsFirst { withUnsafeCurrentTask { $0?.cancel() } }
        if let error { throw error }
        return layout
    }
}

/// A PDF whose pages are images, a scan or a photo saved as a PDF (#167): the PDF reader finds no text, so the pages go
/// to the text recognizer, and what it reads is imported as a PDF's words are.
@Suite("Importing a scanned PDF")
struct ScanImportTests {

    private let limits = ImportLimits(
        maximumPDFBytes: 1_000, maximumPages: 3, maximumCharacters: 5_000,
        maximumWords: 1_000, maximumLines: 200, maximumCells: 400, maximumAnalysisSteps: 1_000_000
    )

    /// A page of a scan as the PDF reader sees it: no text.
    private static let drawnPage = ExtractedPage(width: 595, height: 842, words: [])

    private func importer(
        _ recognizer: ScriptedRecognizer, pages: Int = 1, logger: RecordingLogger = RecordingLogger()
    ) -> ImportCV {
        let reader = ScriptedPDFReader(layout: .pages(Array(repeating: Self.drawnPage, count: pages)))
        return ImportCV(
            pdfReader: reader, textRecognizer: recognizer, limits: limits, logger: logger, clock: ContinuousClock(), tracer: NoTracer()
        )
    }

    /// An invented CV as a recognizer reads it: each word with how sure it is of it.
    private static func page(sure: Double, of lines: Int = 5) -> ExtractedPage {
        var sketch = PageSketch()
        sketch.put("Lena Hartmann", x: 50, y: 50, size: 20)
        sketch.put("Elektrikerin", x: 50, y: 80)
        sketch.put("Berufserfahrung", x: 50, y: 120, size: 13)
        sketch.put("03/2019 – heute", x: 50, y: 140)
        sketch.put("Elektrikerin, Beispiel GmbH, Leipzig", x: 200, y: 140)
        sketch.put("Kenntnisse", x: 50, y: 170, size: 13)
        for line in 0..<lines {
            sketch.put("Wartung der Anlagen und Prüfung der Leitungen", x: 50, y: 190 + 14 * Double(line))
        }
        return recognized(sketch.page, sure: sure)
    }

    private static func recognized(_ page: ExtractedPage, sure: Double) -> ExtractedPage {
        ExtractedPage(width: page.width, height: page.height, words: page.words.map {
            ExtractedWord(text: $0.text, frame: $0.frame, fontSize: $0.fontSize, isBold: false, confidence: sure)
        })
    }

    // MARK: Read

    @Test("A PDF without text is read by the recognizer, and its words import as a PDF's words do")
    func scanAsItsPDF() async throws {
        let scanned = Self.page(sure: 1)
        let recognizer = ScriptedRecognizer(layout: .pages([scanned]))
        let fromScan = try await importer(recognizer).importPDF(Data([1]))
        let asText = ExtractedPage(width: scanned.width, height: scanned.height, words: scanned.words.map {
            ExtractedWord(text: $0.text, frame: $0.frame, fontSize: $0.fontSize, isBold: $0.isBold)
        })
        let fromText = try await ImportCV(pdfReader: ScriptedPDFReader(layout: .pages([asText])), limits: limits).importPDF(Data([1]))

        #expect(await recognizer.calls.count == 1)
        #expect(fromScan.cv.person.name?.value == "Lena Hartmann")
        #expect(fromScan.cv.experience.first?.employer?.value == "Beispiel GmbH")
        #expect(fromScan.document.text == fromText.document.text, "the recognizer's words read as a text layer's would")
        #expect(fromScan.cv == fromText.cv)
    }

    @Test("A PDF with a text layer is read from it, and never goes to the recognizer")
    func textPDFSkipsTheRecognizer() async throws {
        var sketch = PageSketch()
        sketch.put("Lena Hartmann", x: 50, y: 50, size: 20, bold: true)
        sketch.put("Elektrikerin bei der Beispiel GmbH", x: 50, y: 80)
        let recognizer = ScriptedRecognizer(layout: .pages([Self.page(sure: 1)]))
        let reader = ScriptedPDFReader(layout: .pages([sketch.page]))
        let importer = ImportCV(
            pdfReader: reader, textRecognizer: recognizer, limits: limits, logger: SilentLogger(), clock: ContinuousClock(), tracer: NoTracer()
        )

        let result = try await importer.importPDF(Data([1]))
        #expect(result.cv.person.name?.value == "Lena Hartmann")
        #expect(await recognizer.calls.count == 0)
    }

    @Test("A PDF whose text layer holds only a few stray letters is a scan too")
    func strayLettersAreAScan() async throws {
        var stray = PageSketch()
        stray.put("Seite 1", x: 280, y: 810, size: 8)
        let recognizer = ScriptedRecognizer(layout: .pages([Self.page(sure: 1)]))
        let importer = ImportCV(
            pdfReader: ScriptedPDFReader(layout: .pages([stray.page])), textRecognizer: recognizer, limits: limits,
            logger: SilentLogger(), clock: ContinuousClock(), tracer: NoTracer()
        )

        #expect(try await importer.importPDF(Data([1])).cv.person.name?.value == "Lena Hartmann")
        #expect(await recognizer.calls.count == 1)
    }

    @Test("A heading larger than the prose above it starts its own block, though a scan gives no weight to tell it")
    func largerHeadingAfterProse() async throws {
        var sketch = PageSketch()
        sketch.put("Lena Hartmann", x: 50, y: 50, size: 20)
        sketch.put("Profil", x: 50, y: 90, size: 15)
        // Prose that reaches the column's right edge: the next line's first word would not fit after it
        sketch.put("Elektrikerin mit zehn Jahren Erfahrung in der Wartung und Prüfung von Anlagen und Leitungen", x: 50, y: 112)
        sketch.put("Berufserfahrung", x: 50, y: 130, size: 15)
        sketch.put("03/2019 – heute", x: 50, y: 152)
        sketch.put("Elektrikerin, Beispiel GmbH, Leipzig", x: 200, y: 152)
        let page = Self.recognized(sketch.page, sure: 1)

        let result = try await importer(ScriptedRecognizer(layout: .pages([page]))).importPDF(Data([1]))
        #expect(result.document.text.split(separator: "\n").contains("Berufserfahrung"), "\(result.document.text)")
        #expect(result.cv.experience.first?.employer?.value == "Beispiel GmbH")
    }

    // MARK: Refused

    @Test("A blank scan, where the recognizer reads no word, has no text")
    func blankHasNoText() async throws {
        let blank = ExtractedPage(width: 595, height: 842, words: [])
        let recognizer = ScriptedRecognizer(layout: .pages([blank, blank]))
        await #expect(throws: ImportError.noText) { try await importer(recognizer, pages: 2).importPDF(Data([1])) }
    }

    @Test("A blank page among written ones is left out, and the written ones import")
    func blankPageIsSkipped() async throws {
        let blank = ExtractedPage(width: 595, height: 842, words: [])
        let recognizer = ScriptedRecognizer(layout: .pages([blank, Self.page(sure: 1)]))
        let result = try await importer(recognizer, pages: 2).importPDF(Data([1]))
        #expect(result.cv.person.name?.value == "Lena Hartmann")
    }

    @Test("A blurred scan, whose words the recognizer is mostly unsure of, is unclear, never read wrong")
    func blurredIsUnclear() async throws {
        let recognizer = ScriptedRecognizer(layout: .pages([Self.page(sure: 0.3)]))
        await #expect(throws: ImportError.unclear) { try await importer(recognizer).importPDF(Data([1])) }
    }

    @Test("One blurred page among sharp ones makes the whole scan unclear")
    func oneBlurredPage() async throws {
        let recognizer = ScriptedRecognizer(layout: .pages([Self.page(sure: 1), Self.page(sure: 0.3), Self.page(sure: 1)]))
        await #expect(throws: ImportError.unclear) { try await importer(recognizer, pages: 3).importPDF(Data([1])) }
    }

    @Test("A sharp scan with a few unsure words imports")
    func fewUnsureWordsImport() async throws {
        var page = Self.page(sure: 1, of: 5)
        // The last line, seven words of forty-seven, is unsure
        let unsure = Set(page.words.indices.suffix(7))
        page = ExtractedPage(width: page.width, height: page.height, words: page.words.enumerated().map { index, word in
            ExtractedWord(text: word.text, frame: word.frame, fontSize: word.fontSize, isBold: false, confidence: unsure.contains(index) ? 0.3 : 1)
        })
        let result = try await importer(ScriptedRecognizer(layout: .pages([page]))).importPDF(Data([1]))
        #expect(result.cv.person.name?.value == "Lena Hartmann")
    }

    @Test("A scan over the page limit is refused before any page is recognised")
    func pagesBoundedBeforeRecognition() async throws {
        let recognizer = ScriptedRecognizer(layout: .pages([Self.page(sure: 1)]))
        await #expect(throws: ImportError.tooManyPages) { try await importer(recognizer, pages: 4).importPDF(Data([1])) }
        #expect(await recognizer.calls.count == 0)
    }

    @Test("What the recognizer reads is bounded as a PDF's words are")
    func recognisedTextIsBounded() async throws {
        let four = ScriptedRecognizer(layout: .pages(Array(repeating: Self.page(sure: 1), count: 4)))
        await #expect(throws: ImportError.tooManyPages) { try await importer(four).importPDF(Data([1])) }
        let wordy = ScriptedRecognizer(layout: .pages([Self.page(sure: 1, of: 160)]))
        await #expect(throws: ImportError.tooLarge) { try await importer(wordy).importPDF(Data([1])) }
    }

    @Test("The recognizer's own failure is an unreadable PDF; its typed errors and a cancellation pass through")
    func recognizerFailures() async throws {
        struct Broken: Error {}
        await #expect(throws: ImportError.unreadable) { try await importer(ScriptedRecognizer(error: Broken())).importPDF(Data([1])) }
        await #expect(throws: ImportError.encrypted) {
            try await importer(ScriptedRecognizer(error: ImportError.encrypted)).importPDF(Data([1]))
        }
        await #expect(throws: ImportError.tooLarge) {
            try await importer(ScriptedRecognizer(error: LimitReached(.characters))).importPDF(Data([1]))
        }
        await #expect(throws: CancellationError.self) {
            try await importer(ScriptedRecognizer(error: CancellationError())).importPDF(Data([1]))
        }
    }

    @Test("A recognizer's own error while the import is cancelled is the cancellation, not an unreadable PDF")
    func errorWhileCancelled() async throws {
        struct Broken: Error {}
        let recognizer = ScriptedRecognizer(error: Broken(), cancelsFirst: true)
        await #expect(throws: CancellationError.self) { try await importer(recognizer).importPDF(Data([1])) }
    }

    // MARK: One unclear page

    /// A page of a few letters, a stamp or a page number, in a word the recognizer is unsure of.
    private static func stamp(letters: Int) -> ExtractedPage {
        ExtractedPage(width: 595, height: 842, words: [ExtractedWord(
            text: String(repeating: "a", count: letters), frame: Rect(x: 280, y: 810, width: 30, height: 8), fontSize: 8,
            isBold: false, confidence: 0.2
        )])
    }

    @Test("A page of one unsure word beside a sharp page does not refuse the scan")
    func stampPageIsNoBlur() async throws {
        let recognizer = ScriptedRecognizer(layout: .pages([Self.page(sure: 1), Self.stamp(letters: 6)]))
        let result = try await importer(recognizer, pages: 2).importPDF(Data([1]))
        #expect(result.cv.person.name?.value == "Lena Hartmann")
    }

    @Test("A page is judged from twenty letters: nineteen unsure ones pass, twenty are unclear")
    func unclearFromTwentyLetters() async throws {
        let few = ScriptedRecognizer(layout: .pages([Self.page(sure: 1), Self.stamp(letters: 19)]))
        #expect(try await importer(few, pages: 2).importPDF(Data([1])).cv.person.name?.value == "Lena Hartmann")
        let enough = ScriptedRecognizer(layout: .pages([Self.page(sure: 1), Self.stamp(letters: 20)]))
        await #expect(throws: ImportError.unclear) { try await importer(enough, pages: 2).importPDF(Data([1])) }
    }

    // MARK: Log

    @Test("A recognised scan logs its pages and words and how many it was unsure of, and no word of it")
    func logged() async throws {
        let marker = "Quorvex"
        var sketch = PageSketch()
        sketch.put("Lena \(marker)", x: 50, y: 50, size: 20)
        sketch.put("\(marker) Elektrikerin bei der Beispiel GmbH", x: 50, y: 80)
        sketch.put("\(marker) Wartung der Anlagen und Prüfung der Leitungen", x: 50, y: 100)
        let logger = RecordingLogger()
        _ = try await importer(ScriptedRecognizer(layout: .pages([Self.recognized(sketch.page, sure: 1)])), logger: logger).importPDF(Data([1]))
        await #expect(throws: ImportError.unclear) {
            try await importer(ScriptedRecognizer(layout: .pages([Self.recognized(sketch.page, sure: 0.2)])), logger: logger).importPDF(Data([1]))
        }

        let recognised = logger.entries("import.recognized")
        #expect(recognised.map(\.fields) == [
            [.count("pages", 1), .count("words", 16), .count("unsure", 0)],
            [.count("pages", 1), .count("words", 16), .count("unsure", 16)],
        ])
        #expect(logger.entry("import.failed")?.line.hasPrefix("import.failed kind=pdf error=ImportError.unclear") == true)
        for entry in logger.entries {
            #expect(!entry.line.localizedCaseInsensitiveContains(marker), "\(entry.line)")
        }
    }
}
