import Testing
@testable import PrestoCVImporting

/// `SectionTables` alone: which lines of a section are rows of a table, which rows its header explains, and which lines
/// under a row are that row's description. What the import makes of them is in `TableHeaderTests`.
@Suite("Cutting a section into its tables and the lines between them")
struct SectionTablesTests {

    /// A part of a section as a test reads it. A line read by its dates is its text. A cell read by the header is
    /// `name: text`, after `>` where it opens an entry, and before `?` where the person checks it.
    private enum Shown: Equatable {
        case byHeader([String])
        case byDates([String])
        /// Rows the header does not explain, for the person to check.
        case flagged([String])

        init(_ part: SectionTables.Part) {
            switch part {
            case .columns(let lines): self = .byHeader(lines.map(Self.text))
            case .ordinary(let lines, false): self = .byDates(lines.map(Self.text))
            case .ordinary(let lines, true): self = .flagged(lines.map(Self.text))
            }
        }

        private static func text(of line: EntryReader.Line) -> String {
            let text = line.cells.map(\.text).joined(separator: " | ")
            guard let opensRow = line.opensRow else { return text }
            let name = line.label.map { "\($0): " } ?? ""
            return (opensRow ? "> " : "") + name + text + (line.isToCheck ? " ?" : "")
        }
    }

    /// The parts of the experience section with this text under its heading, and the text left out as markup.
    private func cut(
        _ text: String, headingsBy evidence: SectionTables.HeadingEvidence = .wholeEntry
    ) throws -> (parts: [Shown], markup: [String]) {
        let (document, sections) = pasted("Experience\n" + text)
        let section = try #require(sections.first { $0.kind == .experience })
        let lines = section.blocks.map { EntryReader.line($0, cells: section.cells(of: $0, in: document)) }
        let tables = SectionTables(lines: lines) {
            EntryReader.segments(of: EntryReader.Draft(head: [$0]), kind: .experience, by: .withSchoolLeaverTitles)
        }
        var findings = Findings(document: document)
        let parts = tables.parts(headingsBy: evidence, findings: &findings)
        return (parts.map(Shown.init), findings.leftOut.filter { $0.reason == .markup }.map(\.text))
    }

    private static let header = "| Period | Employer | Role |\n|---|---|---|\n"
    private static let teacher = "| 2020 – 2022 | City School | Teacher |\n"
    private static let teacherCells = ["> period: 2020 – 2022", "employer: City School", "role: Teacher"]

    // MARK: The header

    @Test("A header that names columns is markup, and each cell under it takes its column's name")
    func headerNamesTheColumns() throws {
        let found = try cut(Self.header + Self.teacher)

        #expect(found.parts == [.byHeader(Self.teacherCells)])
        #expect(found.markup.count == 1)
        #expect(found.markup.first?.contains("Employer") == true)
    }

    @Test("A column with an unknown name keeps its cells with no name")
    func unknownColumn() throws {
        let found = try cut("| Period | Alpha | Role |\n|---|---|---|\n" + Self.teacher)

        #expect(found.parts == [.byHeader(["> period: 2020 – 2022", "City School", "role: Teacher"])])
    }

    @Test("Under a header with no known name the columns are left to their order: the rows are flagged")
    func noKnownColumn() throws {
        let header = "| Alpha | Beta | Gamma |\n|---|---|---|\n"
        let found = try cut(header + Self.teacher + "| 2018 – 2020 | Acme | Tutor |")

        #expect(found.parts == [.flagged(["2020 – 2022 | City School | Teacher", "2018 – 2020 | Acme | Tutor"])])
    }

    @Test("Each table is read by its own header, and is a part of its own")
    func twoTables() throws {
        let found = try cut(Self.header + Self.teacher + "| Role | Employer |\n|---|---|\n| Tutor | Acme |")

        #expect(found.parts == [.byHeader(Self.teacherCells), .byHeader(["> role: Tutor", "employer: Acme"])])
        #expect(found.markup.count == 2)
    }

    // MARK: Rows the header does not explain

    @Test("A row whose period stands in another column is flagged, and the header still reads the row after it")
    func contradictedHeader() throws {
        let found = try cut(Self.header + "| Tutor | Acme | 2018 – 2020 |\n" + Self.teacher)

        #expect(found.parts == [.flagged(["Tutor | Acme | 2018 – 2020"]), .byHeader(Self.teacherCells)])
    }

