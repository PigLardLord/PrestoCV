import Testing
@testable import PrestoCVImporting

/// Entries written as rows of a label and its value, as a Europass or a filled-in form gives them: each value goes to
/// the part its label names, and a value with no free part stays visible. Every CV here is invented.
@Suite("Reading entries from labelled rows")
struct LabelledRowTests {

    private func importText(_ text: String) throws -> ImportResult {
        try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText(text)
    }

    private func years(_ start: Int, _ end: Int) -> ImportedPeriod {
        ImportedPeriod(start: YearMonth(year: start, month: nil), end: .date(YearMonth(year: end, month: nil)))
    }

    @Test("A label alone on its line names the value on the next line, job after job")
    func labelAboveItsValue() throws {
        let result = try importText("""
        Work Experience
        Period:
        2018 – 2021
        Employer:
        Harbor Systems
        Position:
        Technician
        Period:
        2015 – 2018
        Employer:
        Marlow Studio
        Position:
        Assistant
        """)
        let jobs = result.cv.experience
        #expect(jobs.map(\.period?.value) == [years(2018, 2021), years(2015, 2018)])
        #expect(jobs.map(\.employer?.value) == ["Harbor Systems", "Marlow Studio"])
        #expect(jobs.map(\.role?.value) == ["Technician", "Assistant"])
        #expect(result.unplaced.isEmpty)
        #expect(Coverage.lost(result).isEmpty)
    }

    @Test("The place has a row of its own; a second place stays visible as text not imported")
    func placeRow() throws {
        let result = try importText("""
        Work Experience
        Period: 2018 – 2021
        Employer: Harbor Systems
        Position: Technician
        Location: Leeds
        Period: 2015 – 2018
        Employer: Marlow Studio, York
        Position: Assistant
        Location: Hull
        """)
        #expect(result.cv.experience.map(\.location?.value) == ["Leeds", "York"])
        #expect(result.unplaced.map(\.text) == ["Hull"])
        #expect(Coverage.lost(result).isEmpty)
    }

    @Test("A period in words is kept as a detail to check, not dropped and not made a date")
    func periodInWords() throws {
        let result = try importText("""
        Work Experience
        Period: two summers
        Employer: Harbor Systems
        Position: Technician
        """)
        let job = try #require(result.cv.experience.first)
        #expect(job.employer?.value == "Harbor Systems")
        #expect(job.period == nil)
        #expect(job.details.map(\.value) == ["two summers"])
        #expect(job.details.map(\.check) == [.periodUnreadable])
    }

    @Test("A training with a school and a firm keeps the school as the school and the firm as a detail")
    func schoolAndFirm() throws {
        let result = try importText("""
        Education
        Period: 2015 – 2018
        School: Riverside College
        Qualification: Diploma in Mechanics
        Employer: Harbor Systems
        """)
        #expect(result.cv.education.count == 1)
        let training = try #require(result.cv.education.first)
        #expect(training.school?.value == "Riverside College")
        #expect(training.degree?.value == "Diploma in Mechanics")
        #expect(training.details.map(\.value) == ["Harbor Systems"])
        #expect(Coverage.lost(result).isEmpty)
    }

    @Test("A period that ends before it starts keeps its first date, and no word of the row is lost")
    func backwardsPeriod() throws {
        let result = try importText("""
        Work Experience
        Period: 2021 – 2018
        Employer: Harbor Systems
        Position: Technician
        """)
        let period = try #require(result.cv.experience.first?.period)
        // What the import does today, not what it should do: the end is dropped with nothing to check (#886).
        #expect(period.value == ImportedPeriod(start: YearMonth(year: 2021, month: nil), end: nil))
        #expect(period.check == nil)
        #expect(Coverage.lost(result).isEmpty)
    }
}
