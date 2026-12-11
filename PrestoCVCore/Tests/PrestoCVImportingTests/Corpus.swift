import DiagnosticLogging
import DiagnosticTrace
import Foundation
@testable import PrestoCVImporting

/// The synthetic corpus of `ImportFixtures`, read from the test bundle (R16).
enum Corpus {
    struct Entry: Decodable {
        let id: String
        let language: String
        let form: String
        let kind: String
        let source: String
        let expected: String
        let pdf: String?
    }

    struct Expected: Decodable {
        struct Person: Decodable {
            let name: String?
            let title: String?
            let email: String?
            let phone: String?
            let location: String?
            let links: [String]
            let summary: String?
        }
        struct Period: Decodable, Equatable {
            let start: [Int?]
            let end: End
        }
        enum End: Decodable, Equatable {
            case current
            case date([Int?])
            /// A single date: the text states no range.
            case none

            init(from decoder: Decoder) throws {
                let container = try decoder.singleValueContainer()
                if container.decodeNil() {
                    self = .none
                } else if let text = try? container.decode(String.self), text == "current" {
                    self = .current
                } else {
                    self = .date(try container.decode([Int?].self))
                }
            }
        }
        struct Experience: Decodable {
            let role: String?
            let employer: String?
            let location: String?
            let start: [Int?]
            let end: End
            let details: Int
        }
        struct Education: Decodable {
            let degree: String?
            let school: String?
            let location: String?
            let start: [Int?]
            let end: End
        }
        struct Language: Decodable {
            let name: String
            let level: String?
        }
        struct Certification: Decodable {
            let name: String
            let issuer: String?
            let year: Int?
            /// The web address and the description the text states; absent where it states none.
            let link: String?
            let description: String?
        }

        let id: String
        let language: String
        let form: String
        let person: Person
        let experience: [Experience]
        let education: [Education]
        let skills: [String]
        let languages: [Language]
        let certifications: [Certification]
        let interests: [String]
    }

    /// The words of a layout as the generator wrote them: short keys keep the files small.
    private struct CompactLayout: Decodable {
        struct Page: Decodable {
            let width: Double
            let height: Double
            let words: [Word]
        }
        struct Word: Decodable {
            let t: String
            let x: Double
            let y: Double
            let w: Double
            let h: Double
            let s: Double
            let b: Bool
            /// How sure a text recognizer was of the word: only in the layouts recorded from scans.
            let c: Double?
            /// The line a text recognizer read the word in: only in the layouts recorded from scans.
            let l: Int?
        }
        let pages: [Page]
    }

    /// A scan of the corpus (`scans/index.json`): a PDF with no text layer, the layout a text recognizer read from it, and
    /// what it must give: `cv`, with the fields of the fixture it was drawn from; `read`, a reading without failure whose
    /// fields may differ from the fixture's; or `noText`.
    struct Scan: Decodable {
        let id: String
        let language: String
        let pdf: String
        let layout: String
        let outcome: String
        let expected: String?
    }

    static var directory: URL {
        get throws {
            guard let url = Bundle.module.url(forResource: "ImportFixtures", withExtension: nil) else {
                throw CocoaError(.fileNoSuchFile)
            }
            return url
        }
    }

    static func entries() throws -> [Entry] {
        try JSONDecoder().decode([Entry].self, from: Data(contentsOf: directory.appendingPathComponent("index.json")))
    }

    static func expected(of entry: Entry) throws -> Expected {
        try JSONDecoder().decode(Expected.self, from: Data(contentsOf: directory.appendingPathComponent(entry.expected)))
    }

    static func text(of entry: Entry) throws -> String {
        try String(contentsOf: directory.appendingPathComponent(entry.source), encoding: .utf8)
    }

    static func pages(of entry: Entry) throws -> [ExtractedPage] {
        try pages(at: entry.source)
    }

    static func pages(at path: String) throws -> [ExtractedPage] {
        let layout = try JSONDecoder().decode(CompactLayout.self, from: Data(contentsOf: directory.appendingPathComponent(path)))
        return layout.pages.map { page in
            ExtractedPage(width: page.width, height: page.height, words: page.words.map {
                ExtractedWord(
                    text: $0.t, frame: Rect(x: $0.x, y: $0.y, width: $0.w, height: $0.h), fontSize: $0.s, isBold: $0.b, confidence: $0.c,
                    recognizedLine: $0.l
                )
            })
        }
    }

    static func scans() throws -> [Scan] {
        try JSONDecoder().decode([Scan].self, from: Data(contentsOf: directory.appendingPathComponent("scans/index.json")))
    }

    /// Imports a scan as the app does: the PDF reader finds no text on its pages, and the recognizer gives the recorded layout.
    static func importResult(of scan: Scan) async throws -> ImportResult {
        let pages = try pages(at: scan.layout)
        let drawn = pages.map { ExtractedPage(width: $0.width, height: $0.height, words: []) }
        let importer = ImportCV(
            pdfReader: ScriptedPDFReader(layout: .pages(drawn)), textRecognizer: ScriptedRecognizer(layout: .pages(pages)),
            limits: .standard, archiveLimits: .standard, logger: SilentLogger(), clock: ContinuousClock(), tracer: NoTracer()
        )
        return try await importer.importPDF(Data([1]))
    }

    /// Imports a fixture, a text as pasted text and a layout as the PDF a reader that saw it gives.
    static func importResult(of entry: Entry) async throws -> ImportResult {
        if entry.kind == "text" { return try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText(try text(of: entry)) }
        let reader = ScriptedPDFReader(layout: .pages(try pages(of: entry)))
        return try await ImportCV(pdfReader: reader, limits: .standard).importPDF(Data([1]))
    }
}
