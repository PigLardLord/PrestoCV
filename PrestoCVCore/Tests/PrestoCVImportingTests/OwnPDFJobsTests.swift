import Testing
@testable import PrestoCVImporting

/// `OwnPDFJobs` alone (#986): which lines of a drawn section it takes as jobs without dates, and how it parts one.
@Suite("Telling the jobs without dates of the app's own PDF by their sizes")
struct OwnPDFJobsTests {

    /// The lines of a section of jobs drawn one under the other in these sizes, as the entry rules see them.
    private static func lines(_ rows: [(text: String, size: Double)],
                              isScan: Bool = false) throws -> [EntryReader.Line] {
        var sketch = PageSketch()
        sketch.put("Experience", x: 50, y: 50, size: 14, bold: true)
        for (index, row) in rows.enumerated() {
            sketch.put(row.text, x: 50, y: 80 + 25 * Double(index), size: row.size)
        }
        let words = sketch.words.map { word in
            ExtractedWord(text: word.text, frame: word.frame, fontSize: word.fontSize, isBold: word.isBold,
                          confidence: isScan ? 1 : nil, recognizedLine: isScan ? Int(word.frame.y) : nil)
        }
        let page = ExtractedPage(width: sketch.width, height: sketch.height, words: words)
        var work = AnalysisWork.standard
        let drawn = try LayoutAnalyzer.analyze([page], limits: .standard, work: &work).lines
        let document = DocumentBuilder.build(lines: drawn, format: .pdf).0
        let section = try #require(SectionSegmenter.sections(of: document).first { $0.kind == .experience })
        return section.blocks.map { EntryReader.line($0, cells: section.cells(of: $0, in: document)) }
    }

    /// A job with dates, then one without, with titles of this size.
    private static func twoJobs(title: Double) -> [(text: String, size: Double)] {
        [("Site Electrician", title), ("Example Electrics", 10), ("03/2019 – 05/2021", 9), ("Fitted lights", 10),
         ("Maintenance Electrician", title), ("Acme Hospital", 10), ("Bradford", 9), ("Kept the power running", 10)]
    }

    @Test("The job without dates runs from its title to its last line, at each title size of the designs and any scale",
          arguments: [11.0, 10.5], [1.0, 1.068])
    func jobWithoutDates(title: Double, scale: Double) throws {
        let rows = Self.twoJobs(title: title).map { ($0.text, $0.size * scale) }

        #expect(OwnPDFJobs.withoutDates(in: try Self.lines(rows)) == [4..<8])
    }

    @Test("Jobs that all have dates are left to their dates")
    func onlyDatedJobs() throws {
        #expect(OwnPDFJobs.withoutDates(in: try Self.lines(Array(Self.twoJobs(title: 11).prefix(4)))) == [])
    }

    @Test("A section that opens with another line than a title is not drawn by the app")
    func opensWithoutATitle() throws {
        #expect(OwnPDFJobs.withoutDates(in: try Self.lines([("Two jobs", 10)] + Self.twoJobs(title: 11))) == [])
    }

    @Test("A scan's sizes are the heights of its lines, and tell no design")
    func aScan() throws {
        #expect(OwnPDFJobs.withoutDates(in: try Self.lines(Self.twoJobs(title: 11), isScan: true)) == [])
    }

    @Test("The title, the employer and the place are the head of the job, the rest its description, to be checked")
    func parts() throws {
        let lines = try Self.lines(Self.twoJobs(title: 11))

        let draft = OwnPDFJobs.draft(of: lines[4..<8])

        #expect(draft.head.flatMap(\.cells).map(\.text) == ["Maintenance Electrician", "Acme Hospital", "Bradford"])
        #expect(draft.body.flatMap(\.cells).map(\.text) == ["Kept the power running"])
        #expect(draft.anchor == nil)
        #expect(draft.boundsUnsure)
    }
}
