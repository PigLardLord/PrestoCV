import Foundation
import Testing
@testable import PrestoCVImporting

/// Contacts beside the name and dates under them (#1052): a page with few lines looks as if it had a sidebar. In the
/// sizes of the app's own design the dates are those of the entries beside them; any other page keeps the sidebar's
/// reading, which loses a date but joins no text of two columns. Every value here is invented.
@Suite("The contacts beside the name, over the dates")
struct OwnPDFHeadTests {

    /// The sizes a page is drawn in, in points.
    struct Sizes: Sendable, CustomTestStringConvertible {
        var name = 27.5, title = 12.5, contacts = 10.0, entryTitle = 10.8, text = 10.0
        var testDescription: String { "\(name)/\(title)/\(contacts)/\(entryTitle)/\(text)" }
        /// The app's design, and how PDFKit gives it on the Mac.
        static let own = [Sizes(), Sizes(name: 29.36, title: 13.35, contacts: 10.68, entryTitle: 11.53, text: 10.68)]
    }

    private static func imported(_ place: (inout PageSketch) -> Void) async throws -> ImportResult {
        var sketch = PageSketch()
        place(&sketch)
        let reader = ScriptedPDFReader(layout: .pages([sketch.page]))
        return try await ImportCV(pdfReader: reader, limits: .standard).importPDF(Data([1]))
    }

    private static let contacts = ["anna.weber@example.com", "+44 7700 900123", "12 Mill Lane, Leeds"]

    /// The name and the title at the left, and `rail` at the right.
    private static func putHead(_ sizes: Sizes, rail: [String], on sketch: inout PageSketch) {
        sketch.put("Anna Weber", x: 70, y: 30, size: sizes.name)
        sketch.put("Nurse", x: 70, y: 70, size: sizes.title, bold: true)
        for (index, line) in rail.enumerated() {
            sketch.put(line, x: 420, y: 33 + 16 * Double(index), size: sizes.contacts)
        }
    }

    /// Two jobs under their heading, and what stands beside the title and the employer of each.
    private static func putJobs(
        _ sizes: Sizes, besideTitles: [String], besideEmployers: [String] = [], on sketch: inout PageSketch
    ) {
        sketch.put("Experience", x: 70, y: 190, size: 12, bold: true)
        for (index, job) in [("Ward Nurse", "Acme Ltd"), ("Carer", "Hillview Ltd")].enumerated() {
            let y = 215 + 45 * Double(index)
            sketch.put(job.0, x: 70, y: y, size: sizes.entryTitle, bold: true)
            sketch.put(job.1, x: 70, y: y + 16, size: sizes.text)
            if besideTitles.indices.contains(index) { sketch.put(besideTitles[index], x: 460, y: y, size: sizes.text) }
            if besideEmployers.indices.contains(index) {
                sketch.put(besideEmployers[index], x: 460, y: y + 16, size: sizes.contacts)
            }
        }
    }

    @Test("In the app's own PDF each job takes the dates beside it", arguments: Sizes.own)
    func ownDates(sizes: Sizes) async throws {
        let result = try await Self.imported { sketch in
            Self.putHead(sizes, rail: Self.contacts, on: &sketch)
            Self.putJobs(sizes, besideTitles: ["03/2019 – Present", "2015 – 2019"], on: &sketch)
        }
        #expect(result.cv.person.name?.value == "Anna Weber")
        #expect(result.cv.person.title?.value == "Nurse")
        #expect(result.cv.person.email?.value.value == "anna.weber@example.com")
        #expect(result.cv.person.phone?.value.value == "+44 7700 900123")
        #expect(result.cv.person.location?.value == "12 Mill Lane, Leeds")
        #expect(result.cv.experience.map { $0.period?.value.start.year } == [2019, 2015])
        #expect(result.unplaced.isEmpty, "\(result.unplaced.map(\.text))")
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    private static let profile = [
        "Careful nurse with eleven years in wards", "and homes who plans each visit and keeps",
        "the records of every patient complete",
        "from the first call to the last report", "and trains the new staff of the ward",
        "each spring and autumn with the team",
    ]

    /// Foreign pages, one in the design's sizes for the head, one with each size near them.
    static let foreign = [
        Sizes(name: 20, title: 12), Sizes(name: 22, title: 10, contacts: 8), Sizes(entryTitle: 11), Sizes(entryTitle: 10)
    ]

    @Test("A profile with no heading beside contacts and skills stays whole", arguments: foreign, [0.0, 5])
    func foreignProfile(sizes: Sizes, offLevel: Double) async throws {
        let result = try await Self.imported { sketch in
            Self.putHead(sizes, rail: Self.contacts + ["Triage", "Wound care", "First aid"], on: &sketch)
            for (index, line) in Self.profile.enumerated() {
                sketch.put(line, x: 70, y: 92 + offLevel + 14 * Double(index), size: sizes.text)
            }
            Self.putJobs(sizes, besideTitles: ["2019 – 2023", "2015 – 2019"], on: &sketch)
        }
        #expect(result.cv.person.title?.value == "Nurse")
        #expect(result.cv.person.summary?.value.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            == Self.profile.joined(separator: " "))
    }

    @Test("A date alone under the contacts, level with an employer, is no date of the job",
          arguments: foreign + Sizes.own)
    func foreignBirthDate(sizes: Sizes) async throws {
        let result = try await Self.imported { sketch in
            Self.putHead(sizes, rail: Self.contacts, on: &sketch)
            Self.putJobs(sizes, besideTitles: [], besideEmployers: ["12/03/1990"], on: &sketch)
        }
        #expect(result.cv.experience.allSatisfy { $0.period == nil }, "\(result.cv.experience.map(\.period?.value))")
        // It is kept for the person to place, and the employer beside it stays the job's
        #expect(result.unplaced.map(\.text) == ["12/03/1990"])
        #expect(result.cv.experience.map { $0.employer?.value } == ["Acme Ltd", "Hillview Ltd"])
    }
}
