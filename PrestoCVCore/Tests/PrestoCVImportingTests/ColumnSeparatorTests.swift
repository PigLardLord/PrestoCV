import Foundation
import Testing
@testable import PrestoCVImporting

/// A text whose two columns were pasted side by side, a line holding a piece of each (#660): read column after column,
/// and left as it is when it does not show that layout.
@Suite("Two columns pasted side by side")
struct ColumnSeparatorTests {

    /// A line of the pasted layout: the sidebar's piece padded to the cut, then the main column's.
    private func row(_ left: String, _ right: String = "") -> String {
        right.isEmpty ? left : left.padding(toLength: 34, withPad: " ", startingAt: 0) + right
    }

    private var twoColumns: [String] {
        [
            "Ana Example", "Nurse", "",
            row("ana@example.com", "Summary"),
            row("Lisbon", "Nurse with ten years on wards."),
            row("", "Experience"),
            row("Skills", "Acme Hospital"),
            row("Triage", "Staff Nurse"),
            row("Wound care", "01/2020 - Present"),
            row("", "Led a team of four nurses on the"),
            row("Languages", "night shift."),
            row("English", ""),
            row("", "Education"),
            row("", "University of Lisbon"),
        ]
    }

    private func words(_ lines: [String]) -> [String] {
        lines.flatMap { $0.split(whereSeparator: \.isWhitespace).map(String.init) }.sorted()
    }

    // MARK: The rule

