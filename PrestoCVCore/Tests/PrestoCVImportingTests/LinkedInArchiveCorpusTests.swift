import DiagnosticLoggingTestSupport
import DiagnosticTrace
import Foundation
import Testing
@testable import PrestoCVImporting

/// The LinkedIn archives of the synthetic corpus (`ImportFixtures/archives`, made by
/// `Tools/ImportFixtures/archives.py`): what each gives, so that the UI tests that hand them to a Debug build through
/// the stand-in of the picker of files (#166) expect what the import gives on Linux. Every person in them is invented.
@Suite("The LinkedIn archives of the corpus")
struct LinkedInArchiveCorpusTests {

    private func importer() -> ImportCV {
        ImportCV(
            pdfReader: ScriptedPDFReader(), textRecognizer: ScriptedRecognizer(), limits: ImportLimits.standard,
            archiveLimits: .standard, logger: RecordingLogger(), clock: TickingClock(step: .milliseconds(5)),
            tracer: NoTracer()
        )
    }

    private func archive(_ name: String) throws -> Data {
        try Data(contentsOf: Corpus.directory.appendingPathComponent("archives/\(name).zip"))
    }

    @Test("LinkedIn's archive of Emily Carter fills every mapped field, and the columns and files never read stay out")
    func linkedInArchive() throws {
        let result = try importer().importLinkedInArchive(try archive("archive-linkedin"))
        let cv = result.cv

        #expect(cv.person.name?.value == "Emily Carter")
        #expect(cv.person.title?.value == "Marketing Manager")
        #expect(cv.person.location?.value == "Manchester, United Kingdom")
        #expect(cv.person.summary?.value.hasPrefix("Marketing manager with nine years") == true)
        #expect(cv.experience.map { $0.employer?.value } == ["Acme Retail Ltd", "Example Brands plc"])
        #expect(cv.experience.map { $0.role?.value } == ["Marketing Manager", "Marketing Executive"])
        #expect(cv.experience.map { $0.period?.value.traceText } == ["2020-02 – current", "2016-05 – 2020-01"])
        #expect(cv.experience.first?.details.count == 2)
        #expect(cv.education.map { $0.school?.value } == ["University of Leeds"])
        #expect(cv.education.map { $0.degree?.value } == ["BA in Marketing"])
        #expect(cv.skills.map(\.value) == ["Brand strategy", "Google Analytics", "Copywriting"])
        #expect(cv.languages.map(\.name.value) == ["English", "French"])
        #expect(cv.languages.map { $0.level?.value } == [.native, nil])
        #expect(cv.certifications.map(\.name.value) == ["Google Analytics Certification"])
        #expect(cv.certifications.map { $0.issuer?.value } == ["Example Academy"])
        #expect(result.reviewList.map(\.field) == [.language(1)], "French's level is listed to check")
        #expect(result.unplaced.map(\.text) == ["EX-0001"], "the licence number can be copied")
        #expect(result.ungrounded.isEmpty)
        let everything = [result.document.text, String(describing: result)]
        for never in ["Example Street", "1990", "Student radio", "Tobias", "tobias.renn@example.org", "EX1 0AA"] {
            #expect(everything.allSatisfy { !$0.contains(never) }, "\(never)")
        }
    }

    @Test("A ZIP with none of LinkedIn's files is not LinkedIn's")
    func foreignArchive() throws {
        let foreign = try archive("archive-foreign")
        #expect(throws: ImportError.notLinkedIn) { try importer().importLinkedInArchive(foreign) }
    }

    @Test("LinkedIn's archive cut in half, as a download cut short, cannot be read")
    func damagedArchive() throws {
        let damaged = try archive("archive-damaged")
        let whole = try archive("archive-linkedin")
        #expect(damaged == whole.prefix(whole.count / 2))
        #expect(throws: ImportError.unreadable) { try importer().importLinkedInArchive(damaged) }
    }
}
