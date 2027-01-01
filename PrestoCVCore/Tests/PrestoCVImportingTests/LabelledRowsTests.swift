import Testing
@testable import PrestoCVImporting

/// `LabelledRows` alone: where the rows of an entry begin and end, and which part of it each value is. What the whole
/// import makes of a labelled CV is in `LabelledRowTests`, and of a table in `TableHeaderTests`.
@Suite("Reading the entries of rows that name their values")
struct LabelledRowsTests {

    /// What the rows give, as a test reads it: each entry as `part: text`, its parts before its details, then the text
    /// not imported. `?` is a value to check, and the last line of an entry its own check.
    private struct Shown: Equatable {
        var entries: [[String]] = []
        var unplaced: [String] = []
    }

    /// Reads the lines under a heading of the kind. `prepare` sets what the readers before this one tell of a line, by
    /// its text.
    private func read(
        _ text: String, kind: EntryReader.Kind = .experience, doubtful: String? = nil, leftOut: String? = nil,
        opensRow: [String: Bool] = [:], toCheck: String? = nil
    ) throws -> Shown {
        let (document, sections) = pasted((kind == .experience ? "Experience\n" : "Education\n") + text)
        var section = try #require(sections.first { $0.kind == (kind == .experience ? .experience : .education) })
        #expect(section.blocks.count == text.split(separator: "\n").count, "every line is in the section")
        let lines = section.blocks.map { block in
            var line = EntryReader.line(block, cells: section.cells(of: block, in: document))
            let written = document.text(of: block.span)
            line.opensRow = opensRow[written]
            line.isToCheck = written == toCheck
            return line
        }
        section.doubtfulHeadings = Set(section.blocks.filter { document.text(of: $0.span) == doubtful }.map(\.index))
        var findings = Findings(document: document)
        for cell in lines.flatMap(\.cells) {
            if let leftOut, let range = cell.text.range(of: leftOut) {
                findings.leaveOut(cell.sub(range), .computedDuration)
            }
        }

        LabelledRows(section: section, kind: kind).read(lines, into: &findings)

        let jobs = findings.cv.experience.map {
            Self.entry(["role": $0.role, "employer": $0.employer, "place": $0.location],
                       $0.period, $0.details, $0.check)
        }
        let studies = findings.cv.education.map {
            Self.entry(["degree": $0.degree, "school": $0.school, "place": $0.location],
                       $0.period, $0.details, $0.check)
        }
        return Shown(entries: jobs + studies, unplaced: findings.unplaced.map(\.text))
    }

    private static func entry(
        _ parts: KeyValuePairs<String, Sourced<String>?>, _ period: Sourced<ImportedPeriod>?,
        _ details: [Sourced<String>], _ check: CheckReason?
    ) -> [String] {
        let named = parts.compactMap { name, value in value.map { "\(name): \($0.value)" } }
        let dates = period.map { ["period: \($0.value.traceText)" + ($0.check == nil ? "" : " ?")] } ?? []
        return named + dates + details.map { "detail: \($0.value)" + ($0.check == nil ? "" : " ?") }
            + (check.map { ["check: \($0)"] } ?? [])
    }

    // MARK: The label of a line

    @Test("A label is the first cell, or the words before a colon in a line of one cell",
          arguments: [
            ("Employer\tHarbor Systems\tLeeds", "employer: Harbor Systems | Leeds"),
            ("Employer: Harbor Systems", "employer: Harbor Systems"), ("Role : Planner: night", "role: Planner: night"),
            ("Employer:", "employer: "), ("Employer: Harbor Systems\tLeeds", nil),
            ("Harbor Systems", nil), ("Motto: Planner", nil),
          ] as [(String, String?)])
    func label(line: String, reads expected: String?) throws {
        let (document, sections) = pasted("Experience\n" + line)
        let section = try #require(sections.first { $0.kind == .experience })
        let found = LabelledRows.label(of: section.cells(of: try #require(section.blocks.first), in: document))

        #expect(found.map { "\($0.0): " + $0.1.map(\.text).joined(separator: " | ") } == expected)
    }

    @Test("A line with no cell has no label")
    func noCell() {
        #expect(LabelledRows.label(of: []) == nil)
    }

    // MARK: Where an entry begins

    @Test("A period opens an entry, whatever the rows before it name")
    func periodOpens() throws {
        let found = try read("Role: Planner\nPeriod: 2018 – 2021\nRole: Technician\nPeriod: 2015 – 2018")

        #expect(found.entries == [
            ["role: Planner"], ["role: Technician", "period: 2018 – 2021"], ["period: 2015 – 2018"],
        ])
    }

