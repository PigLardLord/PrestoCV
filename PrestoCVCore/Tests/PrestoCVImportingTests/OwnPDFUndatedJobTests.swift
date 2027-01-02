import Foundation
import Testing
@testable import PrestoCVImporting

/// A job without dates in the app's own PDF (#986): the recorded layouts of `ImportFixtures/own-pdfs`, with the dates
/// of a job taken out as the export leaves them out, and drawn pages for what only looks like them.
@Suite("Importing a job without dates from the app's own PDFs")
struct OwnPDFUndatedJobTests {

    private static let designs = ["compact", "line", "minimal", "modern", "professional"]
    private static let languages = ["de", "en", "es", "fr", "it", "pt"]

    /// The job of an expected CV: role, employer, place, and how many details.
    private typealias Job = [String?]

    private static func jobs(of result: ImportResult) -> [Job] {
        result.cv.experience.map { [$0.role?.value, $0.employer?.value, $0.location?.value, "\($0.details.count)"] }
    }

    private static func imported(_ pages: [ExtractedPage]) async throws -> ImportResult {
        try await ImportCV(pdfReader: ScriptedPDFReader(layout: .pages(pages)), limits: .standard).importPDF(Data([1]))
    }

    /// The recorded layout without the dates of `jobs`: their line goes and the page closes up, or, in Compact and Line,
    /// their place beside the job's title stays empty.
    private static func pages(_ name: String, withoutDatesOf jobs: Set<Int>) throws -> [ExtractedPage] {
        var pages = try Corpus.pages(at: "own-pdfs/\(name).layout.json")
        // Line prints its dates at the size of its text, and the others smaller
        let isSmall = { (word: ExtractedWord) in word.fontSize < (name.hasSuffix("-line") ? 11 : 10) }
        let dashes = pages[0].words.filter { isSmall($0) && $0.text == "–" }
        for job in jobs.sorted(by: >) {
            let dash = try #require(job < dashes.count ? dashes[job] : nil)
            let row = pages[0].words.filter { abs($0.frame.maxY - dash.frame.maxY) < 4 }
            let kept = row.filter { !isSmall($0) }
            let below = pages[0].words.filter { $0.frame.y > dash.frame.maxY }.map(\.frame.y).min()
            let shift = kept.isEmpty ? (below ?? dash.frame.y) - dash.frame.y : 0
            let words = pages[0].words.filter { !row.contains($0) || kept.contains($0) }.map { word in
                let frame = word.frame
                let y = frame.y > dash.frame.maxY ? frame.y - shift : frame.y
                let moved = Rect(x: frame.x, y: y, width: frame.width, height: frame.height)
                return ExtractedWord(text: word.text, frame: moved, fontSize: word.fontSize, isBold: word.isBold)
            }
            pages[0] = ExtractedPage(width: pages[0].width, height: pages[0].height, words: words)
        }
        return pages
    }

    @Test("Each job comes back with its own parts when the second, the first or both have no dates",
          arguments: designs, languages)
    func eachJobComesBack(design: String, language: String) async throws {
        let file = try Corpus.directory.appendingPathComponent("own-pdfs/\(language).expected.json")
        let want = try JSONDecoder().decode(Corpus.Expected.self, from: Data(contentsOf: file)).experience
            .map { [$0.role, $0.employer, $0.location, "\($0.details)"] as Job }
        let name = "\(language)-\(design)"
        let whole = try await Self.imported(try Corpus.pages(at: "own-pdfs/\(name).layout.json"))

        for undated: Set<Int> in [[1], [0], [0, 1]] {
            let result = try await Self.imported(try Self.pages(name, withoutDatesOf: undated))

            #expect(Self.jobs(of: result) == want, "no dates in \(undated.sorted())")
            for (index, job) in result.cv.experience.enumerated() where whole.cv.experience.indices.contains(index) {
                if undated.contains(index) {
                    #expect(job.period == nil)
                    #expect(job.check == .entryBoundsUnsure)
                } else {
                    #expect(job.period?.value == whole.cv.experience[index].period?.value)
                    #expect(job.check == whole.cv.experience[index].check)
                }
            }
            #expect(Coverage.describe(Coverage.lost(result)) == [])
        }
    }

