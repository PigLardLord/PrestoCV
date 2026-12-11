import Foundation
import PrestoCVImportingTestSupport
import Testing
@testable import PrestoCVImporting

/// The scans of the synthetic corpus (#167), as a text recognizer read them on a Mac (`scans/*.layout.json`, recorded by
/// the Vision adapter's contract test): each scan of an invented CV imports to the fields of the PDF it was drawn from, its
/// columns in their order; the blurred copy is read without failing and the blank sheet has no text. What Vision reads
/// shifts with the system, so the floor is below the text layer's, and a new recording is reviewed like code.
@Suite("The import's contract table - scans")
struct ScanContractTests {

    /// The lowest rate a scan may fall to: the recognizer misreads a few letters a PDF's text layer never does.
    static let floor = 0.9

    @Test("Every scan of an invented CV imports, with nothing invented, at or above the floor")
    func scansImport() async throws {
        let scans = try Corpus.scans().filter { $0.outcome == "cv" }
        #expect(Set(scans.map(\.language)) == ["en", "it", "de", "es", "fr", "pt"], "one scan per language at least")
        var rows: [(Corpus.Entry, ContractTableTests.Score)] = []
        for scan in scans {
            let result = try await Corpus.importResult(of: scan)
            #expect(result.ungrounded.isEmpty, "\(scan.id): values the gate refused: \(result.ungrounded)")
            let expected = try JSONDecoder().decode(
                Corpus.Expected.self, from: Data(contentsOf: Corpus.directory.appendingPathComponent(try #require(scan.expected)))
            )
            let score = ContractTableTests.score(result, against: expected)
            rows.append((Corpus.Entry(id: scan.id, language: scan.language, form: "scan", kind: "pdf", source: scan.layout,
                                      expected: scan.expected ?? "", pdf: scan.pdf), score))
            #expect(score.rate >= Self.floor, "\(scan.id): \(Int(score.rate * 100))%; missed \(score.missed); wrong \(score.wrong)")
            #expect(score.wrong.filter { $0.hasPrefix("name") || $0.hasPrefix("email") || $0.hasPrefix("phone") }.isEmpty,
                    "\(scan.id): \(score.wrong)")
        }
        print(ContractTableTests.report(rows))
    }

    /// The scans of the section headings (#678): the rail CVs, the short last page, the CVs whose headings the
    /// recognizer's line heights would join to the line above, and a guard, the English CV in one column, which is read
    /// whole either way. The strict check of `ScanCorpus` covers these rows only: on the two-column English scan, a link
    /// wrapped onto a second line is read right but stands whole in no recognized line (#686).
    static let headingScans: Set = [
        "scans/en-james-rail", "scans/de-jonas-rail", "scans/fr-thomas-rail-camera", "scans/it-marco-rail-camera",
        "scans/en-james-rail-tail", "scans/de-jonas-scanner", "scans/fr-camille-linkedin", "scans/en-james-scan",
    ]

    /// A heading split from the line beside it must invent nothing: every value of these scans stands whole in the words
    /// the recognizer read, as a read scan's does (`ScanCorpus`).
    @Test("The scans of the section headings invent nothing: every value stands whole in the words the recognizer read")
    func headingScansInventNothing() async throws {
        let scans = try Corpus.scans().filter { Self.headingScans.contains($0.id) }
        #expect(Set(scans.map(\.id)) == Self.headingScans)
        for scan in scans {
            let result = try await Corpus.importResult(of: scan)
            let problems = ScanCorpus.problems(ofReading: result, recognized: try Corpus.pages(at: scan.layout))
            #expect(problems.isEmpty, "\(scan.id): \(problems)")
        }
    }

    /// Nothing the person wrote goes without a trace on a scan (#678): every word the recognizer read is in a value, in the
    /// text not imported or left out, or in the heading of a section that holds a line too.
    @Test("No word of a read scan goes without a trace")
    func scansLoseNothing() async throws {
        let scans = try Corpus.scans().filter { $0.outcome == "cv" || $0.outcome == "read" }
        // The fifteen scans that give a CV, the eight of the section headings among them, and the blurred one
        #expect(scans.count == 16 && Self.headingScans.isSubset(of: scans.map(\.id)), "\(scans.map(\.id))")
        for scan in scans {
            let result = try await Corpus.importResult(of: scan)
            #expect(Coverage.lostOnAScan(result).isEmpty, "\(scan.id): \(Coverage.describe(Coverage.lostOnAScan(result)))")
        }
    }

    /// The entries are told by their dates, which the recognizer reads as the text layer states them; a misread letter in an
    /// employer's name is the floor's business, not the columns'.
    @Test("The English scan in two columns keeps each column whole: its entries come in their order, its skills together")
    func twoColumns() async throws {
        let scan = try #require(try Corpus.scans().first { $0.id == "scans/en-emily" })
        let result = try await Corpus.importResult(of: scan)
        let expected = try JSONDecoder().decode(
            Corpus.Expected.self, from: Data(contentsOf: Corpus.directory.appendingPathComponent(try #require(scan.expected)))
        )
        let starts = result.cv.experience.map { entry in entry.period.map { [$0.value.start.year, $0.value.start.month] } }
        #expect(starts == expected.experience.map(\.start))
        #expect(result.cv.skills.map(\.value) == expected.skills)
    }

    /// A scan is never refused for how sure the recognizer is of its words, which does not follow how sharp it is (#677).
    /// The blurred copy's words may come out wrong, so its fields are not compared with the PDF's: it must be read without
    /// failing, into a CV with a name whose every value is in the words of its recorded layout (`ScanCorpus`, which the
    /// Vision contract test shares). A blank sheet has no text.
    @Test("The blurred scan is read into a CV with nothing invented, and the blank sheet has no text")
    func blurredAndBlank() async throws {
        let scans = try Corpus.scans()
        #expect(Set(scans.map(\.outcome)) == ScanCorpus.outcomes, "every outcome is one this table checks")
        for scan in scans where scan.outcome == "read" {
            let result = try await Corpus.importResult(of: scan)
            let problems = ScanCorpus.problems(ofReading: result, recognized: try Corpus.pages(at: scan.layout))
            #expect(problems.isEmpty, "\(scan.id): \(problems)")
        }
        for scan in scans where scan.outcome == "noText" {
            await #expect(throws: ImportError.noText, "\(scan.id)") { try await Corpus.importResult(of: scan) }
        }
    }
}
