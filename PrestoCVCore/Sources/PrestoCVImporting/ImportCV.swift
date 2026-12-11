import BoundedZip
import DiagnosticLogging
import DiagnosticTrace
import Foundation

// MARK: - The port

/// Reads the text of a PDF: each page's words with their box and style, in the reader's order (ADR 0027). The core
/// decides the reading order. Cancellation passes, so it throws untyped errors. Three kinds of error pass as they are: a
/// `CancellationError`, an `ImportError` (a PDF that is encrypted, empty or unreadable), and a `LimitReached` when the
/// reader stopped at a bound of `ImportLimits`, which the use case words as `ImportError.tooLarge` or `.tooManyPages` and
/// logs with the bound's name. The use case turns any other error into `ImportError.unreadable`.
public protocol PDFTextExtracting: Sendable {
    func layout(ofPDF data: Data, limits: ImportLimits) async throws -> ExtractedLayout
}

/// Reads the text of a PDF whose pages are images, a scan or a photo saved as a PDF, by recognising it on the device
/// (#167). Each page's words come with their box on the page, a size read from the height of their line, no weight, and
/// how sure the recognizer is of each (`ExtractedWord.confidence`), in the recognizer's order: the core decides the
/// reading order, as for a PDF's text. It reads no more pages than `ImportLimits` allows, and its errors pass as
/// `PDFTextExtracting`'s do.
public protocol TextRecognizing: Sendable {
    func layout(ofScannedPDF data: Data, limits: ImportLimits) async throws -> ExtractedLayout
}

// MARK: - Limits and errors

/// The bounds of an import's input, checked before it is read (R8). A PDF's geometry is bounded too: its words before
/// the page analysis, its lines and cells before the columns are looked for, and the analysis's work as it goes.
public struct ImportLimits: Hashable, Sendable {
    public let maximumPDFBytes: Int
    public let maximumPages: Int
    /// Characters of a pasted text, or of a PDF's text.
    public let maximumCharacters: Int
    /// Words of a PDF, over all its pages.
    public let maximumWords: Int
    /// Lines of a PDF, over all its pages.
    public let maximumLines: Int
    /// Cells of a PDF's lines, over all its pages.
    public let maximumCells: Int
    /// Steps of a PDF's page analysis: each pass over its words, lines or cells counts its steps.
    public let maximumAnalysisSteps: Int

    public init(
        maximumPDFBytes: Int, maximumPages: Int, maximumCharacters: Int,
        maximumWords: Int, maximumLines: Int, maximumCells: Int, maximumAnalysisSteps: Int
    ) {
        self.maximumPDFBytes = maximumPDFBytes
        self.maximumPages = maximumPages
        self.maximumCharacters = maximumCharacters
        self.maximumWords = maximumWords
        self.maximumLines = maximumLines
        self.maximumCells = maximumCells
        self.maximumAnalysisSteps = maximumAnalysisSteps
    }

    /// Ten pages and a hundred thousand characters hold any CV; a PDF of a CV is rarely over a few megabytes. A dense
    /// page holds some 800 words in 80 lines of a few cells each: the bounds on a PDF's geometry are well above ten such
    /// pages, and the analysis of a PDF within them takes a fraction of its budget.
    public static let standard = ImportLimits(
        maximumPDFBytes: 20_000_000, maximumPages: 10, maximumCharacters: 100_000,
        maximumWords: 20_000, maximumLines: 2_000, maximumCells: 4_000, maximumAnalysisSteps: 10_000_000
    )
}

/// Why an import produced nothing. The app words each one (R13).
public enum ImportError: Error, Equatable, Sendable {
    /// No text at all.
    case empty
    /// Over the bytes, characters, words, lines, cells or analysis steps of `ImportLimits`.
    case tooLarge
    case tooManyPages
    /// A PDF that needs a password.
    case encrypted
    /// Bytes that are no PDF, or a PDF that cannot be read.
    case unreadable
    /// No text could be read: a PDF with no text layer whose pages the recognizer read no word on, such as a blank scan.
    /// The person can paste its text instead. A scan is never refused for how sure the recognizer is of its words, which
    /// does not follow how sharp it is (#677): what it read goes to the review, where the person checks it.
    case noText
    /// A ZIP archive that holds none of the files of LinkedIn's data archive, or no archive at all that can be read as one
    /// (an encrypted or damaged ZIP is `encrypted` or `unreadable`): the person chose another ZIP.
    case notLinkedIn
}

