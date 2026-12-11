import BoundedZip
import BoundedZipTestSupport
import DiagnosticLogging
import DiagnosticLoggingTestSupport
import DiagnosticTrace
import Foundation
import Testing
@testable import PrestoCVImporting

/// The use case that imports LinkedIn's data archive from the bytes of its ZIP (#166). Every archive is invented, built
/// here.
@Suite("Importing LinkedIn's data archive from its ZIP")
struct LinkedInArchiveImportTests {

    private func importer(limits: ArchiveLimits = .standard, logger: RecordingLogger = RecordingLogger()) -> ImportCV {
        ImportCV(
            pdfReader: ScriptedPDFReader(), textRecognizer: ScriptedRecognizer(), limits: ImportLimits.standard,
            archiveLimits: limits, logger: logger, clock: TickingClock(step: .milliseconds(5)), tracer: NoTracer()
        )
    }

    /// The six files the import reads, of an invented person, and two it never reads.
    private static let files: [ZipWriter.Entry] = [
        ZipWriter.Entry("Profile.csv", "First Name,Last Name,Address,Headline\nLucia,Esempio,Via Inventata 1,Infermiera\n"),
        ZipWriter.Entry("Positions.csv", "Company Name,Title,Started On\nOspedale Esempio,Infermiera,Mar 2019\n"),
        ZipWriter.Entry("Education.csv", "School Name,Degree Name,Start Date,End Date\nUniversità Esempio,Laurea,2012,2015\n"),
        ZipWriter.Entry("Skills.csv", "Name\nTriage\n"),
        ZipWriter.Entry("Languages.csv", "Name,Proficiency\nItaliano,Native or bilingual proficiency\n"),
        ZipWriter.Entry("Certifications.csv", "Name,Url,Authority,Started On\nBLSD,https://esempio.invalid/blsd,Croce Esempio,Jan 2021\n"),
        ZipWriter.Entry("Connections.csv", "First Name,Last Name\nMario,Prova\n"),
        ZipWriter.Entry("Rich Media/photo.jpg", Data([0xFF, 0xD8, 0xFF, 0xE0])),
    ]

    private static func archive(_ entries: [ZipWriter.Entry] = files) -> Data { ZipWriter(entries).archive() }

    // MARK: A LinkedIn archive

    @Test("A complete archive fills every mapped field, and the files the import does not read are never in the result")
    func completeArchive() throws {
        let result = try importer().importLinkedInArchive(Self.archive())
        let cv = result.cv

        #expect(cv.person.name?.value == "Lucia Esempio")
        #expect(cv.person.title?.value == "Infermiera")
        #expect(cv.experience.map { $0.employer?.value } == ["Ospedale Esempio"])
        #expect(cv.experience.map { $0.period?.value.traceText } == ["2019-03 – current"])
        #expect(cv.education.map { $0.school?.value } == ["Università Esempio"])
        #expect(cv.skills.map(\.value) == ["Triage"])
        #expect(cv.languages.map { $0.level?.value } == [.native])
        #expect(cv.certifications.map(\.name.value) == ["BLSD"])
        #expect(!result.isScanned)
        #expect(result.ungrounded.isEmpty)
        let everything = [result.document.text, String(describing: result)]
        for value in ["Inventata", "Mario", "Connections"] {
            #expect(everything.allSatisfy { !$0.contains(value) }, "\(value)")
        }
    }

    @Test("The same archive in another order, with its files in a folder or in capitals, gives the same draft")
    func sameArchiveOtherForm() throws {
        let plain = try importer().importLinkedInArchive(Self.archive())
        let moved = Self.files.reversed().map { entry -> ZipWriter.Entry in
            var moved = entry
            if entry.name == Array("Skills.csv".utf8) { moved.name = Array("Export/SKILLS.CSV".utf8) }
            return moved
        }
        let other = try importer().importLinkedInArchive(Self.archive(Array(moved)))
        #expect(other.cv == plain.cv)
    }

    @Test("A successful import logs its kind, and an archive never leaves a name or a word of itself in the log")
    func logsTheKind() throws {
        let logger = RecordingLogger()
        _ = try importer(logger: logger).importLinkedInArchive(Self.archive())

        let finished = try #require(logger.entry("import.finished"))
        #expect(finished.fields.contains(.token("kind", "linkedin")))
        #expect(!String(describing: logger.entries).contains("Esempio"))
    }

    // MARK: Not LinkedIn's

    @Test("A ZIP with none of LinkedIn's files is not LinkedIn's, whatever else it holds")
    func foreignArchive() {
        let foreign = [ZipWriter.Entry("notes.txt", "hello"), ZipWriter.Entry("photos/a.jpg", Data([1, 2, 3]))]
        #expect(throws: ImportError.notLinkedIn) { try importer().importLinkedInArchive(Self.archive(foreign)) }
        #expect(throws: ImportError.notLinkedIn) { try importer().importLinkedInArchive(Self.archive([])) }
    }

