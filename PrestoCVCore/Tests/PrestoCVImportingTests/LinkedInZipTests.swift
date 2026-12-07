import BoundedZip
import BoundedZipTestSupport
import Foundation
import Testing
@testable import PrestoCVImporting

/// LinkedIn's data archive from its ZIP to the draft (#166): the ZIP reader gives the files the import reads, and the
/// import reads them. The archive is invented, built here; a run with `--attachments-path` keeps the draft's jobs as text.
@Suite("LinkedIn's archive, from its ZIP to the draft")
struct LinkedInZipTests {

    /// The bounds of a LinkedIn archive (the analysis of #166): an archive of 100 MB and 5,000 entries at most, a file it
    /// reads of 5 MB, and 10 MB for all of them.
    static let limits = ZipLimits(
        maximumArchiveBytes: 100_000_000, maximumEntries: 5_000, maximumEntryBytes: 5_000_000, maximumTotalBytes: 10_000_000
    )

    static let positions = """
    Company Name,Title,Description,Location,Started On,Finished On
    Officina Esempio S.r.l.,Capo officina,"Coordino quattro meccanici
    - Diagnosi elettronica dei veicoli",Torino,Mar 2021,
    Autoriparazioni Prova,Meccanico,Tagliandi e revisioni,Moncalieri,Sep 2015,Feb 2021
    Garage Example,Apprendista meccanico,,Torino,2013,2015

    """

    /// A profile with an address and a birth date: the import never reads them.
    static let profile = """
    First Name,Last Name,Address,Birth Date,Headline
    Giulia,Esempio,Via Inventata 12 Torino,14 Mar 1987,Capo officina

    """

    /// A job as one line, then a line for each of its details.
    static func describe(_ job: ImportedExperience) -> String {
        let parts = [job.role?.value, job.employer?.value, job.location?.value, job.period?.value.traceText]
        let line = parts.map { $0 ?? "-" }.joined(separator: " · ")
        return ([line] + job.details.map { "  - " + $0.value }).joined(separator: "\n")
    }

    @Test("An archive's stored Positions.csv becomes the draft's jobs, its Profile.csv the person without the address and birth date, and its other files are never read")
    func positionsFromTheArchive() throws {
        let archive = ZipWriter([
            ZipWriter.Entry("Profile.csv", Self.profile),
            ZipWriter.Entry("Positions.csv", Self.positions),
            ZipWriter.Entry("Connections.csv", "First Name,Last Name,Connected On\nMario,Prova,01 Jan 2020\n"),
            ZipWriter.Entry("Rich Media/photo.jpg", Data([0xFF, 0xD8, 0xFF, 0xE0])),
        ]).archive()

        let files = try ZipReader.entries(named: Set(LinkedInColumns.files.map(\.name)), in: archive, limits: Self.limits)
        let result = try LinkedInArchive(files, limits: .standard).reading().result

        let jobs = result.cv.experience.map(Self.describe).joined(separator: "\n")
        Attachment.record(jobs, named: "linkedin-jobs.txt")
        #expect(files.keys.sorted() == ["Positions.csv", "Profile.csv"])
        #expect(result.cv.person.name?.value == "Giulia Esempio")
        #expect(result.cv.person.title?.value == "Capo officina")
        #expect(jobs == """
        Capo officina · Officina Esempio S.r.l. · Torino · 2021-03 – current
          - Coordino quattro meccanici
          - Diagnosi elettronica dei veicoli
        Meccanico · Autoriparazioni Prova · Moncalieri · 2015-09 – 2021-02
          - Tagliandi e revisioni
        Apprendista meccanico · Garage Example · Torino · 2013 – 2015
        """)
        #expect(result.unplaced.isEmpty)
        #expect(result.ungrounded.isEmpty)
        // Neither the address nor the birth date of the profile is in any text of the result
        let everything = [result.document.text, String(describing: result)]
        for value in ["Inventata", "Via", "14 Mar 1987", "1987", "Mario", "Connected"] {
            #expect(everything.allSatisfy { !$0.contains(value) }, "\(value)")
        }
    }
}
