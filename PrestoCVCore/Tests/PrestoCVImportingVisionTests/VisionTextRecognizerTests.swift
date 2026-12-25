#if canImport(Vision)
import DiagnosticLogging
import DiagnosticLoggingTestSupport
import DiagnosticTrace
import Foundation
import PrestoCVImporting
import PrestoCVImportingPDFKit
import PrestoCVImportingTestSupport
import PrestoCVImportingVision
import Testing

/// The text recognizer's contract (#167): the corpus's scans, PDFs whose pages are images of an invented CV, read through
/// PDFKit and Vision as the app reads them, give the fields of the PDF each was drawn from. The expected values are
/// fields, not words: what Vision reads shifts with the system, and the recorded layouts that the Linux tests read are one
/// such reading.
@Suite("Recognising the text of scanned PDFs with Vision")
struct VisionTextRecognizerTests {

    private struct Scan: Decodable {
        let id: String
        let pdf: String
        let layout: String
        let expected: String?
        let outcome: String
    }

    /// A layout in the corpus's compact form, each word with how sure Vision was of it and the line it read it in.
    private struct Recorded: Encodable {
        struct Page: Encodable {
            let width: Double
            let height: Double
            let words: [Word]
        }
        struct Word: Encodable {
            let t: String
            let x: Double
            let y: Double
            let w: Double
            let h: Double
            let s: Double
            let b: Bool
            let c: Double?
            let l: Int?
        }
        let pages: [Page]

        init(_ pages: [ExtractedPage]) {
            func rounded(_ value: Double) -> Double { (value * 100).rounded() / 100 }
            self.pages = pages.map { page in
                Page(width: rounded(page.width), height: rounded(page.height), words: page.words.map {
                    Word(
                        t: $0.text, x: rounded($0.frame.x), y: rounded($0.frame.y), w: rounded($0.frame.width),
                        h: rounded($0.frame.height), s: rounded($0.fontSize), b: $0.isBold, c: $0.confidence.map(rounded),
                        l: $0.recognizedLine
                    )
                })
            }
        }
    }

    /// The fields a fixture states, as the corpus writes them.
    private struct Fields: Decodable {
        struct Person: Decodable { let name: String?; let title: String?; let email: String?; let phone: String? }
        struct Experience: Decodable { let role: String?; let employer: String? }
        struct Education: Decodable { let degree: String?; let school: String? }
        struct Language: Decodable { let name: String }
        let person: Person
        let experience: [Experience]
        let education: [Education]
        let skills: [String]
        let languages: [Language]
    }

    private func directory() throws -> URL {
        try #require(Bundle.module.url(forResource: "ImportFixtures", withExtension: nil))
    }

    private func scans() throws -> [Scan] {
        try JSONDecoder().decode([Scan].self, from: Data(contentsOf: directory().appendingPathComponent("scans/index.json")))
    }

    private func pdf(_ path: String) throws -> Data {
        try Data(contentsOf: directory().appendingPathComponent(path))
    }

    private func recognizer(_ logger: any DiagnosticLogger = SilentLogger()) -> VisionTextRecognizer {
        VisionTextRecognizer(languages: CVLanguage.allCases, logger: logger)
    }

    private func importer(_ logger: any DiagnosticLogger = SilentLogger()) -> ImportCV {
        ImportCV(
            pdfReader: PDFKitTextExtractor(logger: logger), textRecognizer: recognizer(logger), limits: .standard, archiveLimits: .standard, logger: logger,
            clock: ContinuousClock(), tracer: NoTracer()
        )
    }

