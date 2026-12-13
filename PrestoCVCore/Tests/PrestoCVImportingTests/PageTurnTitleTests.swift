import DiagnosticLogging
import DiagnosticTrace
import Foundation
import Testing
@testable import PrestoCVImporting

/// A section title at the top of a page, with the last line of a page before it above (#754). The turn of a page is
/// no blank line: it does not tell whether the sentence above ended. So a title with nothing under it, after a line
/// that does not end a sentence, is shown wherever the page turns; one after a finished sentence, after a column's end
/// or after a gap on its own page stays the next section's; and a title over its lines stays a title. The two shapes of
/// the issue are in `ScanHeadingTests`; every CV here is invented.
@Suite("A section title at the turn of a page")
struct PageTurnTitleTests {

    // MARK: Drawing

    /// A piece of a row, drawn from `x`: body text, or a bold title.
    struct Cell: Sendable {
        let x: Double
        let text: String
        let bold: Bool
    }

    /// A row of a page: its cells, or none for a blank row.
    typealias Row = [Cell]

    static func line(_ text: String) -> Row { [Cell(x: 46, text: text, bold: false)] }
    static func title(_ text: String) -> Row { [Cell(x: 46, text: text, bold: true)] }
    static let blank: Row = []

    /// The two pages of a CV: page 1 opens with the person's name and address, then its rows; page 2 is its rows. A
    /// header, when given, is drawn in the top margin of both pages. A scan draws each cell as a line a recognizer
    /// read, with no weight.
    struct Shape: Sendable, CustomTestStringConvertible {
        let name: String
        var header: String?
        var isScan = false
        let first: [Row]
        let second: [Row]
        /// What the import reads, as `reading(_:)` lists it.
        let reading: [String]

        var testDescription: String { name }
        /// A cell drawn at the sidebar's edge.
        var hasSidebar: Bool { (first + second).joined().contains { $0.x >= 400 } }
    }

    private static let rowPitch = 14.0
    private static let bodySize = 9.3
    private static let titleSize = 11.0

    private static func textPages(_ shape: Shape) -> [ExtractedPage] {
        [(shape.first, true), (shape.second, false)].map { rows, isFirst in
            var page = PageSketch()
            if let header = shape.header { page.put(header, x: 46, y: 20, size: 8) }
            if isFirst {
                page.put("Emma Clarke", x: 46, y: 40, size: 20, bold: true)
                page.put("emma.clarke@example.com", x: 46, y: 70, size: bodySize)
            }
            for (index, row) in rows.enumerated() {
                for cell in row {
                    let y = 90 + Double(index) * rowPitch
                    page.put(cell.text, x: cell.x, y: y, size: cell.bold ? titleSize : bodySize, bold: cell.bold)
                }
            }
            return page.page
        }
    }

    private static func scanPages(_ shape: Shape) -> [ExtractedPage] {
        [(shape.first, true), (shape.second, false)].map { rows, isFirst in
            var page = ScanSketch()
            if let header = shape.header { page.put(header, x: 46, y: 20, size: 8, height: 10) }
            if isFirst {
                page.put("Emma Clarke", x: 46, y: 40, size: 20, height: 26)
                page.put("emma.clarke@example.com", x: 46, y: 70, height: 12)
            }
            for (index, row) in rows.enumerated() {
                for cell in row { page.put(cell.text, x: cell.x, y: 90 + Double(index) * rowPitch, height: 12) }
            }
            return page.page
        }
    }

    // MARK: Importing

    private func importShape(_ shape: Shape) async throws -> ImportResult {
        guard shape.isScan else {
            let reader = ScriptedPDFReader(layout: .pages(Self.textPages(shape)))
            return try await ImportCV(pdfReader: reader, limits: .standard).importPDF(Data([1]))
        }
        let pages = Self.scanPages(shape)
        let drawn = pages.map { ExtractedPage(width: $0.width, height: $0.height, words: []) }
        return try await ImportCV(
            pdfReader: ScriptedPDFReader(layout: .pages(drawn)),
            textRecognizer: ScriptedRecognizer(layout: .pages(pages)), limits: .standard, archiveLimits: .standard,
            logger: SilentLogger(), clock: ContinuousClock(), tracer: NoTracer()
        ).importPDF(Data([1]))
    }

