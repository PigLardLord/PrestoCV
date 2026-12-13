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

    /// fr-camille's LinkedIn address wraps after "camille-", and the recognizer reads its two parts at the end of one
    /// line and the start of the next: the import joins them at the hyphen, right, and the strict check finds them
    /// there and only there (#686).
    @Test("The strict check finds an address wrapped after its hyphen only across the end of a recognized line")
    func wrappedAddress() async throws {
        let scan = try #require(try Corpus.scans().first { $0.id == "scans/fr-camille-linkedin" })
        let result = try await Corpus.importResult(of: scan)
        let pages = try Corpus.pages(at: scan.layout)
        let first = try #require(pages[0].words.first { $0.text == "www.linkedin.com/in/camille-" })
        func read(_ change: (ExtractedWord) -> ExtractedWord) -> [String] {
            let changed = pages.map { ExtractedPage(width: $0.width, height: $0.height, words: $0.words.map(change)) }
            let problems = ScanCorpus.problems(ofReading: result, recognized: changed)
            return problems.filter { $0.hasPrefix("person.links[0]") }
        }
        func word(_ word: ExtractedWord, text: String? = nil, line: Int? = nil, frame: Rect? = nil) -> ExtractedWord {
            ExtractedWord(text: text ?? word.text, frame: frame ?? word.frame, fontSize: word.fontSize, isBold: word.isBold,
                          confidence: word.confidence, recognizedLine: line ?? word.recognizedLine)
        }
        let asRead = read { $0 }
        // The two parts on one line stand a space apart
        let oneLine = read { $0.text == "laurent-example" ? word($0, line: first.recognizedLine) : $0 }
        // The hyphen at the start of the next line, the first part ends a word
        let hyphenBelow = read { candidate in
            switch candidate.text {
            case first.text: word(candidate, text: "www.linkedin.com/in/camille")
            case "laurent-example": word(candidate, text: "-laurent-example")
            default: candidate
            }
        }
        // The rest read in another column, right of the first part and not under it, is no wrap of it
        let elsewhere = read { candidate in
            guard candidate.text == "laurent-example" else { return candidate }
            let frame = candidate.frame
            return word(candidate, frame: Rect(x: first.frame.maxX + 40, y: frame.y, width: frame.width, height: frame.height))
        }
        #expect(asRead.isEmpty)
        #expect(oneLine.count == 1)
        #expect(hyphenBelow.count == 1)
        #expect(elsewhere.count == 1, "a word that opens a line in another column does not continue the hyphenated one")
    }

    /// Nothing the person wrote goes without a trace on a scan (#678): every word the recognizer read is in a value, in the
    /// text not imported or left out, or in the heading of a section that holds a line too.
    @Test("No word of a read scan goes without a trace")
    func scansLoseNothing() async throws {
        let scans = try Corpus.scans().filter { $0.outcome == "cv" || $0.outcome == "read" }
        // The eighteen scans that give a CV, the eight of the section headings, the two of the tall lines and the one
        // of the missed heading among them, and the blurred one
        let rows = Self.headingScans.union(Self.tallLineScans).union([Self.missedHeadingScan])
        #expect(scans.count == 19 && rows.isSubset(of: scans.map(\.id)), "\(scans.map(\.id))")
        for scan in scans {
            let result = try await Corpus.importResult(of: scan)
            #expect(Coverage.lostOnAScan(result).isEmpty, "\(scan.id): \(Coverage.describe(Coverage.lostOnAScan(result)))")
        }
    }

    /// The scans on grey paper (#687), in which the recognizer gave a line a box much taller than its text, reaching
    /// into the line beside it.
    static let tallLineScans: Set = ["scans/de-jonas-paper", "scans/fr-camille-paper"]

    /// The Italian rail CV on grey paper (#688), in which the recognizer read no word of the heading over the jobs:
    /// they follow the summary's sentence in its section.
    static let missedHeadingScan = "scans/it-marco-rail-paper"

    /// The scan and the fields of the PDF it was drawn from.
    private static func read(_ id: String) async throws -> (ImportResult, Corpus.Expected) {
        let scan = try #require(try Corpus.scans().first { $0.id == id })
        let fields = try Corpus.directory.appendingPathComponent(#require(scan.expected))
        let expected = try JSONDecoder().decode(Corpus.Expected.self, from: Data(contentsOf: fields))
        return (try await Corpus.importResult(of: scan), expected)
    }

    /// The box of a job's first bullet reaches half into the job's dates above it: they stay the job's, and the job one
    /// of five, not the end of the job before it.
    @Test("A tall line takes no job's dates: the German nurse's CV on grey paper gives five jobs, each with its dates")
    func tallLineUnderTheDates() async throws {
        let (result, expected) = try await Self.read("scans/de-jonas-paper")
        let roles = result.cv.experience.map { $0.role?.value }
        let starts = result.cv.experience.map { $0.period.map { [$0.value.start.year, $0.value.start.month] } }
        #expect(roles == expected.experience.map(\.role))
        #expect(starts == expected.experience.map(\.start))
    }

    /// No heading marks the jobs, which the summary's section holds after its sentence: they open as jobs, each one to
    /// be checked, and the summary is its sentence again.
    @Test("A heading the recognizer missed: the Italian rail CV on grey paper gives its two jobs, each to be checked")
    func missedHeadingOverTheJobs() async throws {
        let (result, expected) = try await Self.read(Self.missedHeadingScan)
        let roles = result.cv.experience.map { $0.role?.value }
        let starts = result.cv.experience.map { $0.period.map { [$0.value.start.year, $0.value.start.month] } }
        #expect(roles == expected.experience.map(\.role))
        #expect(starts == expected.experience.map(\.start))
        let checks = result.cv.experience.map(\.check)
        #expect(!checks.isEmpty && checks.allSatisfy { $0 == .experienceWithoutHeading }, "\(checks)")
        #expect(result.cv.person.summary?.value == expected.person.summary)
    }

    /// A line of the summary is so tall that two skills of the sidebar, one under the other, each share half their
    /// height with it: they stay two skills.
    @Test("A tall line joins no two skills: the French LinkedIn CV on grey paper gives its three top skills")
    func tallLineBesideTheSkills() async throws {
        let (result, expected) = try await Self.read("scans/fr-camille-paper")
        let skills = result.cv.skills.map(\.value)
        #expect(skills == expected.skills)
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