    @Test("An archive whose LinkedIn files hold no text is empty, not foreign")
    func emptyFiles() {
        let empty = [ZipWriter.Entry("Positions.csv", "Company Name,Title,Started On\n")]
        #expect(throws: ImportError.empty) { try importer().importLinkedInArchive(Self.archive(empty)) }
        #expect(throws: ImportError.empty) { try importer().importLinkedInArchive(Data()) }
    }

    // MARK: Damaged and hostile

    @Test("Bytes that are no ZIP, and every cut of an archive, are unreadable")
    func damagedArchive() {
        let whole = Self.archive()
        #expect(throws: ImportError.unreadable) { try importer().importLinkedInArchive(Data("not a zip at all".utf8)) }
        for length in [1, 10, whole.count / 2, whole.count - 1] {
            #expect(throws: ImportError.unreadable, "\(length)") { try importer().importLinkedInArchive(whole.prefix(length)) }
        }
    }

    @Test("A file whose bytes do not match their CRC, and a name that reaches outside, are unreadable")
    func hostileArchive() {
        var crc = ZipWriter.Entry("Positions.csv", "Company Name,Title\nA,B\n")
        crc.crc = 12_345
        let unsafe = [ZipWriter.Entry("../Positions.csv", "Company Name,Title\nA,B\n")]
        #expect(throws: ImportError.unreadable) { try importer().importLinkedInArchive(Self.archive([crc])) }
        #expect(throws: ImportError.unreadable) { try importer().importLinkedInArchive(Self.archive(unsafe)) }
    }

    @Test("An encrypted LinkedIn file is encrypted")
    func encrypted() {
        var entry = ZipWriter.Entry("Positions.csv", "Company Name,Title\nA,B\n")
        entry.flags = 0x0001
        #expect(throws: ImportError.encrypted) { try importer().importLinkedInArchive(Self.archive([entry])) }
    }

