import Foundation
import Testing
@testable import PrestoCVImporting

/// A CV exported by the app and imported again (#983): the words and boxes PDFKit reads in the app's own PDFs, one
/// invented person per heading language in each bundled design (`ImportFixtures/own-pdfs`). On the Mac,
/// `OwnPDFRoundTripTests` prints and imports for real.
@Suite("Importing the app's own PDFs")
struct OwnPDFTests {

    private static let designs = ["compact", "line", "minimal", "modern", "professional"]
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
        #expect(result.cv.languages.map(\.name.value) == want.languages.map(\.name))
        // Compact and Minimal set the items of a list apart by space alone, no wider than some word spaces
        withKnownIssue("#983: the skills and interests of a line set apart by space alone stay one text") {
            #expect(result.cv.skills.map(\.value) == want.skills)
            #expect(result.cv.interests.map(\.value) == want.interests)
            #expect(result.unplaced.map(\.text) == [])
        } when: {
            ["compact", "minimal"].contains(design)
        }
        let shown = (result.cv.skills.map(\.value) + result.cv.interests.map(\.value) + result.unplaced.map(\.text))
            .joined(separator: " ")
        #expect((want.skills + want.interests).filter { !shown.contains($0) } == [])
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

    // MARK: Contacts in one line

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

    /// The import of a head whose contacts stand in one line, `gap` font sizes apart.
    private static func contacts(_ items: [String], gap: Double) async throws -> ImportedPerson {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: 20)
        put(items, gap: gap, y: 80, into: &sketch)
        putAJob(into: &sketch)
        return try await imported([sketch.page]).cv.person
    }

    /// A line of the head, one gap after each word but the last, that does not show where its contacts end.
    struct Uncut: Sendable, CustomTestStringConvertible {
        let testDescription: String
        var words = "+44 7700 900123 Leeds"
        let gaps: [Double]
        var wordSpace = 0.28
    }

    @Test("A line of the head that does not show both a word space and a clearly wider gap is read whole", arguments: [
        Uncut(testDescription: "monospaced", gaps: [0.7, 0.66, 0.94], wordSpace: 0.8),
        Uncut(testDescription: "letterspaced or justified by itself", gaps: [0.8, 0.8, 0.8]),
        Uncut(testDescription: "a gap little wider than the line's own space", gaps: [0.6, 0.6, 0.81], wordSpace: 0.4),
        Uncut(testDescription: "a gap less than twice the document's space", gaps: [0.4, 0.4, 0.75], wordSpace: 0.4),
        Uncut(testDescription: "a space between the two widths", gaps: [0.28, 0.5, 0.9]),
        Uncut(testDescription: "a gap too narrow", gaps: [0.28, 0.28, 0.6]),
        Uncut(testDescription: "words before the first contact", words: "My portfolio anna.example.org",
              gaps: [0.28, 0.9])
    ])
    func readWhole(line: Uncut) throws {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: 20)
        Self.put(line.words.split(separator: " ").map(String.init), gaps: line.gaps, y: 80, into: &sketch)
        Self.putAJob(wordSpace: line.wordSpace, into: &sketch)

        #expect(try Self.lines(of: sketch.page)[1] == line.words)
    }

    @Test("Too few words below the head to tell the document's word space, and no line is cut", arguments: [
        (["Fitted lighting in new flats"], "+44 7700 900123 Leeds"),
        (["Site Electrician", "Example Electrics", "March 2019 – Present", "June 2015 – May 2018"],
         "+44 7700 900123\tLeeds")
    ])
    func wordsBelowTheHead(job: [String], contacts: String) throws {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: 20)
        Self.put(["+44 7700 900123", "Leeds"], gap: 0.9, y: 80, into: &sketch)
        sketch.put("Experience", x: 50, y: 110, size: 13, bold: true)
        for (index, text) in job.enumerated() { sketch.put(text, x: 50, y: 135 + 15 * Double(index)) }

        #expect(try Self.lines(of: sketch.page)[1] == contacts)
    }

    @Test("The same gap below the head is no cut: a skill and its level stand as far apart as two skills")
    func onlyInTheHead() throws {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: 20)
        sketch.put("Skills", x: 50, y: 110, size: 13, bold: true)
        Self.put(["Pipe fitting", "Daily use"], gap: 1.1, y: 135, into: &sketch)
        Self.put(["+44 7700 900123", "Leeds"], gap: 1.1, y: 150, into: &sketch)
        Self.putAJob(into: &sketch)

        #expect(try Self.lines(of: sketch.page)[2...3] == ["Pipe fitting Daily use", "+44 7700 900123 Leeds"])
    }

    @Test("A phone number beside an address in one line of the head does not take the number of the street")
    func phoneBesideAnAddress() async throws {
        let person = try await Self.contacts(["anna@example.com", "+44 7700 900123", "12 Mill Lane, Leeds"], gap: 1.2)

        #expect(person.email?.value.value == "anna@example.com")
        #expect(person.phone?.value.value == "+44 7700 900123")
        #expect(person.location?.value == "12 Mill Lane, Leeds")
    }


    @Test("Digits set apart from the number before them stay with it, whole without them or not", arguments: [
        ["+49 30 1234", "5678"], ["+44 7700", "900123"]
    ])
    func digitsAfterANumber(groups: [String]) async throws {
        let person = try await Self.contacts(groups, gap: 0.9)

        #expect(person.phone?.value.value == groups.joined(separator: " "))
    }



    private static func lines(of page: ExtractedPage) throws -> [String] {
        var work = AnalysisWork(budget: ImportLimits.standard.maximumAnalysisSteps)
        return try LayoutAnalyzer.analyze([page], limits: .standard, work: &work).lines.map(\.text)
    }
}