    /// The fields the import found among those the fixture states, and those it missed or read otherwise.
    private static func compare(_ result: ImportResult, with fields: Fields) -> (found: Int, stated: Int, misses: [String]) {
        var stated = 0
        var found = 0
        var misses: [String] = []
        func check(_ name: String, _ expected: String?, _ value: String?) {
            guard let expected else { return }
            stated += 1
            if value == expected { found += 1 } else { misses.append("\(name): \(value ?? "nothing") ≠ \(expected)") }
        }
        let cv = result.cv
        check("name", fields.person.name, cv.person.name?.value)
        check("title", fields.person.title, cv.person.title?.value)
        check("email", fields.person.email, cv.person.email?.value.value)
        check("phone", fields.person.phone, cv.person.phone?.value.value)
        for (index, entry) in fields.experience.enumerated() {
            let read = cv.experience.indices.contains(index) ? cv.experience[index] : nil
            check("experience \(index) role", entry.role, read?.role?.value)
            check("experience \(index) employer", entry.employer, read?.employer?.value)
        }
        for (index, entry) in fields.education.enumerated() {
            let read = cv.education.indices.contains(index) ? cv.education[index] : nil
            check("education \(index) degree", entry.degree, read?.degree?.value)
            check("education \(index) school", entry.school, read?.school?.value)
        }
        let skills = cv.skills.map(\.value)
        for skill in fields.skills { check("skill", skill, skills.contains(skill) ? skill : nil) }
        let languages = cv.languages.map(\.name.value)
        for language in fields.languages { check("language", language.name, languages.contains(language.name) ? language.name : nil) }
        return (found, stated, misses)
    }

