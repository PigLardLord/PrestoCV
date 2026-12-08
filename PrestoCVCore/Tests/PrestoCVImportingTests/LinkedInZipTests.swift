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

    @Test("An archive whose files are deflated, as archiving tools write them, gives the jobs its stored copy gives")
    func deflatedPositions() throws {
        let deflated = try #require(Data(base64Encoded: Self.deflatedArchive.joined()))
        let stored = ZipWriter([ZipWriter.Entry("Positions.csv", Self.positions)]).archive()
        let names = Set(LinkedInColumns.files.map(\.name))

        let files = try [deflated, stored].map { try ZipReader.entries(named: names, in: $0, limits: Self.limits) }
        let jobs = try files.map { try LinkedInArchive($0, limits: .standard).reading().result.cv.experience.map(Self.describe) }

        #expect(deflated.range(of: Data("Capo officina".utf8)) == nil, "the archive holds no text as it is")
        #expect(files[0] == ["Positions.csv": Data(Self.positions.utf8)])
        #expect(jobs[0].count == 3)
        #expect(jobs[0] == jobs[1])
    }

    /// `Connections.csv` and `Positions.csv` (the texts of `positionsFromTheArchive`), deflated at the default level by
    /// Python 3.14's `zipfile`: `z.writestr(zipfile.ZipInfo(name, (2026, 12, 7, 10, 0, 0)), text, zipfile.ZIP_DEFLATED)`
    /// for each, in a `zipfile.ZipFile(io.BytesIO(), "w")`, then base64.
    static let deflatedArchive = [
        "UEsDBBQAAAAIAABQh13mLCYlNQAAADoAAAAPAAAAQ29ubmVjdGlvbnMuY3N2c8ssKi5R8EvMTdXxSYSxnPPz8lKTS1JTFPzzuHwT",
        "izLzdQKK8ssSdQwMFbwS8xSMDIwMuABQSwMEFAAAAAgAAFCHXcAMVRjhAAAAQAEAAA0AAABQb3NpdGlvbnMuY3N2PZBBTsNADEX3",
        "OYXVtYloUQ9QpS0bQpGSC5iJGyxNxoNnGgGnZxIVNtaXv//TlxudIoVveKWJsZfsGY+cnEnMogFf1NEqukyWeYBLwLMESR+rri7X",
        "qzgJBKfEUxSFrrba19hQVNC7iZtG1QYJCp83ytkUJnaOQnGrBzgKjUGTAHtezLImGFhgZnHqZYO9WgljSwa7x90Wq8Mtl1Uko59S",
        "TuDNdCZs71DFnkYvFIbCBONZ0nKFrQZHXtgEO44Ftd3jmd9XZvVcYCPD6YumWJ5wiNG4AFKm/7KKf01K9GkZ++oXUEsBAhQDFAAA",
        "AAgAAFCHXeYsJiU1AAAAOgAAAA8AAAAAAAAAAAAAAIABAAAAAENvbm5lY3Rpb25zLmNzdlBLAQIUAxQAAAAIAABQh13ADFUY4QAA",
        "AEABAAANAAAAAAAAAAAAAACAAWIAAABQb3NpdGlvbnMuY3N2UEsFBgAAAAACAAIAeAAAAG4BAAAAAA==",
    ]
}