    /// What an import read, field by field, in the CV's order.
    private func reading(_ result: ImportResult) -> [String] {
        let cv = result.cv
        var fields = ["name: \(cv.person.name?.value ?? "-")", "summary: \(cv.person.summary?.value ?? "-")"]
        fields += cv.experience.map { job in
            "job: \(job.role?.value ?? "-") | \(job.employer?.value ?? "-") | \(job.details.map(\.value))"
        }
        fields.append("skills: \(cv.skills.map(\.value))")
        fields.append("languages: \(cv.languages.map(\.name.value))")
        fields.append("interests: \(cv.interests.map(\.value))")
        fields += result.unplaced.map { "not imported: \($0.text)" }
        return fields
    }

    /// A reading of Emma Clarke's CV, as `reading(_:)` lists it.
    private static func read(
        summary: String = "-", job: [String]? = nil, skills: [String] = [], languages: [String] = [],
        interests: [String] = [], shown: [String] = []
    ) -> [String] {
        var fields = ["name: Emma Clarke", "summary: \(summary)"]
        if let job { fields.append("job: Senior Electrician | Example Ltd | \(job)") }
        fields += ["skills: \(skills)", "languages: \(languages)", "interests: \(interests)"]
        return fields + shown.map { "not imported: \($0)" }
    }

    // MARK: Shapes

    /// "Skills" over nothing, then the Languages group and a group of skills of another name: a title the next sections
    /// go on from, when nothing above can run on into it.
    private static let languagesBetween: [Row] = [
        title("Skills"), title("Languages"), line("German C1"), title("Trade skills"), line("Welding"),
    ]
    /// "Skills" over nothing, then a row that repeats it.
    private static let repeatedRow: [Row] = [
        title("Skills"), [Cell(x: 46, text: "Skills", bold: false), Cell(x: 120, text: "Git, Docker", bold: false)],
    ]

    /// A reading of the shapes that end with `languagesBetween`.
    private static func readGroups(
        summary: String = "-", job: [String]? = nil, interests: [String] = [], shown: [String] = []
    ) -> [String] {
        read(summary: summary, job: job, skills: ["Welding"], languages: ["German"], interests: interests, shown: shown)
    }

    private static let open = "Electrician with focus on"
    private static let profile: [Row] = [title("Profile"), line(open)]
    private static func profile(ending mark: String) -> [Row] {
        [title("Profile"), line("Electrician with focus on wiring\(mark)")]
    }
    private static let rewired = "Rewired the operating theatres of a hospital"
    private static let job: [Row] = [
        title("Experience"), line("Senior Electrician"), line("Example Ltd, Leeds"), line("03/2019 – 05/2024"),
        line("• " + rewired),
    ]
    private static let header = "Emma Clarke · Curriculum Vitae"
    private static let broken = "Electrician with a focus on the main-"

    /// A row of two columns: the main one at 46 and a sidebar at 400.
    private static func beside(_ left: Row, _ right: String, bold: Bool = false) -> Row {
        left + [Cell(x: 400, text: right, bold: bold)]
    }

    private static let mainLines = [
        "Electrician with ten years of servicing switchboards", "and wiring in offices and hospitals",
    ]
    private static let mainColumn: [Row] = [
        title("Profile"), line(mainLines[0]), line(mainLines[1] + ", with a focus on"),
    ]
    private static let mainSummary = mainLines.joined(separator: " ")