// MARK: - The use case

/// Imports a CV someone already has, with rules only, on every device (ADR 0027). A PDF whose pages hold almost no text
/// is a scan: its pages go to the text recognizer, once they are known to be within the page limit (#167). The pages of a
/// camera scan are counted before they become such a PDF. It logs what it
/// read and how it failed through the logger it is given, as counts, kinds and times (ADR 0030). A text import also
/// records each step, with the text, through the tracer it is given, which keeps it only in a test build (ADR 0032).
public struct ImportCV: Sendable {
    private let pdfReader: any PDFTextExtracting
    private let textRecognizer: any TextRecognizing
    private let limits: ImportLimits
    private let archiveLimits: ArchiveLimits
    private let logger: any DiagnosticLogger
    private let clock: any Clock<Duration>
    private let tracer: any DiagnosticTracer

    /// - Parameters:
    ///   - textRecognizer: reads the pages of a PDF that has no text layer.
    ///   - clock: measures the time an import takes, for the log and the trace.
    ///   - tracer: where a text import records its steps; the composition root decides whether it keeps them.
    public init(
        pdfReader: any PDFTextExtracting, textRecognizer: any TextRecognizing, limits: ImportLimits,
        archiveLimits: ArchiveLimits = .standard, logger: any DiagnosticLogger,
        clock: any Clock<Duration>, tracer: any DiagnosticTracer
    ) {
        self.pdfReader = pdfReader
        self.textRecognizer = textRecognizer
        self.limits = limits
        self.archiveLimits = archiveLimits
        self.logger = logger
        self.clock = clock
        self.tracer = tracer
    }

    /// Imports a pasted text. Reading it is bounded by the same steps as a PDF's (`ImportLimits`). Lets
    /// `CancellationError` through; every other failure is an `ImportError`.
    public func importText(_ text: String) throws -> ImportResult {
        let stopwatch = Stopwatch(started: self.clock)
        let log = ImportLog(logger: logger, source: .text)
        let trace = ImportTrace(tracer: tracer)
        // The logger records by kind: the scope tells it this import's run, so its entries are events of that run.
        return try trace.within {
            trace.input(text)
            do {
                let reading = try readText(text)
                let elapsed = stopwatch.elapsed
                log.finished(reading, pages: nil, elapsed: elapsed)
                trace.finished(reading, elapsed: elapsed)
                return reading.result
            } catch {
                let elapsed = stopwatch.elapsed
                // The entry is logged first: once the run is finished, it takes no more
                let failure = log.failed(error, elapsed: elapsed)
                trace.failed(error, elapsed: elapsed)
                throw failure
            }
        }
    }

    /// Imports a PDF's text, or the text recognised on its pages when it has none. Lets `CancellationError` through; every
    /// other failure is an `ImportError`.
    public func importPDF(_ data: Data) async throws -> ImportResult {
        let stopwatch = Stopwatch(started: self.clock)
        let log = ImportLog(logger: logger, source: .pdf)
        do {
            let (reading, pages) = try await readPDF(data, log: log)
            log.finished(reading, pages: pages, elapsed: stopwatch.elapsed)
            return reading.result
        } catch {
            throw log.failed(error, elapsed: stopwatch.elapsed)
        }
    }

    /// Imports LinkedIn's data archive, the ZIP the person downloaded (#166). The ZIP is read within `ArchiveLimits`, and
    /// only the files the import reads are opened (`LinkedInColumns.files`); a ZIP with none of them is not LinkedIn's.
    /// Nothing of the archive is kept. Lets `CancellationError` through; every other failure is an `ImportError`: a
    /// bound reached is `tooLarge`, an encrypted file `encrypted`, a damaged or hostile archive `unreadable`.
    public func importLinkedInArchive(_ archive: Data) throws -> ImportResult {
        let stopwatch = Stopwatch(started: self.clock)
        let log = ImportLog(logger: logger, source: .linkedIn)
        do {
            guard !archive.isEmpty else { throw ImportError.empty }
            let reading = try readArchive(archive)
            log.finished(reading, pages: nil, elapsed: stopwatch.elapsed)
            return reading.result
        } catch {
            throw log.failed(error, elapsed: stopwatch.elapsed)
        }
    }