    @Test("The lines above the first split line stay, then the left column, then the right")
    func order() {
        let lines = ColumnSeparator.separated(twoColumns)
        #expect(lines == [
            "Ana Example", "Nurse", "",
            "ana@example.com", "Lisbon", "Skills", "Triage", "Wound care", "Languages", "English", "",
            "Summary", "Nurse with ten years on wards.", "Experience", "Acme Hospital", "Staff Nurse", "01/2020 - Present",
            "Led a team of four nurses on the", "night shift.", "Education", "University of Lisbon",
        ])
    }

    @Test("No word of the text is lost or added")
    func nothingLost() {
        #expect(words(ColumnSeparator.separated(twoColumns)) == words(twoColumns))
    }

    @Test("A line of the main column indented beyond the cut keeps its place in that column")
    func indentedBullet() {
        var lines = twoColumns
        lines[9] = row("", "  - Led a team of four nurses on the")
        let separated = ColumnSeparator.separated(lines)
        #expect(separated.contains("- Led a team of four nurses on the") || separated.contains("  - Led a team of four nurses on the"))
        #expect(separated.firstIndex(of: "Summary")! > separated.firstIndex(of: "English")!)
    }

    // MARK: Doubt leaves the text as it is

    @Test("A text with a date set apart on the right of its lines is no two columns")
    func datesOnTheRight() {
        let lines = [
            "Ana Example", "Nurse", "", "Experience",
            "Acme Hospital                                  2020 - 2023",
            "Staff Nurse", "- Led a team",
            "Beta Clinic                                    2017 - 2020",
            "Nurse", "- Gave care",
            "Gamma Clinic                                   2014 - 2017",
            "Assistant", "- Took notes",
        ]
        #expect(ColumnSeparator.separated(lines) == lines)
    }

    @Test("A line that crosses the cut after the columns began leaves the text as it is")
    func crossingLine() {
        var lines = twoColumns
        lines[8] = "Wound care and every other kind of nursing care that 01/2020 - Present"
        #expect(ColumnSeparator.separated(lines) == lines)
    }

    @Test("Too few split lines are no two columns")
    func fewLines() {
        let lines = Array(twoColumns.prefix(6))
        #expect(ColumnSeparator.separated(lines) == lines)
    }

    @Test("A text with tabs is a table, not two columns")
    func tabs() {
        let lines = twoColumns.map { $0.replacingOccurrences(of: "   ", with: "\t") }
        #expect(ColumnSeparator.separated(lines) == lines)
    }

    @Test("A one-column text reads as it did: every text fixture of the corpus but the two-column ones is left as it is")
    func oneColumnFixturesUnchanged() throws {
        var checked = 0
        for entry in try Corpus.entries() where entry.kind == "text" && entry.form != "twocolumn" {
            let lines = PlainTextReader.lines(of: try Corpus.text(of: entry))
            #expect(ColumnSeparator.separated(lines) == lines, "\(entry.id) was cut into columns")
            checked += 1
        }
        #expect(checked > 50)
    }

    // MARK: The import

    @Test("A pasted two-column text gives the job of its main column, with its dates and its details")
    func pastedJob() throws {
        let result = try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText(twoColumns.joined(separator: "\n"))
        #expect(result.cv.experience.count == 1)
        #expect(result.cv.experience.first?.role?.value == "Staff Nurse")
        #expect(result.cv.experience.first?.employer?.value == "Acme Hospital")
        #expect(result.cv.skills.map(\.value) == ["Triage", "Wound care"])
        #expect(result.cv.education.count == 1)
    }

    @Test("A two-column fixture gives the jobs and the schools its truth states")
    func fixtures() throws {
        var checked = 0
        for entry in try Corpus.entries() where entry.form == "twocolumn" {
            let expected = try Corpus.expected(of: entry)
            let result = try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText(try Corpus.text(of: entry))
            #expect(result.cv.experience.count == expected.experience.count, "\(entry.id): jobs")
            #expect(result.cv.experience.map { $0.role?.value } == expected.experience.map(\.role), "\(entry.id): roles")
            #expect(result.cv.education.count == expected.education.count, "\(entry.id): schools")
            #expect(result.ungrounded.isEmpty, "\(entry.id): values the gate refused: \(result.ungrounded)")
            checked += 1
        }
        #expect(checked == 6)
    }

    // MARK: One column with a piece set apart on the right: read as without the rule (#660 review)

    private func importText(_ lines: [String]) throws -> ImportResult {
        try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText(lines.joined(separator: "\n"))
    }

    private func pad(_ left: String, _ right: String) -> String { left.padding(toLength: 40, withPad: " ", startingAt: 0) + right }

    @Test("Seven jobs with their dates right-aligned and short body lines keep their periods")
    func datesOnTheRightOfJobs() throws {
        var lines = ["Ana Example", "Nurse", "", "Experience"]
        for year in 2005..<2019 where (year - 2005) % 2 == 0 {
            lines += [pad("Staff Nurse", "\(year) – \(year + 2)"), "Acme Hospital, Lisbon", "- Cared for patients", ""]
        }
        lines += ["Education", "University of Lisbon", "BSc Nursing", "2000 - 2004"]
        let result = try importText(lines)
        #expect(result.cv.experience.count == 7)
        #expect(result.cv.experience.allSatisfy { $0.period != nil })
        #expect(result.cv.education.count == 1)
    }

    @Test("Seven jobs with the employer and place on the left and the dates on the right keep their periods")
    func employerAndDates() throws {
        var lines = ["Ana Example", "Nurse", "", "Experience"]
        for index in 0..<7 {
            lines += [pad("Acme Hospital, Lisbon", String(format: "%02d/20%02d - %02d/20%02d", 1, 5 + index, 12, 6 + index)), "Staff Nurse", "- Cared for patients", ""]
        }
        lines += ["Education", "University of Lisbon", "BSc Nursing", "2000 - 2004"]
        let result = try importText(lines)
        #expect(result.cv.experience.count == 7)
        #expect(result.cv.experience.allSatisfy { $0.period != nil })
        #expect(result.cv.education.count == 1)
    }

    @Test("A cut that would lose a period is refused by the reading itself, whatever the pieces look like")
    func arbiter() throws {
        var lines = ["Ana Example", "Nurse", "", "Experience"]
        for year in stride(from: 2005, to: 2019, by: 2) {
            lines += [pad("Staff Nurse", "01 March \(year) – 05 June \(year + 2)"), "Lisbon"]
        }
        lines += ["Education", "University of Lisbon", "BSc Nursing", "2000 - 2004"]
        let result = try importText(lines)
        #expect(result.cv.experience.count == 7)
        #expect(result.cv.experience.allSatisfy { $0.period != nil })
        #expect(result.cv.education.count == 1)
    }

    @Test("A table of skills with their levels is not two columns")
    func skillsTable() throws {
        let lines = ["Ana Example", "Nurse", "", "Skills"] + ["Swift", "Kotlin", "Python", "Go", "Rust", "Java"].enumerated().map { pad($1, ["Expert", "Good", "Basic", "Good", "Basic", "Expert"][$0]) }
            + ["", "Experience", "Staff Nurse", "Acme Hospital, Lisbon", "2020 - 2023", "- Cared for patients",
               "", "Education", "University of Lisbon", "BSc Nursing", "2010 - 2014"]
        let result = try importText(lines)
        #expect(result.cv.experience.count == 1)
        #expect(result.cv.education.count == 1)
        #expect(result.cv.skills.map(\.value) == ["Swift", "Kotlin", "Python", "Go", "Rust", "Java"])
    }

    @Test("A piece that is only a date, a level or a short token is attached to its line, not a column of content")
    func shortPiecesAreNoColumn() {
        let skills = ["Swift", "Kotlin", "Python", "Go", "Rust", "Java"].map { pad($0, "Expert") }
        #expect(ColumnSeparator.separated(skills) == skills)
        let dates = (0..<7).map { pad("Staff Nurse", "\(2000 + $0) – \(2001 + $0)") }
        #expect(ColumnSeparator.separated(dates) == dates)
    }

    @Test("Contact lines laid out in two columns are not two columns of content")
    func contactsInTwoColumns() throws {
        let lines = ["Ana Example", "Nurse", "",
                     pad("Phone: +351 912 000 101", "Single"), pad("ana@example.com", "Nationality: Portuguese"),
                     pad("linkedin.com/in/ana-example", "Born: Lisbon"), pad("www.ana-example.com", "Licence B"),
                     pad("Rua Exemplo 1", "Lisbon"), pad("Porto", "Portugal"),
                     "", "Experience", "Staff Nurse", "Acme Hospital, Lisbon", "2020 - 2023", "- Cared for patients",
                     "", "Education", "University of Lisbon", "BSc Nursing", "2010 - 2014"]
        let result = try importText(lines)
        #expect(result.cv.experience.count == 1)
        #expect(result.cv.education.count == 1)
        #expect(result.cv.person.phone != nil)
    }
}