    /// A title over nothing after a line that does not end a sentence, at the top of the next page: shown.
    static let shown: [Shape] = [
        Shape(name: "scan: an open sentence, then the Languages group", isScan: true, first: profile,
              second: languagesBetween, reading: readGroups(summary: open, shown: ["Skills"])),
        Shape(name: "scan: an open sentence, then a repeated row", isScan: true, first: profile, second: repeatedRow,
              reading: read(summary: open, skills: ["Git", "Docker"], shown: ["Skills"])),
        Shape(name: "a header repeated on both pages: an open sentence, then the Languages group", header: header,
              first: profile, second: languagesBetween, reading: readGroups(summary: open, shown: ["Skills"])),
        Shape(name: "two columns, the page turning in the main one: an open sentence, then the Languages group",
              first: [
                  beside(mainColumn[0], "Interests", bold: true), beside(mainColumn[1], "Cycling"),
                  beside(mainColumn[2], "Chess"),
              ],
              second: languagesBetween,
              reading: readGroups(summary: mainSummary + ", with a focus on", interests: ["Cycling", "Chess"],
                                  shown: ["Skills"])),
        Shape(name: "a bullet with no full stop, then the Languages group", first: job, second: languagesBetween,
              reading: readGroups(job: [rewired], shown: ["Skills"])),
        Shape(name: "a hyphen at the foot, then the Languages group", first: [title("Profile"), line(broken)],
              second: languagesBetween, reading: readGroups(summary: broken, shown: ["Skills"])),
    ]

    /// The sentence at the foot of page 1 ends with each mark that ends one, before each shape that hides a title.
    static let finished: [Shape] = [".", "!", "?", ":", ";"].flatMap { mark in
        let summary = "Electrician with focus on wiring\(mark)"
        return [
            Shape(name: "a sentence ending in \(mark), then the Languages group", first: profile(ending: mark),
                  second: languagesBetween, reading: readGroups(summary: summary)),
            Shape(name: "a sentence ending in \(mark), then a repeated row", first: profile(ending: mark),
                  second: repeatedRow, reading: read(summary: summary, skills: ["Git", "Docker"])),
        ]
    }

    /// A title over nothing that nothing above can run on into, and titles over their lines: read as on any page.
    static let kept: [Shape] = finished + [
        Shape(name: "scan: a finished sentence, then the Languages group", isScan: true, first: profile(ending: "."),
              second: languagesBetween, reading: readGroups(summary: "Electrician with focus on wiring.")),
        Shape(name: "a header repeated on both pages: a finished sentence, then the Languages group", header: header,
              first: profile(ending: "."), second: languagesBetween,
              reading: readGroups(summary: "Electrician with focus on wiring.")),
        // The name at the top of page 2 goes on in the summary; the title under it is on the same page, as on one page
        Shape(name: "the name at the top of page 2, then the Languages group", first: profile,
              second: [line("Emma Clarke")] + languagesBetween,
              reading: readGroups(summary: open + "\nEmma Clarke", shown: ["Skills"])),
        Shape(name: "the name at the top of page 2, a gap, then the Languages group", first: profile,
              second: [line("Emma Clarke"), blank] + languagesBetween,
              reading: readGroups(summary: open + "\nEmma Clarke")),
        Shape(name: "an open sentence, then a title over its line", first: profile,
              second: [title("Skills"), line("Git, Docker")], reading: read(summary: open, skills: ["Git", "Docker"])),
        Shape(name: "scan: an open sentence, then a title over its line", isScan: true, first: profile,
              second: [title("Skills"), line("Git, Docker")], reading: read(summary: open, skills: ["Git", "Docker"])),
        Shape(name: "an open sentence, then a job", first: profile, second: Array(job.dropLast()),
              reading: read(summary: open, job: [])),
        Shape(name: "an open sentence, then a language", first: profile,
              second: [title("Languages"), line("German C1")], reading: read(summary: open, languages: ["German"])),
        // The sidebar is read after the main column: its first title follows the end of a column, not of a page
        Shape(name: "two columns: the sidebar's title after the main column's open sentence", first: [
            beside(mainColumn[0], "Skills", bold: true), beside(mainColumn[1], "Languages", bold: true),
            beside(line(mainLines[1] + "."), "German C1"), beside([], "Trade skills", bold: true),
            beside([], "Welding"),
        ], second: [title("Interests"), line("Cycling and walking in the")], reading: readGroups(
            summary: mainSummary + ".", interests: ["Cycling and walking in the"]
        )),
        // The main column ends on page 1 and the sidebar starts on page 2: the end of a column, though a page turns too
        Shape(name: "two columns: the sidebar only on page 2, after the main column's open sentence on page 1",
              first: mainColumn, second: [
                  beside([], "Skills", bold: true), beside([], "Languages", bold: true), beside([], "German C1"),
                  beside([], "Trade skills", bold: true), beside([], "Welding"),
              ], reading: readGroups(summary: mainSummary + ", with a focus on")),
        Shape(name: "a title at the foot of page 1 over its line on page 2",
              first: profile(ending: ".") + [title("Skills")],
              second: [line("Git, Docker"), title("Languages"), line("German C1")], reading: read(
                  summary: "Electrician with focus on wiring.", skills: ["Git", "Docker"], languages: ["German"]
              )),
        // The title is under the open sentence on page 1, as on one page
        Shape(name: "an open sentence and a title at the foot of page 1, then the Languages group",
              first: profile + [title("Skills")], second: Array(languagesBetween.dropFirst()),
              reading: readGroups(summary: open, shown: ["Skills"])),
        Shape(name: "bullets across the page, then a title over its line", first: job,
              second: [line("• Installed the lighting of three offices"), title("Skills"), line("Git, Docker")],
              reading: read(job: [rewired, "Installed the lighting of three offices"], skills: ["Git", "Docker"])),
        Shape(name: "a bullet with a full stop, then the Languages group",
              first: job.dropLast() + [line("• \(rewired).")], second: languagesBetween,
              reading: readGroups(job: [rewired + "."])),
        Shape(name: "a word broken by a hyphen across the page, then the Languages group",
              first: [title("Profile"), line(broken)], second: [line("tenance of switchboards.")] + languagesBetween,
              reading: readGroups(summary: broken + "\ntenance of switchboards.")),
    ]

