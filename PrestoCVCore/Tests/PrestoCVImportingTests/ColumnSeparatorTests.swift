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
}