    @Test("After a gap, a row whose period stands in another column ends the table")
    func contradictedHeaderAfterAGap() throws {
        let after = "\n| Tutor | Acme | 2018 – 2020 |\n| 2016 – 2018 | Example | Clerk |"
        let found = try cut(Self.header + Self.teacher + after)

        #expect(found.parts == [
            .byHeader(Self.teacherCells), .byDates(["Tutor | Acme | 2018 – 2020", "2016 – 2018 | Example | Clerk"]),
        ])
    }

    @Test("After a gap, a period that one omitted cell moves by a column does not contradict the header")
    func omittedCell() throws {
        let table = "| Role | Employer | Period |\n|---|---|---|\n| Teacher | City School | 2020 – 2022 |\n"
        let found = try cut(table + "\n| Tutor | 2018 – 2020 |")

        #expect(found.parts == [
            .byHeader(["> role: Teacher", "employer: City School", "period: 2020 – 2022"]),
            .flagged(["Tutor | 2018 – 2020"]),
        ])
    }

    // MARK: Headings between rows

    @Test("After a gap, a short row that names a column is a heading: the rows after it are read without the header",
          arguments: ["Role", "Summary"])
    func headingAfterAGap(word: String) throws {
        let found = try cut(Self.header + Self.teacher + "\n| Selected work | \(word) |\n" + Self.teacher)

        #expect(found.parts == [
            .byHeader(Self.teacherCells),
            .flagged(["Selected work | \(word)", "2020 – 2022 | City School | Teacher"]),
        ])
    }

    @Test("After a gap, a short row that names no column leaves the rows after it to the header, to check")
    func shortRowAfterAGap() throws {
        let found = try cut(Self.header + Self.teacher + "\n| Acme | Tutor |\n" + Self.teacher)

        #expect(found.parts == [
            .byHeader(Self.teacherCells), .flagged(["Acme | Tutor"]), .byHeader(Self.teacherCells.map { $0 + " ?" }),
        ])
    }

    @Test("A row two cells short is a row of the table right under another, and ends the table after a gap")
    func muchShorterRow() throws {
        let header = "| Period | Employer | Role | Tasks |\n|---|---|---|---|\n"
        let row = "| 2020 – 2022 | City School | Teacher | Ran workshops |\n"
        let cells = Self.teacherCells + ["duties: Ran workshops"]

        #expect(try cut(header + row + "| Acme | Tutor |\n" + row).parts
            == [.byHeader(cells), .flagged(["Acme | Tutor"]), .byHeader(cells)])
        #expect(try cut(header + row + "\n| Acme | Tutor |\n" + row).parts
            == [.byHeader(cells), .byDates(["Acme | Tutor", "2020 – 2022 | City School | Teacher | Ran workshops"])])
    }

    // MARK: Lines under a row

    @Test("A line with no date right under a row goes on with it, and the table goes on after it")
    func continuedRow() throws {
        let found = try cut(Self.header + Self.teacher + "Supported pupils\n" + Self.teacher)

        #expect(found.parts == [.byHeader(Self.teacherCells + ["Supported pupils"] + Self.teacherCells)])
    }

    @Test("A line with no date under a flagged row is flagged with it")
    func continuedFlaggedRow() throws {
        let found = try cut(Self.header + "| Tutor | Acme | 2018 – 2020 |\nSupported pupils")

        #expect(found.parts == [.flagged(["Tutor | Acme | 2018 – 2020", "Supported pupils"])])
    }

    @Test("A line after a gap, or with a date, ends the table",
          arguments: ["\nSupported pupils", "Tutor at Acme, 2018 – 2020"])
    func lineOfItsOwn(line: String) throws {
        let found = try cut(Self.header + Self.teacher + line)

        #expect(found.parts == [.byHeader(Self.teacherCells), .byDates([line.replacing("\n", with: "")])])
    }

    @Test("The lines right above a date are its heading, and a description further up stays the row's")
    func headingOfTheNextEntry() throws {
        let found = try cut(Self.header + Self.teacher + "Supported pupils\nHarbor Systems Ltd\nPlanner\n2015 – 2017")

        #expect(found.parts == [
            .byHeader(Self.teacherCells + ["Supported pupils"]),
            .byDates(["Harbor Systems Ltd", "Planner", "2015 – 2017"]),
        ])
    }

    @Test("A role written under the dates leaves the line above the employer to the row, by the whole entry alone")
    func roleUnderTheDates() throws {
        let text = Self.header + Self.teacher + "Supported pupils\nHarbor Systems Ltd\n2015 – 2017\nPlanner"
        let next = ["Harbor Systems Ltd", "2015 – 2017", "Planner"]

        #expect(try cut(text, headingsBy: .wholeEntry).parts
            == [.byHeader(Self.teacherCells + ["Supported pupils"]), .byDates(next)])
        #expect(try cut(text, headingsBy: .linesAbove).parts
            == [.byHeader(Self.teacherCells), .byDates(["Supported pupils"] + next)])
    }

    @Test("Above a role under the dates, a line that may name a part of a heading stays with the next entry")
    func lineThatMayNameAPart() throws {
        let found = try cut(Self.header + Self.teacher + "Bradford\nHarbor Systems Ltd\n2015 – 2017\nPlanner")

        #expect(found.parts == [
            .byHeader(Self.teacherCells), .byDates(["Bradford", "Harbor Systems Ltd", "2015 – 2017", "Planner"]),
        ])
    }

    // MARK: Telling two cuts apart

    @Test("Two cuts of one section differ where a line changes part")
    func blocksOfTheParts() throws {
        let (document, _) = pasted("Teacher\nTutor")
        let lines = document.blocks.map { EntryReader.line($0, cells: []) }
        let cuts: [[SectionTables.Part]] = [
            [.columns(lines)], [.ordinary(lines, true)], [.ordinary(lines, false)],
            [.ordinary([lines[0]], false), .ordinary([lines[1]], true)],
        ]

        #expect(Set(cuts.map { $0.map(\.blocks) }).count == cuts.count)
    }
}
