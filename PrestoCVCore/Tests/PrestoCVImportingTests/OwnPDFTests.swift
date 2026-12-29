import Foundation
import Testing
@testable import PrestoCVImporting

/// A CV exported by the app and imported again (#983): the words and boxes PDFKit reads in the app's own PDFs, one
/// invented person per heading language in each bundled design (`ImportFixtures/own-pdfs`). On the Mac,
/// `OwnPDFRoundTripTests` prints and imports for real.
@Suite("Importing the app's own PDFs")
struct OwnPDFTests {

    private static let designs = ["compact", "minimal", "modern", "professional"]
    private static let languages = ["de", "en", "es", "fr", "it", "pt"]

    private static func expected(_ language: String) throws -> Corpus.Expected {
        let file = try Corpus.directory.appendingPathComponent("own-pdfs/\(language).expected.json")
        return try JSONDecoder().decode(Corpus.Expected.self, from: Data(contentsOf: file))
    }

    private static func imported(_ pages: [ExtractedPage]) async throws -> ImportResult {
        try await ImportCV(pdfReader: ScriptedPDFReader(layout: .pages(pages)), limits: .standard).importPDF(Data([1]))
    }

    @Test("Every field of a CV comes back from its PDF, in each design and heading language",
          arguments: designs, languages)
    func everyFieldComesBack(design: String, language: String) async throws {
        let want = try Self.expected(language)

        let result = try await Self.imported(try Corpus.pages(at: "own-pdfs/\(language)-\(design).layout.json"))

        let person = result.cv.person
        #expect(person.name?.value == want.person.name)
        // Modern prints the title in capitals, and its PDF holds no other form of it
        #expect(person.title?.value == (design == "modern" ? want.person.title?.uppercased() : want.person.title))
        #expect(person.email?.value.value == want.person.email)
        #expect(person.phone?.value.value == want.person.phone)
        #expect(person.location?.value == want.person.location)
        #expect(person.links.map(\.address.value.value) == want.person.links)
        #expect(person.summary?.value == want.person.summary)
        #expect(result.cv.experience.map { [$0.role?.value, $0.employer?.value, $0.location?.value] }
            == want.experience.map { [$0.role, $0.employer, $0.location] })
        #expect(result.cv.experience.map(\.details.count) == want.experience.map(\.details))
        #expect(result.cv.experience.map(\.period?.value) == want.experience.map { Self.period($0.start, $0.end) })
        #expect(result.cv.education.map { [$0.degree?.value, $0.school?.value] }
            == want.education.map { [$0.degree, $0.school] })
        #expect(result.cv.education.map(\.period?.value) == want.education.map { Self.period($0.start, $0.end) })
        #expect(result.cv.skills.map(\.value) == want.skills)
        #expect(result.cv.languages.map(\.name.value) == want.languages.map(\.name))
        #expect(result.cv.interests.map(\.value) == want.interests)
        #expect(result.unplaced.map(\.text) == [])
        #expect(Coverage.describe(Coverage.lost(result)) == [])
    }

    private static func period(_ start: [Int?], _ end: Corpus.Expected.End) -> ImportedPeriod? {
        func date(_ parts: [Int?]) -> YearMonth? {
            guard let first = parts.first, let year = first else { return nil }
            return YearMonth(year: year, month: parts.count > 1 ? parts[1] : nil)
        }
        guard let first = date(start) else { return nil }
        return switch end {
        case .current: ImportedPeriod(start: first, end: .current)
        case .date(let parts): ImportedPeriod(start: first, end: date(parts).map { .date($0) })
        case .none: ImportedPeriod(start: first, end: nil)
        }
    }

    // MARK: Nothing disappears silently

    @Test("A line in capitals read as a heading the import does not know is shown under the text not imported")
    func anUnknownHeadingIsShown() async throws {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: 20)
        sketch.put("anna@example.com", x: 50, y: 80)
        sketch.put("REGISTERED NURSE", x: 50, y: 110, size: 13, bold: true)
        sketch.put("Night shifts in a ward of thirty beds.", x: 50, y: 135)

        let result = try await Self.imported([sketch.page])

        #expect(result.cv.person.title == nil)
        #expect(result.unplaced.map(\.text) == ["REGISTERED NURSE", "Night shifts in a ward of thirty beds."])
    }

    @Test("The document's own title in capitals is no lost heading", arguments: ["CURRICULUM VITAE", "LEBENSLAUF"])
    func theDocumentTitleIsNotShown(title: String) async throws {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: 20)
        sketch.put("anna@example.com", x: 50, y: 80)
        sketch.put(title, x: 50, y: 110, size: 13, bold: true)
        sketch.put("Night shifts in a ward of thirty beds.", x: 50, y: 135)

        #expect(try await Self.imported([sketch.page]).unplaced.contains { $0.text == title } == false)
    }

    // MARK: The title in capitals

    /// A head with a line in capitals under the name, then what follows it.
    private static func head(_ title: [String], nameSize: Double = 24, then lines: [String]) -> ExtractedPage {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: nameSize)
        var y = 90.0
        for line in title {
            sketch.put(line, x: 50, y: y, size: 13, bold: true)
            y += 17
        }
        y += 8
        for line in lines {
            sketch.put(line, x: 50, y: y)
            y += 15
        }
        return sketch.page
    }

    @Test("A title in capitals on two lines, between the name and the contacts, stays in the head")
    func aTitleOnTwoLines() async throws {
        let page = Self.head(["SENIOR WAREHOUSE TEAM LEADER", "AND TRAINING COORDINATOR"],
                             then: ["anna@example.com", "+44 7700 900123"])

        let result = try await Self.imported([page])

        #expect(result.cv.person.email?.value.value == "anna@example.com")
        #expect(result.cv.person.phone?.value.value == "+44 7700 900123")
        #expect(result.cv.person.title?.value.hasPrefix("SENIOR WAREHOUSE TEAM LEADER") == true)
        #expect(Coverage.describe(Coverage.lost(result)) == [])
    }

    @Test("A line in capitals under the name is still a heading when no contact follows it, or the name is no larger")
    func stillAHeading() async throws {
        let story = Self.head(["MY STORY"], then: ["Grew up beside a workshop.", "Learned to weld."])
        let noContact = try await Self.imported([story])
        let sameSize = try await Self.imported([Self.head(["MY STORY"], nameSize: 13, then: ["anna@example.com"])])

        #expect(noContact.cv.person.title == nil)
        #expect(noContact.unplaced.first?.text == "MY STORY")
        #expect(sameSize.cv.person.title == nil)
    }

    // MARK: Items set apart by space

    /// Puts `items` on a line, `gap` font sizes apart; the words of one stand 0.28 apart.
    private static func put(_ items: [String], gap: Double, y: Double, into sketch: inout PageSketch) {
        put(items, gaps: Array(repeating: gap, count: items.count - 1), y: y, into: &sketch)
    }

    private static func put(_ items: [String], gaps: [Double], y: Double, into sketch: inout PageSketch) {
        var x = 50.0
        for (index, item) in items.enumerated() {
            sketch.put(item, x: x, y: y)
            x = (sketch.words.last?.frame.maxX ?? x) + (index < gaps.count ? gaps[index] * 10 : 0)
        }
    }

    /// Puts a job at the foot of the page: its running text shows how wide the document's word space is.
    private static func putAJob(wordSpace: Double = 0.28, into sketch: inout PageSketch) {
        sketch.put("Experience", x: 50, y: 400, size: 13, bold: true)
        let texts = ["Fitted lighting and sockets in forty new flats", "Tested every circuit before the handover"]
        for (index, text) in texts.enumerated() {
            put(text.split(separator: " ").map(String.init), gap: wordSpace, y: 425 + 15 * Double(index), into: &sketch)
        }
    }

    private static func skills(_ rows: [[String]]) async throws -> ImportResult {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: 20)
        sketch.put("anna@example.com", x: 50, y: 80)
        sketch.put("Skills", x: 50, y: 110, size: 13, bold: true)
        for (index, row) in rows.enumerated() { put(row, gap: 0.8, y: 135 + 15 * Double(index), into: &sketch) }
        putAJob(into: &sketch)
        return try await imported([sketch.page])
    }

    @Test("Skills set apart by a space wider than a word's are separate skills")
    func skillsApart() async throws {
        let result = try await Self.skills([["Cable laying", "Fault finding", "SQL"], ["First aid", "Solar panels"]])

        #expect(result.cv.skills.map(\.value) == ["Cable laying", "Fault finding", "SQL", "First aid", "Solar panels"])
    }

    @Test("A line of skills of one word each is cut at the gaps another line of the list shows")
    func skillsOfOneWord() async throws {
        let result = try await Self.skills([["Cable laying", "Fault finding"], ["Welding", "Joinery"]])

        #expect(result.cv.skills.map(\.value) == ["Cable laying", "Fault finding", "Welding", "Joinery"])
    }

    @Test("Interests of one word each are cut at the gaps the document's skills show")
    func interestsOfOneWord() async throws {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: 20)
        sketch.put("Skills", x: 50, y: 110, size: 13, bold: true)
        Self.put(["Cable laying", "Fault finding"], gap: 0.8, y: 135, into: &sketch)
        sketch.put("Interests", x: 50, y: 165, size: 13, bold: true)
        Self.put(["Cycling", "Woodwork", "Choir"], gap: 0.8, y: 190, into: &sketch)
        Self.putAJob(into: &sketch)

        let result = try await Self.imported([sketch.page])

        #expect(result.cv.interests.map(\.value) == ["Cycling", "Woodwork", "Choir"])
    }

    @Test("A mark, a rating, a level or a date set apart from its skill stays with it", arguments: [
        ["Pipe fitting", "4/5", "Arc welding", "3/5"], ["Pipe fitting", "5 years"], ["Pipe fitting", "(advanced)"],
        ["Pipe fitting", "since 2015"], ["Pipe fitting", "advanced"], ["•", "Pipe fitting"]
    ])
    func detailsStay(row: [String]) throws {
        let lines = try Self.lines(skills: [row])

        let cells = lines[2].split(separator: "\t").map(String.init)
        #expect(cells == (row.count == 4 ? ["Pipe fitting 4/5", "Arc welding 3/5"] : [row.joined(separator: " ")]))
    }

    @Test("A bold label with no colon stays with the skills after it")
    func aBoldLabelStays() throws {
        var sketch = PageSketch()
        sketch.put("Skills", x: 50, y: 110, size: 13, bold: true)
        sketch.put("Machine tools", x: 50, y: 135, bold: true)
        sketch.put("Pillar drill", x: (sketch.words.last?.frame.maxX ?? 0) + 8, y: 135)
        Self.putAJob(into: &sketch)

        #expect(try Self.lines(of: sketch.page)[1] == "Machine tools Pillar drill")
    }

    /// A line of skills, one string for each word, that shows no item gap.
    struct Uncut: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let words: String
        let gaps: [Double]
        var wordSpace = 0.28
    }

    @Test("A line that does not show both a word space and a clearly wider gap is read whole", arguments: [
        Uncut(testDescription: "monospaced, in a document that is", words: "• Project management",
              gaps: [0.94, 0.66], wordSpace: 0.8),
        Uncut(testDescription: "monospaced, in a document that is not", words: "Project management", gaps: [0.8]),
        Uncut(testDescription: "monospaced, with commas", words: "Project management, Risk analysis, Team leadership",
              gaps: [0.7, 0.9, 0.66, 0.94, 0.7], wordSpace: 0.8),
        Uncut(testDescription: "commas and a wide gap", words: "Project management, Risk analysis",
              gaps: [0.28, 0.8, 0.28]),
        Uncut(testDescription: "bars", words: "Project management | Risk analysis", gaps: [0.28, 0.8, 0.8, 0.28]),
        Uncut(testDescription: "a label with a colon", words: "Machine tools: Lathe", gaps: [0.28, 0.8]),
        Uncut(testDescription: "one justified line", words: "Sterile dressing changes and handover",
              gaps: [0.85, 0.85, 0.85, 0.85]),
        Uncut(testDescription: "letterspaced", words: "Project management", gaps: [0.7]),
        Uncut(testDescription: "a gap little wider than the line's own space", words: "Project management course",
              gaps: [0.6, 0.81], wordSpace: 0.4),
        Uncut(testDescription: "a gap less than twice the document's space", words: "Project management course",
              gaps: [0.4, 0.75], wordSpace: 0.4),
        Uncut(testDescription: "a space between the two widths", words: "Project management course", gaps: [0.5, 0.9]),
        Uncut(testDescription: "a gap narrower than any design leaves", words: "Project management course",
              gaps: [0.28, 0.6])
    ])
    func readWhole(line: Uncut) throws {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: 20)
        sketch.put("Skills", x: 50, y: 110, size: 13, bold: true)
        Self.put(line.words.split(separator: " ").map(String.init), gaps: line.gaps, y: 135, into: &sketch)
        Self.putAJob(wordSpace: line.wordSpace, into: &sketch)

        #expect(try Self.lines(of: sketch.page)[2] == line.words)
    }

    @Test("Words evenly but less far apart than the items of another line are one text")
    func evenWordsBesideACutLine() throws {
        var sketch = PageSketch()
        sketch.put("Skills", x: 50, y: 110, size: 13, bold: true)
        Self.put(["Cable laying", "Fault finding"], gap: 1, y: 135, into: &sketch)
        Self.put(["Solar", "panels"], gap: 0.7, y: 150, into: &sketch)
        Self.putAJob(into: &sketch)

        #expect(try Self.lines(of: sketch.page)[1...2] == ["Cable laying\tFault finding", "Solar panels"])
    }

    @Test("The short lines of a CV with no prose tell its word space as well")
    func noProse() throws {
        var sketch = PageSketch()
        sketch.put("Skills", x: 50, y: 110, size: 13, bold: true)
        Self.put(["Cable laying", "Fault finding"], gap: 0.8, y: 135, into: &sketch)
        sketch.put("Experience", x: 50, y: 165, size: 13, bold: true)
        for (index, text) in ["Site Electrician", "Example Electrics", "March 2019 – Present", "Maintenance Electrician",
                              "Acme Services", "June 2015 – May 2018"].enumerated() {
            sketch.put(text, x: 50, y: 190 + 15 * Double(index))
        }

        #expect(try Self.lines(of: sketch.page)[1] == "Cable laying\tFault finding")
    }

    @Test("Without enough words to tell the document's word space, no line is cut", arguments: [
        [], ["Fitted lighting in new flats"]
    ])
    func noRunningText(job: [String]) throws {
        var sketch = PageSketch()
        sketch.put("Experience", x: 50, y: 50, size: 13, bold: true)
        for text in job { sketch.put(text, x: 50, y: 75) }
        sketch.put("Skills", x: 50, y: 110, size: 13, bold: true)
        Self.put(["Cable laying", "Fault finding"], gap: 0.8, y: 135, into: &sketch)

        #expect(try Self.lines(of: sketch.page).last == "Cable laying Fault finding")
    }

    @Test("The same gap in a job's line is no cut")
    func onlyInLists() throws {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: 20)
        Self.putAJob(into: &sketch)
        Self.put(["Cable laying", "Fault finding"], gap: 0.8, y: 460, into: &sketch)

        #expect(try Self.lines(of: sketch.page).last == "Cable laying Fault finding")
    }

    @Test("A heading the import does not know ends the list before it")
    func anUnknownHeadingEndsAList() throws {
        var sketch = PageSketch()
        sketch.put("Skills", x: 50, y: 110, size: 13, bold: true)
        Self.put(["Cable laying", "Fault finding"], gap: 0.8, y: 135, into: &sketch)
        sketch.put("MY WORKSHOP", x: 50, y: 165, size: 13, bold: true)
        Self.put(["Built a", "greenhouse"], gap: 0.8, y: 190, into: &sketch)
        Self.putAJob(into: &sketch)

        let lines = try Self.lines(of: sketch.page)

        #expect(lines[1] == "Cable laying\tFault finding")
        #expect(lines[3] == "Built a greenhouse")
    }

    @Test("A phone number beside an address in one line of the head does not take the number of the street")
    func phoneBesideAnAddress() async throws {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: 20)
        Self.put(["anna@example.com", "+44 7700 900123", "12 Mill Lane, Leeds"], gap: 1.2, y: 80, into: &sketch)
        Self.putAJob(into: &sketch)

        let result = try await Self.imported([sketch.page])

        #expect(result.cv.person.phone?.value.value == "+44 7700 900123")
        #expect(result.cv.person.location?.value == "12 Mill Lane, Leeds")
    }

    @Test("Digits set apart from a number that is whole without them stay with it")
    func digitsAfterANumber() async throws {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: 20)
        Self.put(["+49 30 1234", "5678"], gap: 0.9, y: 80, into: &sketch)
        Self.putAJob(into: &sketch)

        #expect(try await Self.imported([sketch.page]).cv.person.phone?.value.value == "+49 30 1234 5678")
    }

    @Test("The groups of a widely spaced phone number stay together")
    func aSpacedNumberStaysWhole() async throws {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: 20)
        Self.put(["+44 7700", "900123"], gap: 0.9, y: 80, into: &sketch)
        sketch.put("anna@example.com", x: 50, y: 95)
        Self.putAJob(into: &sketch)

        #expect(try await Self.imported([sketch.page]).cv.person.phone?.value.value == "+44 7700 900123")
    }

    private static func lines(skills rows: [[String]]) throws -> [String] {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: 20)
        sketch.put("Skills", x: 50, y: 110, size: 13, bold: true)
        for (index, row) in rows.enumerated() { put(row, gap: 0.8, y: 135 + 15 * Double(index), into: &sketch) }
        putAJob(into: &sketch)
        return try lines(of: sketch.page)
    }

    private static func lines(of page: ExtractedPage) throws -> [String] {
        var work = AnalysisWork(budget: ImportLimits.standard.maximumAnalysisSteps)
        return try LayoutAnalyzer.analyze([page], limits: .standard, work: &work).lines.map(\.text)
    }
}