    @Test("A file that holds a ZIP archive itself is unreadable")
    func nested() {
        let inner = Self.archive([ZipWriter.Entry("a", "b")])
        #expect(throws: ImportError.unreadable) {
            try importer().importLinkedInArchive(Self.archive([ZipWriter.Entry("Positions.csv", inner)]))
        }
    }

    // MARK: Too large

    /// Each bound of `ArchiveLimits`, set just under what the archive holds, is reached and named in the log.
    struct Bound: Sendable, CustomTestStringConvertible {
        let name: String
        let limits: ArchiveLimits
        let logged: StaticString
        var testDescription: String { name }
    }

    private static let roomy = ArchiveLimits.standard
    private static func limits(
        archive: Int? = nil, entries: Int? = nil, file: Int? = nil, total: Int? = nil, ratio: Int? = nil
    ) -> ArchiveLimits {
        ArchiveLimits(
            maximumArchiveBytes: archive ?? roomy.maximumArchiveBytes, maximumEntries: entries ?? roomy.maximumEntries,
            maximumFileBytes: file ?? roomy.maximumFileBytes, maximumTotalBytes: total ?? roomy.maximumTotalBytes,
            maximumCompressionRatio: ratio ?? roomy.maximumCompressionRatio
        )
    }

    private static let bounds = [
        Bound(name: "the archive's bytes", limits: limits(archive: archive().count - 1), logged: "archiveBytes"),
        Bound(name: "its entries", limits: limits(entries: files.count - 1), logged: "archiveEntries"),
        Bound(name: "a file's bytes", limits: limits(file: 60), logged: "archiveFileBytes"),
        Bound(name: "the files together", limits: limits(total: 200), logged: "archiveTotalBytes"),
    ]

    @Test("An archive over a bound of ArchiveLimits is too large, and the log names the bound", arguments: bounds)
    func overABound(_ bound: Bound) throws {
        let logger = RecordingLogger()
        #expect(throws: ImportError.tooLarge) { try importer(limits: bound.limits, logger: logger).importLinkedInArchive(Self.archive()) }

        let failed = try #require(logger.entry("import.failed"))
        #expect(failed.fields.contains(.token("limit", bound.logged)))
        #expect(failed.fields.contains(.token("kind", "linkedin")))
    }

    /// What an archive of one small Skills.csv takes, as the bounds see it: its bytes, its file and its ratio.
    private static let small = [ZipWriter.Entry("Skills.csv", "Name\nTriage\n")]

    @Test("An archive exactly at a bound is read: its bytes, its entries, a file's bytes and the files together")
    func exactlyAtABound() throws {
        let size = Self.archive(Self.small).count
        let file = Data("Name\nTriage\n".utf8).count
        let atBytes = Self.limits(archive: size), atFile = Self.limits(file: file), atTotal = Self.limits(total: file)
        let atEntries = Self.limits(entries: 1)
        for (name, bound) in [("bytes", atBytes), ("file", atFile), ("total", atTotal), ("entries", atEntries)] {
            let result = try importer(limits: bound).importLinkedInArchive(Self.archive(Self.small))
            #expect(result.cv.skills.map(\.value) == ["Triage"], "\(name)")
        }
        // One under each is over it
        for bound in [Self.limits(archive: size - 1), Self.limits(file: file - 1), Self.limits(total: file - 1), Self.limits(entries: 0)] {
            #expect(throws: ImportError.tooLarge) { try importer(limits: bound).importLinkedInArchive(Self.archive(Self.small)) }
        }
    }

    @Test("A deflated file at the ratio is read, and one under it is too large")
    func exactlyAtTheRatio() throws {
        // "Name", then "Triage" over and over, as copies of the last seven bytes: a file that deflates well
        var writer = DeflateWriter()
        let head = Array("Name\nTriage\n".utf8).map { DeflateWriter.Symbol.literal($0) }
        writer.dynamic(head + Array(repeating: .copy(length: 258, distance: 7), count: 20), final: true)
        var original = Data("Name\nTriage\n".utf8)
        for _ in 0..<(20 * 258) { original.append(original[original.count - 7]) }
        let entry = ZipWriter.Entry("Skills.csv", deflated: writer.data, of: original)
        let ratio = (original.count + writer.data.count - 1) / writer.data.count  // the least ratio that holds it
        let archive = Self.archive([entry])

        #expect(try importer(limits: Self.limits(ratio: ratio)).importLinkedInArchive(archive).cv.skills.count > 100)
        #expect(throws: ImportError.tooLarge) { try importer(limits: Self.limits(ratio: ratio - 1)).importLinkedInArchive(archive) }
    }

    @Test("A bomb, a file that inflates a thousand times over, is too large before it inflates, and the log says the ratio")
    func bomb() throws {
        let size = 4_000_000
        let stream = Self.bombStream(holding: size)
        let entry = ZipWriter.Entry("Positions.csv", deflated: stream, of: Data(count: size))
        let logger = RecordingLogger()

        #expect(stream.count * 200 < size)
        #expect(throws: ImportError.tooLarge) { try importer(logger: logger).importLinkedInArchive(Self.archive([entry])) }
        let failed = try #require(logger.entry("import.failed"))
        #expect(failed.fields.contains(.token("limit", "archiveRatio")))
    }

    @Test("A file that declares more than the bound is too large without being read: its declared size lies about its stream")
    func lyingHeader() {
        var entry = ZipWriter.Entry("Positions.csv", "Company Name,Title\nA,B\n")
        entry.uncompressedSize = 6_000_000
        entry.compressedSize = 6_000_000
        #expect(throws: ImportError.tooLarge) { try importer().importLinkedInArchive(Self.archive([entry])) }
    }

    @Test("The archive of the standard bounds holds 100 MB, 5,000 entries, 5 MB a file, 10 MB together and 200 to 1")
    func standardBounds() {
        let standard = ArchiveLimits.standard
        #expect(standard.maximumArchiveBytes == 100_000_000)
        #expect(standard.maximumEntries == 5_000)
        #expect(standard.maximumFileBytes == 5_000_000)
        #expect(standard.maximumTotalBytes == 10_000_000)
        #expect(standard.maximumCompressionRatio == 200)
    }

    @Test("An archive of 5,001 entries is too large, and one of 5,000 is read")
    func entryCount() throws {
        let many = (0..<5_001).map { ZipWriter.Entry("Folder/file\($0).bin", Data([1])) }
        #expect(throws: ImportError.tooLarge) { try importer().importLinkedInArchive(Self.archive(many)) }
        let allowed = Array(many.dropLast(2)) + [ZipWriter.Entry("Skills.csv", "Name\nTriage\n")]
        let result = try importer().importLinkedInArchive(Self.archive(allowed))
        #expect(result.cv.skills.map(\.value) == ["Triage"])
    }

    @Test("An archive over 100 MB is too large before its records are read")
    func hundredMegabytes() {
        let big = Data(count: 100_000_001)
        #expect(throws: ImportError.tooLarge) { try importer().importLinkedInArchive(big) }
    }

    /// A deflate stream of `size` zeros, the first a literal and the rest copies of 258 bytes from one byte back.
    private static func bombStream(holding size: Int) -> Data {
        var writer = DeflateWriter()
        let copies = (size - 1) / 258, rest = (size - 1) % 258
        writer.dynamic(
            [.literal(0)] + Array(repeating: .copy(length: 258, distance: 1), count: copies)
                + Array(repeating: .literal(0), count: rest),
            final: true
        )
        return writer.data
    }

    // MARK: Cancellation

    @Test("A cancelled import stays a cancellation, not an unreadable archive")
    func cancelled() async {
        let work = Task { () throws -> ImportResult in
            withUnsafeCurrentTask { $0?.cancel() }
            return try importer().importLinkedInArchive(Self.archive())
        }
        let outcome = await work.result
        #expect(throws: CancellationError.self) { try outcome.get() }
    }
}