    @Test(
        "A title over nothing at the top of a page, after a line that does not end a sentence, is shown",
        arguments: shown
    )
    func titleAfterAnOpenLine(_ shape: Shape) async throws {
        try await expectReading(shape)
    }

    @Test(
        "A title at the turn of a page that nothing runs on into, or over its lines, reads as on any page",
        arguments: kept
    )
    func titleNothingRunsOnInto(_ shape: Shape) async throws {
        try await expectReading(shape)
    }

    /// The shape reads as it says; nothing is lost or shown twice; and the drawing is what the shape says: a header
    /// repeated on both pages is left out as such, and a sidebar is a column of its own.
    private func expectReading(_ shape: Shape) async throws {
        let found = try await importShape(shape)
        #expect(reading(found) == shape.reading)
        #expect(Coverage.lost(found).isEmpty, "\(Coverage.describe(Coverage.lost(found)))")
        #expect(Coverage.overlaps(found.unplaced).isEmpty, "\(Coverage.overlaps(found.unplaced))")
        let repeated = found.leftOut.filter { $0.reason == .repeatedOnPages }
        #expect(repeated.count == (shape.header == nil ? 0 : 2), "\(found.leftOut)")
        #expect(found.document.blocks.contains { $0.column == 1 } == shape.hasSidebar)
    }

    // MARK: Without pages

    /// The CV of the first shape pasted as text: a blank line where the page turned is a gap, and the title stays the
    /// next section's; with none, the sentence may run on into it, and it is shown. Pasted text has no pages, so this
    /// is the reading before #754.
    @Test("A pasted CV reads as before: a blank line where the page turned hides the title, none shows it", arguments: [
        ("\n\n", [String]()), ("\n", ["Skills"]),
    ])
    func pasted(turn: String, shown: [String]) throws {
        let groups = "Skills\nLanguages\nGerman C1\nTrade skills\nWelding"
        let text = "Emma Clarke\nemma.clarke@example.com\n\nProfile\n\(Self.open)\(turn)\(groups)"
        let found = try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText(text)
        #expect(reading(found) == Self.readGroups(summary: Self.open, shown: shown))
        #expect(Coverage.lost(found).isEmpty, "\(Coverage.describe(Coverage.lost(found)))")
    }
}
