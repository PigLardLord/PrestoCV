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
        var x = 50.0
        for item in items {
            sketch.put(item, x: x, y: y)
            x = (sketch.words.last?.frame.maxX ?? x) + gap * 10
        }
    }

    private static func skills(_ rows: [[String]]) async throws -> ImportResult {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: 20)
        sketch.put("anna@example.com", x: 50, y: 80)
        sketch.put("Skills", x: 50, y: 110, size: 13, bold: true)
        for (index, row) in rows.enumerated() { put(row, gap: 0.8, y: 135 + 15 * Double(index), into: &sketch) }
        return try await imported([sketch.page])
    }

    @Test("Skills set apart by a space wider than a word's are separate skills")
    func skillsApart() async throws {
        let result = try await Self.skills([["Cable laying", "Fault finding", "SQL"], ["First aid", "Solar panels"]])

        #expect(result.cv.skills.map(\.value) == ["Cable laying", "Fault finding", "SQL", "First aid", "Solar panels"])
    }

    @Test("A mark, a rating or a level set apart from its skill stays with it", arguments: [
        (["•", "Cable laying"], ["Cable laying"]), (["Welding 4/5", "Joinery 3/5"], ["Welding 4/5", "Joinery 3/5"]),
        (["Welding", "4/5", "Joinery", "3/5"], ["Welding 4/5", "Joinery 3/5"])
    ])
    func detailsStay(row: [String], skills: [String]) async throws {
        #expect(try await Self.skills([row]).cv.skills.map(\.value) == skills)
    }

    @Test("Words as far apart as any others of their line are one text: the line is justified or widely spaced")
    func evenSpacesAreNoGaps() async throws {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: 20)
        sketch.put("Skills", x: 50, y: 110, size: 13, bold: true)
        for (row, y) in [("Fitting and testing heavy pumps", 135.0), ("Reading the drawings of plants", 150)] {
            let words = row.split(separator: " ").map(String.init)
            let letters = Double(words.reduce(0) { $0 + $1.count }) * 5
            Self.put(words, gap: (165 - letters) / Double(words.count - 1) / 10, y: y, into: &sketch)
        }

        let lines = try Self.lines(of: sketch.page)

        #expect(lines.suffix(2) == ["Fitting and testing heavy pumps", "Reading the drawings of plants"])
    }

    @Test("The same gap in a job's line is no cut, and none in a text under another heading")
    func onlyInLists() throws {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: 20)
        sketch.put("Experience", x: 50, y: 110, size: 13, bold: true)
        Self.put(["Cable laying", "Fault finding"], gap: 0.8, y: 135, into: &sketch)

        #expect(try Self.lines(of: sketch.page).last == "Cable laying Fault finding")
    }

    @Test("A phone number beside an address in one line of the head does not take the number of the street")
    func phoneBesideAnAddress() async throws {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: 20)
        Self.put(["anna@example.com", "+44 7700 900123", "12 Mill Lane, Leeds"], gap: 1.2, y: 80, into: &sketch)

        let result = try await Self.imported([sketch.page])

        #expect(result.cv.person.phone?.value.value == "+44 7700 900123")
        #expect(result.cv.person.location?.value == "12 Mill Lane, Leeds")
    }

    @Test("The groups of a widely spaced phone number stay together")
    func aSpacedNumberStaysWhole() async throws {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 50, y: 50, size: 20)
        Self.put(["+44 7700", "900123"], gap: 0.9, y: 80, into: &sketch)
        sketch.put("anna@example.com", x: 50, y: 95)

        #expect(try await Self.imported([sketch.page]).cv.person.phone?.value.value == "+44 7700 900123")
    }

    private static func lines(of page: ExtractedPage) throws -> [String] {
        var work = AnalysisWork(budget: ImportLimits.standard.maximumAnalysisSteps)
        return try LayoutAnalyzer.analyze([page], limits: .standard, work: &work).lines.map(\.text)
    }
}