    @Test("Each scan of an invented CV gives the fields of the PDF it was drawn from, two columns and accents included")
    func scansGiveTheirFields() async throws {
        for scan in try scans() where scan.outcome == "cv" {
            let result = try await importer().importPDF(pdf(scan.pdf))
            #expect(result.isScanned, "\(scan.id): the review must say that the CV was read from a scan")
            let fields = try JSONDecoder().decode(Fields.self, from: pdf(try #require(scan.expected)))
            let (found, stated, misses) = Self.compare(result, with: fields)
            #expect(result.ungrounded.isEmpty, "\(scan.id): values the gate refused: \(result.ungrounded)")
            #expect(Double(found) >= 0.9 * Double(stated), "\(scan.id): \(found) of \(stated) fields; \(misses)")
            #expect(misses.filter { $0.hasPrefix("name") || $0.hasPrefix("email") }.isEmpty, "\(scan.id): \(misses)")
        }
    }

    /// How sure Vision is of a word does not follow how sharp the scan is (#677), so a scan is never refused for it. What it
    /// reads on a blurred page may differ from the PDF it was drawn from, so no field is compared with the PDF's: the scan
    /// must be read without failing, into a CV with a name whose every value is in the words Vision read (`ScanCorpus`,
    /// which the Linux table shares).
    @Test("A blurred scan is read into a CV with nothing invented, and a blank one has no text")
    func blurredAndBlank() async throws {
        let corpus = try scans()
        #expect(Set(corpus.map(\.outcome)) == ScanCorpus.outcomes, "every outcome is one this test checks")
        for scan in corpus where scan.outcome == "read" {
            let data = try pdf(scan.pdf)
            guard case .pages(let pages) = try await recognizer().layout(ofScannedPDF: data, limits: .standard) else {
                Issue.record("\(scan.id): no pages")
                continue
            }
            let problems = ScanCorpus.problems(ofReading: try await importer().importPDF(data), recognized: pages)
            #expect(problems.isEmpty, "\(scan.id): \(problems)")
        }
        for scan in corpus where scan.outcome == "noText" {
            await #expect(throws: ImportError.noText, "\(scan.id)") { try await importer().importPDF(pdf(scan.pdf)) }
        }
        // Not the corpus's blank sheet, whose page has no ink and never reaches Vision (`blankPage`): this page draws grey
        // bars where lines of text would stand and no letter, so Vision reads it, finds no word, and the import has no text
        await #expect(throws: ImportError.noText) { try await importer().importPDF(pdf("scan/scan.pdf")) }
    }

    @Test("Every word comes with its box on a page 595 points wide, a body size, no weight and a confidence")
    func words() async throws {
        guard case .pages(let pages) = try await recognizer().layout(ofScannedPDF: pdf("scans/it-marco.pdf"), limits: .standard) else {
            Issue.record("no pages")
            return
        }
        let page = try #require(pages.first)
        #expect(pages.count == 1)
        #expect(page.width == 595 && abs(page.height - 842) < 2, "an A4 page: \(page.width) x \(page.height)")
        #expect(page.words.count > 80, "\(page.words.count) words")
        #expect(page.words.allSatisfy { $0.frame.x >= 0 && $0.frame.maxX <= page.width && $0.frame.y >= 0 && $0.frame.maxY <= page.height })
        #expect(page.words.allSatisfy { !$0.isBold && $0.confidence != nil })
        let sizes = page.words.map(\.fontSize).sorted()
        let body = sizes[sizes.count / 2]
        #expect(body > 8 && body < 12, "the body's size is about the PDF's 10 points: \(body)")
        let name = try #require(page.words.first { $0.text == "Esposito" })
        #expect(name.fontSize > 1.5 * body, "the name stands larger than the body: \(name.fontSize)")
    }

    @Test("A scan over the page limit is refused before any page is drawn; the bytes too; a PDF that is none is unreadable")
    func limits() async throws {
        func bounds(bytes: Int = 20_000_000, pages: Int = 10) -> ImportLimits {
            ImportLimits(
                maximumPDFBytes: bytes, maximumPages: pages, maximumCharacters: 100_000,
                maximumWords: 20_000, maximumLines: 2_000, maximumCells: 4_000, maximumAnalysisSteps: 10_000_000
            )
        }
        let twoPages = try pdf("scans/en-emily.pdf")
        let logger = RecordingLogger()
        await #expect(throws: LimitReached(.pages)) { try await recognizer(logger).layout(ofScannedPDF: twoPages, limits: bounds(pages: 1)) }
        #expect(logger.events == ["scan.limit"], "refused before reading: nothing read is logged")
        await #expect(throws: LimitReached(.bytes)) { try await recognizer().layout(ofScannedPDF: twoPages, limits: bounds(bytes: 1_000)) }
        await #expect(throws: ImportError.unreadable) { try await recognizer().layout(ofScannedPDF: Data("not a PDF".utf8), limits: .standard) }
    }

    @Test("A cancelled task stops before the first page")
    func cancelled() async throws {
        let data = try pdf("scans/it-marco.pdf")
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await recognizer().layout(ofScannedPDF: data, limits: .standard)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// With `RECORD_SCAN_LAYOUTS` set to the absolute path of `PrestoCVCore/Tests/ImportFixtures/scans`, writes what Vision
    /// read from each scan as its `<name>.layout.json`: the recorded layouts that the Linux tests read. A recording run fails
    /// on purpose, so that it never passes as a test run. Record again when a system update changes what Vision reads, and
    /// review the change like code.
    @Test("Records what Vision reads from each scan, when asked to")
    func record() async throws {
        guard let folder = ProcessInfo.processInfo.environment["RECORD_SCAN_LAYOUTS"] else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        for scan in try scans() {
            guard case .pages(let pages) = try await recognizer().layout(ofScannedPDF: pdf(scan.pdf), limits: .standard) else {
                Issue.record("\(scan.id): no pages")
                continue
            }
            let file = URL(fileURLWithPath: folder).appendingPathComponent(URL(fileURLWithPath: scan.layout).lastPathComponent)
            try encoder.encode(Recorded(pages)).write(to: file)
        }
        Issue.record("Recorded the layouts of the scans in \(folder): a recording run never passes")
    }

    @Test("What it read is logged as pages, blank pages and words, never a word")
    func logged() async throws {
        let logger = RecordingLogger()
        _ = try await recognizer(logger).layout(ofScannedPDF: pdf("scans/it-marco.pdf"), limits: .standard)
        let read = try #require(logger.entry("scan.read"))
        #expect(read.level == .info)
        #expect(read.fields.map(\.key) == ["pages", "blank", "words"])
        #expect(read.value("blank") == .count(0))
        #expect(!read.line.contains("Esposito"))
    }

    /// Vision takes seconds to find nothing on a blank page, so a page with no mark darker than the paper is not given to it.
    /// `scan/scan.pdf` is no blank page: it draws dark bars where lines of text would stand, and no letter.
    @Test("A blank page is not recognised: it comes back with no word, and the log counts it; a page with marks is read")
    func blankPage() async throws {
        for (path, blank) in [("scans/blank.pdf", 1), ("scan/scan.pdf", 0)] {
            let logger = RecordingLogger()
            guard case .pages(let pages) = try await recognizer(logger).layout(ofScannedPDF: pdf(path), limits: .standard) else {
                Issue.record("\(path): no pages")
                continue
            }
            #expect(pages.count == 1 && pages.allSatisfy(\.words.isEmpty), "\(path)")
            #expect(logger.entry("scan.read")?.value("blank") == .count(blank), "\(path)")
        }
    }
}
#endif