    // MARK: What only looks like the app's PDF

    /// A line of a drawn section: its text, its size, and whether it is bold.
    private typealias Row = (text: String, size: Double, bold: Bool)

    private static func jobs(_ rows: [Row]) async throws -> [Job] {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: 24, bold: true)
        sketch.put("anna@example.com", x: 50, y: 90)
        sketch.put("Experience", x: 50, y: 130, size: 14, bold: true)
        for (index, row) in rows.enumerated() {
            sketch.put(row.text, x: 50, y: 160 + 25 * Double(index), size: row.size, bold: row.bold)
        }
        return Self.jobs(of: try await imported([sketch.page]))
    }

    /// Two jobs in the app's sizes, the second without dates.
    private static let twoJobs: [Row] = [
        ("Site Electrician", 11, true), ("Example Electrics", 10, false), ("Leeds", 9, false),
        ("03/2019 – 05/2021", 9, false), ("Fitted lights in new flats", 10, false),
        ("Maintenance Electrician", 11, true), ("Acme Hospital Services", 10, false), ("Bradford", 9, false),
        ("Kept the power running", 10, false),
    ]

    @Test("Two jobs in the app's sizes are two jobs")
    func theDrawnPage() async throws {
        #expect(try await Self.jobs(Self.twoJobs) == [
            ["Site Electrician", "Example Electrics", "Leeds", "1"],
            ["Maintenance Electrician", "Acme Hospital Services", "Bradford", "1"],
        ])
    }

    @Test("A job without dates and without a place, or without an employer, is still a job of its own")
    func fewerParts() async throws {
        var noPlace = Self.twoJobs
        noPlace.remove(at: 7)
        var noEmployer = Self.twoJobs
        noEmployer.remove(at: 6)

        #expect(try await Self.jobs(noPlace).last == ["Maintenance Electrician", "Acme Hospital Services", nil, "1"])
        // Which part the one line left is, is read by its order, as in a job with dates
        #expect(try await Self.jobs(noEmployer).map(\.first) == ["Site Electrician", "Maintenance Electrician"])
    }

    @Test("A bold line inside a job of a CV drawn in other sizes stays in that job")
    func notTheAppsSizes() async throws {
        let otherTitles = Self.twoJobs.map { ($0.text, $0.size == 11 ? 12 : $0.size, $0.bold) as Row }
        let noSmallLine = Self.twoJobs.map { ($0.text, $0.size == 9 ? 10 : $0.size, $0.bold) as Row }
        var aSizeOfItsOwn = Self.twoJobs
        aSizeOfItsOwn[8].size = 8

        for rows in [otherTitles, noSmallLine, aSizeOfItsOwn] {
            #expect(try await Self.jobs(rows).count == 1)
        }
    }

    @Test("A page drawn with a title a point over its text is read by its dates, one in Line's sizes by its titles (#1052)",
          arguments: [(13, 12, 1), (14, 13, 1), (10.8, 10, 2), (11.53, 10.68, 2)])
    func titlesNearLines(title: Double, text: Double, count: Int) async throws {
        let rows = Self.twoJobs.map { ($0.text, $0.size == 11 ? title : text, $0.bold) as Row }

        #expect(try await Self.jobs(rows).count == count)
    }

    @Test("An employer drawn as the role under it, with the dates below both, is no job of its own")
    func employerOverItsRole() async throws {
        let rows: [Row] = [
            ("Example Electrics Ltd", 11, true), ("Site Electrician", 11, true), ("03/2019 – 05/2021", 9, false),
            ("Fitted lights in new flats", 10, false),
            ("Acme Hospital Ltd", 11, true), ("Maintenance Electrician", 11, true), ("09/2015 – 02/2019", 9, false),
            ("Kept the power running", 10, false),
        ]

        #expect(try await Self.jobs(rows).map { Array($0.prefix(2)) } == [
            ["Site Electrician", "Example Electrics Ltd"], ["Maintenance Electrician", "Acme Hospital Ltd"],
        ])
    }
}