    /// Imports the pages a person scanned with the camera (#167). Their count is checked against the page limit before
    /// `pdf` encodes them and before any page is recognised (R8); then the PDF they make is read as `importPDF` reads a
    /// scanned PDF, and its result is a scan's whatever the PDF reader found on them (#682). Pages that cannot be
    /// encoded are an unreadable scan. Lets `CancellationError` through; every other failure is an `ImportError`.
    /// - Parameters:
    ///   - pages: How many pages the person scanned.
    ///   - pdf: Encodes the pages as one PDF, a page for each; called once, and only for a count within the limit.
    public func importScan(pages: Int, pdf: () async throws -> Data) async throws -> ImportResult {
        let stopwatch = Stopwatch(started: self.clock)
        let log = ImportLog(logger: logger, source: .scan)
        do {
            guard pages > 0 else { throw ImportError.empty }
            guard pages <= limits.maximumPages else { throw LimitReached(.pages) }
            let data = try await Self.encoded(pdf)
            // An import cancelled while its pages were encoded recognises none of them
            try Task.checkCancellation()
            let (reading, read) = try await readPDF(data, log: log)
            log.finished(reading, pages: read, elapsed: stopwatch.elapsed)
            // The camera's pages are pictures, whatever the PDF reader found on them
            var result = reading.result
            result.isScanned = true
            return result
        } catch {
            throw log.failed(error, elapsed: stopwatch.elapsed)
        }
    }

    // MARK: Reading

    private func readArchive(_ archive: Data) throws -> CVReader.Reading {
        let files: [String: Data]
        do {
            files = try ZipReader.entries(named: Set(LinkedInColumns.files.map(\.name)), in: archive, limits: archiveLimits.zip)
        } catch {
            throw Self.failure(of: error)
        }
        guard !files.isEmpty else { throw ImportError.notLinkedIn }
        try Task.checkCancellation()
        return try LinkedInArchive(files, limits: .standard).reading()
    }

    /// What an archive's failure is to the person: a bound it is over, an encrypted file, or an archive that cannot be
    /// read, whatever way it is damaged or hostile. A name from the archive is never kept.
    private static func failure(of error: ZipFailure) -> any Error {
        switch error {
        case .tooLarge(let bound): LimitReached(Self.limit(of: bound))
        case .encrypted: ImportError.encrypted
        case .damaged, .unsafeName, .duplicateName, .unsupported, .nestedArchive: ImportError.unreadable
        }
    }

    private static func limit(of bound: ZipFailure.Bound) -> LimitReached.Limit {
        switch bound {
        case .archiveBytes: .archiveBytes
        case .entries: .archiveEntries
        case .entryBytes: .archiveFileBytes
        case .totalBytes: .archiveTotalBytes
        case .compressionRatio: .archiveRatio
        }
    }

    private func readText(_ text: String) throws -> CVReader.Reading {
        guard text.unicodeScalars.count <= limits.maximumCharacters else { throw LimitReached(.characters) }
        guard text.contains(where: { $0.isLetter }) else { throw ImportError.empty }
        let lines = PlainTextReader.lines(of: text)
        let uncut = try readLines(lines)
        let separated = ColumnSeparator.separated(lines)
        guard separated != lines else { return uncut }
        // The same lines in another order: the same bounds hold, so a failure here is a failure of the import
        let cut = try readLines(separated)
        return Self.reads(cut, betterThan: uncut) ? cut : uncut
    }

    private func readLines(_ lines: [String]) throws -> CVReader.Reading {
        let (document, leftOut) = DocumentBuilder.build(lines: lines.map { RawLine(text: $0) }, format: .pastedText)
        guard !document.blocks.isEmpty else { throw ImportError.empty }
        return try CVReader.read(document, leftOut: leftOut, work: AnalysisWork(budget: limits.maximumAnalysisSteps))
    }