    @Test("A second employer opens an entry, and a first one does not")
    func secondEmployerOpens() throws {
        let found = try read("Role: Planner\nEmployer: Harbor Systems\nEmployer: Marlow Studio\nRole: Assistant")

        #expect(found.entries == [
            ["role: Planner", "employer: Harbor Systems"], ["role: Assistant", "employer: Marlow Studio"],
        ])
    }

    @Test("A second school opens an entry; an employer beside a school is a detail of it")
    func secondSchoolOpens() throws {
        let rows = "Degree: BSc Biology\nSchool: Riverside College\nEmployer: Harbor Systems\nSchool: Elm College"
        let found = try read(rows, kind: .education)

        #expect(found.entries == [
            ["degree: BSc Biology", "school: Riverside College", "detail: Harbor Systems"], ["school: Elm College"],
        ])
    }

    @Test("Where a table tells which cell opens an entry, its word goes before the labels")
    func tableTellsWhatOpens() throws {
        let found = try read("Role: Planner\nPeriod: 2018 – 2021\nRole: Technician",
                             opensRow: ["Role: Planner": true, "Period: 2018 – 2021": false, "Role: Technician": true])

        #expect(found.entries == [["role: Planner", "period: 2018 – 2021"], ["role: Technician"]])
    }

    @Test("A label alone names the next line, and only that one")
    func labelAlone() throws {
        let found = try read("Role:\nPlanner\nHarbor Systems")

        #expect(found.entries == [["role: Planner", "detail: Harbor Systems"]])
    }

    @Test("A label alone gives way to the next line's own label")
    func labelAloneBeforeALabel() throws {
        #expect(try read("Role:\nEmployer: Harbor Systems").entries == [["employer: Harbor Systems"]])
    }

    @Test("Labels with no value give no entry")
    func labelsAlone() throws {
        #expect(try read("Role:\nEmployer:") == Shown())
    }

    // MARK: The parts of an entry

    @Test("A second role is a detail, and so is every value with a label no part takes")
    func details() throws {
        let found = try read("Role\tPlanner\tnights\nRole\tTutor\tdays\nSector: Transport\nTasks: Plans the shifts")

        #expect(found == Shown(entries: [[
            "role: Planner", "detail: nights", "detail: Tutor", "detail: days", "detail: Transport",
            "detail: Plans the shifts",
        ]]))
    }

    @Test("What follows the employer's first comma is the place, whole, and its other cells are not imported")
    func placeOfTheEmployer() throws {
        let found = try read("Employer\tHarbor Systems, Leeds, England\tnight shifts")

        #expect(found.entries == [["employer: Harbor Systems", "place: Leeds, England"]])
        #expect(found.unplaced == ["night shifts"])
    }

    @Test("The first place stays, and any other is text not imported")
    func secondPlace() throws {
        let found = try read("Location\tHull\tnorth\nEmployer: Harbor Systems, Leeds\nLocation: York")

        #expect(found.entries == [["employer: Harbor Systems", "place: Hull"]])
        #expect(found.unplaced == ["north", "Leeds", "York"])
    }

    @Test("What a period's row says beside the period is text not imported, but for what is left out already")
    func besideThePeriod() throws {
        let row = "Period\tsummers 2018 – 2021 (3 years)\tpart time"

        let found = try read(row)
        let withoutTheDuration = try read(row, leftOut: "(3 years)")

        #expect(found.entries == [["period: 2018 – 2021"]])
        #expect(found.unplaced == ["summers", "3 years", "part time"])
        #expect(withoutTheDuration.unplaced == ["summers", "part time"])
    }

    @Test("A range after a software name is the period of its row, and the name is text not imported")
    func softwareRange() throws {
        #expect(try read("Period: Unity 9.10 – 9.12")
            == Shown(entries: [["period: 2010-09 – 2012-09"]], unplaced: ["Unity"]))
    }

    @Test("A row with no date, and a second period in one entry, are details to check")
    func periodsToCheck() throws {
        let found = try read("Period: two summers\nPeriod: 2018 – 2021\nPeriod: 2015 – 2018",
                             opensRow: ["Period: 2018 – 2021": false, "Period: 2015 – 2018": false])

        #expect(found == Shown(entries: [["period: 2018 – 2021", "detail: two summers ?", "detail: 2015 – 2018 ?"]]))
    }

    @Test("A period with an open end, and one written backwards, are read and are to check")
    func doubtfulPeriods() throws {
        let found = try read("Period\t2019 –\nPeriod: 2021 – 2018\nPeriod: 2015")

        #expect(found.entries == [["period: 2019 – ?"], ["period: 2021 – 2018 ?"], ["period: 2015"]])
    }

    // MARK: What the person checks

    @Test("Only the entry with a line that may be a heading is to check, though the line is a label alone",
          arguments: ["Employer:", "Harbor Systems"])
    func doubtfulHeading(line: String) throws {
        let found = try read("Role: Planner\nPeriod: 2018\nEmployer:\nHarbor Systems\nPeriod: 2015", doubtful: line)

        #expect(found.entries == [
            ["role: Planner"], ["employer: Harbor Systems", "period: 2018", "check: headingUnsure"], ["period: 2015"],
        ])
    }

    @Test("Only the entry with a table row to check is to check, and a doubtful heading in it is the reason given")
    func rowToCheck() throws {
        let text = "Role: Planner\nPeriod: 2018\nEmployer: Harbor Systems\nPeriod: 2015"
        let row = "Employer: Harbor Systems"
        func expected(_ check: String) -> [[String]] {
            [["role: Planner"], ["employer: Harbor Systems", "period: 2018", "check: " + check], ["period: 2015"]]
        }

        #expect(try read(text, toCheck: row).entries == expected("roleOrEmployerByOrder"))
        #expect(try read(text, doubtful: "Period: 2018", toCheck: row).entries == expected("headingUnsure"))
    }
}