    /// The arbiter of a cut into columns: it must lose no job and no period the text read as it is, and find more jobs or
    /// more placed values. The cut is the exception, so a doubt keeps the text as it is.
    private static func reads(_ cut: CVReader.Reading, betterThan uncut: CVReader.Reading) -> Bool {
        func periods(_ cv: ImportedCV) -> Int {
            cv.experience.filter { $0.period != nil }.count + cv.education.filter { $0.period != nil }.count
        }
        let (a, b) = (cut.result.cv, uncut.result.cv)
        guard a.experience.count >= b.experience.count, periods(a) >= periods(b) else { return false }
        return a.experience.count > b.experience.count || a.sourceSpans.count > b.sourceSpans.count
    }

    /// The reading of a PDF, and its pages when the reader saw any. A reading of what the recognizer read is a scan's.
    private func readPDF(_ data: Data, log: ImportLog) async throws -> (reading: CVReader.Reading, pages: Int?) {
        guard !data.isEmpty else { throw ImportError.empty }
        guard data.count <= limits.maximumPDFBytes else { throw LimitReached(.bytes) }
        let layout = try await Self.read { try await pdfReader.layout(ofPDF: data, limits: limits) }
        // A scan has no text layer, or only a few stray characters: its pages are drawn, and are read by recognising them
        guard case .pages(let pages) = layout, !pages.isEmpty, Self.letters(in: pages) < Self.fewestLetters else {
            return try reading(layout)
        }
        guard pages.count <= limits.maximumPages else { throw LimitReached(.pages) }
        let recognized = try await Self.read { try await textRecognizer.layout(ofScannedPDF: data, limits: limits) }
        // A cancelled recognition may come back whole: the layout analysis of a cancelled import is work for no one
        try Task.checkCancellation()
        if case .pages(let pages) = recognized { log.recognized(pages) }
        var scan = try reading(recognized)
        scan.reading.result.isScanned = true
        return scan
    }

    /// What a port read, or the failure the import throws: its own `ImportError`, a bound it reached and a cancellation
    /// pass; any other error is an unreadable PDF.
    private static func read(_ port: () async throws -> ExtractedLayout) async throws -> ExtractedLayout {
        do {
            return try await port()
        } catch let error as ImportError {
            throw error
        } catch let reached as LimitReached {
            throw reached
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // A port's failure while the task is cancelled is the cancellation's: the person left, the PDF is not unreadable
            try Task.checkCancellation()
            throw ImportError.unreadable
        }
    }

    /// The PDF a scan's pages make, or the failure the import throws: a cancellation passes, any other error is an
    /// unreadable scan.
    private static func encoded(_ pdf: () async throws -> Data) async throws -> Data {
        do {
            return try await pdf()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            throw ImportError.unreadable
        }
    }

    /// Fewer letters than this are no text to read: a scan's stray characters, such as a page number.
    private static let fewestLetters = 20

    private static func letters(in pages: [ExtractedPage]) -> Int {
        pages.reduce(0) { $0 + $1.words.reduce(0) { $0 + $1.text.count(where: \.isLetter) } }
    }

    private func reading(_ layout: ExtractedLayout) throws -> (reading: CVReader.Reading, pages: Int?) {
        guard case .pages(let pages) = layout else {
            if case .text(let lines) = layout { return (try readText(lines.joined(separator: "\n")), nil) }
            throw ImportError.unreadable
        }
        guard pages.count <= limits.maximumPages else { throw LimitReached(.pages) }
        guard pages.reduce(0, { $0 + $1.words.count }) <= limits.maximumWords else { throw LimitReached(.words) }
        let characters = pages.reduce(0) { $0 + $1.words.reduce(0) { $0 + $1.text.unicodeScalars.count } }
        guard characters <= limits.maximumCharacters else { throw LimitReached(.characters) }
        guard Self.letters(in: pages) >= Self.fewestLetters else { throw ImportError.noText }
        var work = AnalysisWork(budget: limits.maximumAnalysisSteps)
        let analysis = try LayoutAnalyzer.analyze(pages, limits: limits, work: &work)
        let (document, leftOut) = DocumentBuilder.build(lines: analysis.lines, format: .pdf)
        guard !document.blocks.isEmpty else { throw ImportError.noText }
        try Task.checkCancellation()
        return (try CVReader.read(document, leftOut: analysis.leftOut + leftOut, work: work), pages.count)
    }
}
