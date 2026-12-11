import Foundation
import Testing
@testable import PrestoCVImporting

/// The two date cells of a position and what the import makes of them: the period as a script reads it, and the check.
struct LinkedInDates: Sendable, CustomTestStringConvertible {
    let started: String
    let finished: String
    let period: String?
    let check: CheckReason?
    var testDescription: String { "\"\(started)\" to \"\(finished)\"" }
}

/// The reading of LinkedIn's data archive, its files already read (#166). Every archive is invented, built here.
@Suite("Reading LinkedIn's data archive")
struct LinkedInImportTests {

    static func read(_ positions: String, limits: CSVLimits = .standard) throws -> ImportResult {
        try read(["Positions.csv": positions], limits: limits)
    }

    /// The files of an archive by name, with their text.
    static func read(_ files: [String: String], limits: CSVLimits = .standard) throws -> ImportResult {
        try LinkedInArchive(files.mapValues { Data($0.utf8) }, limits: limits).reading().result
    }

    private static let profileHeader = "First Name,Last Name,Maiden Name,Address,Birth Date,Headline,Summary,Industry,Zip Code,Geo Location,Twitter Handles,Websites\n"
    private static let educationHeader = "School Name,Start Date,End Date,Notes,Degree Name,Activities\n"

    private static let header = "Company Name,Title,Description,Location,Started On,Finished On\n"

    @Test("Each row of Positions.csv is a position whose every value quotes its cell")
    func positions() throws {
        let result = try Self.read(Self.header + """
        Ospedale Esempio,Infermiera,"Assistenza ai pazienti
        - Turni di notte",Torino,Mar 2019,
        Clinica Prova,Tirocinante,,Milano,2017,2018
        """)

        #expect(result.document.format == .linkedInArchive)
        let experience = result.cv.experience
        #expect(experience.map { $0.employer?.value } == ["Ospedale Esempio", "Clinica Prova"])
        #expect(experience.map { $0.role?.value } == ["Infermiera", "Tirocinante"])
        #expect(experience.map { $0.location?.value } == ["Torino", "Milano"])
        #expect(experience.map { $0.details.map(\.value) } == [["Assistenza ai pazienti", "Turni di notte"], []])
        #expect(experience.map { $0.period?.value.traceText } == ["2019-03 – current", "2017 – 2018"])
        #expect(experience.map(\.check) == [nil, nil])
        #expect(result.ungrounded.isEmpty)
        #expect(result.unplaced.isEmpty)
    }

    @Test("A date form gives its period, the current job for an empty end, or no period with its cells not imported", arguments: [
        LinkedInDates(started: "Jan 2020", finished: "Mar 2022", period: "2020-01 – 2022-03", check: nil),
        LinkedInDates(started: "2018", finished: "2019", period: "2018 – 2019", check: nil),
        LinkedInDates(started: "Jan 2020", finished: "", period: "2020-01 – current", check: nil),
        LinkedInDates(started: "13/2020", finished: "Mar 2022", period: nil, check: .periodUnreadable),
        LinkedInDates(started: "Jan 1800", finished: "Mar 2022", period: nil, check: .periodUnreadable),
        LinkedInDates(started: "Mar 2022", finished: "Jan 2020", period: nil, check: .periodUnreadable),
        LinkedInDates(started: "Jan 2020", finished: "Present", period: nil, check: .periodUnreadable),
        LinkedInDates(started: "soon", finished: "", period: nil, check: .periodUnreadable),
        LinkedInDates(started: "", finished: "Mar 2022", period: nil, check: .periodUnreadable),
        LinkedInDates(started: "", finished: "", period: nil, check: nil),
    ])
    func dates(_ dates: LinkedInDates) throws {
        let row = "Esempio,Infermiera,\(dates.started),\(dates.finished)\n"
        let result = try Self.read("Company Name,Title,Started On,Finished On\n" + row)

        let entry = try #require(result.cv.experience.first)
        #expect(entry.period?.value.traceText == dates.period)
        #expect((entry.period?.check ?? entry.check) == dates.check)
        let unplaced = dates.period == nil ? [dates.started, dates.finished].filter { !$0.isEmpty } : []
        #expect(result.unplaced.map(\.text) == unplaced)
        #expect(result.unplaced.allSatisfy { $0.section == .experience })
        #expect(result.ungrounded.isEmpty)
    }

    @Test("A date cell of two lines gives no period, and its lines are not imported")
    func dateOfTwoLines() throws {
        let result = try Self.read("Company Name,Title,Started On\nEsempio,Infermiera,\"Mar 2019\nMar 2020\"\n")

        #expect(result.cv.experience.first?.period == nil)
        #expect(result.cv.experience.first?.check == .periodUnreadable)
        #expect(result.unplaced.map(\.text) == ["Mar 2019", "Mar 2020"])
    }

    @Test("A byte order mark, CRLF and CR line ends, quoted commas and doubled quotes are read as CSV writes them")
    func csvForms() throws {
        let rows = "\"Esempio, S.p.A.\",\"Capo \"\"turno\"\"\"\rStudio 5\" Prova,Assistente\r\n"
        let result = try Self.read("\u{FEFF}Company Name,Title\r\n" + rows)

        #expect(result.cv.experience.map { $0.employer?.value } == ["Esempio, S.p.A.", "Studio 5\" Prova"])
        #expect(result.cv.experience.map { $0.role?.value } == ["Capo \"turno\"", "Assistente"])
    }

    @Test("A short row is padded, a long row's extra cell is not imported, a blank row is skipped, a formula is text")
    func rowShapes() throws {
        let rows = "Ospedale Esempio,Infermiera\n\n=SUM(A1),@Capo,+Torino,Extra\n"
        let result = try Self.read("Company Name,Title,Location\n" + rows)

        #expect(result.cv.experience.map { $0.employer?.value } == ["Ospedale Esempio", "=SUM(A1)"])
        #expect(result.cv.experience.map { $0.role?.value } == ["Infermiera", "@Capo"])
        #expect(result.cv.experience.map { $0.location?.value } == [nil, "+Torino"])
        #expect(result.unplaced.map(\.text) == ["Extra"])
    }

    @Test("A row whose cells are all empty is no position")
    func emptyRow() throws {
        let result = try Self.read("Company Name,Title\n , \nEsempio,Infermiera\n")

        #expect(result.cv.experience.map { $0.employer?.value } == ["Esempio"])
    }

    @Test("A row with a value but neither an employer nor a role is still a position, for the review list to flag")
    func rowWithoutEmployerAndRole() throws {
        let result = try Self.read("Company Name,Title,Location,Description\n,,Torino,Turni di notte\nEsempio,Infermiera,,\n")

        let entry = try #require(result.cv.experience.first)
        #expect(result.cv.experience.count == 2)
        #expect(entry.employer == nil && entry.role == nil)
        #expect(entry.location?.value == "Torino")
        #expect(entry.details.map(\.value) == ["Turni di notte"])
        #expect(result.unplaced.isEmpty)
    }

    @Test("Without its Company Name column, no row of Positions.csv is placed: its cells are text not imported")
    func missingColumn() throws {
        let result = try Self.read("Title,Location\nInfermiera,Torino\n")

        #expect(result.cv.experience.isEmpty)
        #expect(result.unplaced.map(\.text) == ["Infermiera", "Torino"])
    }

    @Test("A column named twice is read once, at its first place: the second is never read")
    func columnNamedTwice() throws {
        let result = try Self.read("Company Name,Title,company name\nEsempio,Infermiera,Prova\n")

        #expect(result.cv.experience.map { $0.employer?.value } == ["Esempio"])
        #expect(!result.document.text.contains("Prova"))
    }

    // MARK: Profile.csv

    @Test("Profile.csv gives the name, the headline as the title, the summary and the place, each quoting its cell")
    func profile() throws {
        let result = try Self.read(["Profile.csv": Self.profileHeader + """
        Lucia,Esempio,,,,Infermiera di reparto,"Dieci anni in ospedale.
        Turni di notte.",Sanità,,"Torino, Italia",,
        """])

        let person = result.cv.person
        #expect(person.name?.value == "Lucia Esempio")
        #expect(person.title?.value == "Infermiera di reparto")
        #expect(person.summary?.value == "Dieci anni in ospedale. Turni di notte.")
        #expect(person.location?.value == "Torino, Italia")
        #expect(person.name?.check == nil)
        #expect(person.title?.check == nil)
        #expect(result.ungrounded.isEmpty)
        #expect(result.unplaced.isEmpty)
    }

    @Test("An address, a birth date and the other columns of Profile.csv never reach the result")
    func profileNeverReadsPrivateColumns() throws {
        let result = try Self.read(["Profile.csv": Self.profileHeader
            + "Lucia,Esempio,Rossi,Via Inventata 12,1 Jan 1980,Infermiera,,Sanità,10100,Torino,@lucia_inventata,https://esempio.invalid\n"])

        let text = result.document.text
        for never in ["Via Inventata", "1 Jan 1980", "10100", "Rossi", "Sanità", "@lucia_inventata", "esempio.invalid"] {
            #expect(!text.contains(never))
        }
        #expect(result.unplaced.isEmpty)
        #expect(result.cv.person.links.isEmpty)
        #expect(result.cv.person.phone == nil && result.cv.person.email == nil)
    }

    @Test("Only the first row of Profile.csv is the person; a first name alone is the name")
    func profileRows() throws {
        let result = try Self.read(["Profile.csv": "First Name,Last Name\nLucia,\nMarco,Prova\n"])

        #expect(result.cv.person.name?.value == "Lucia")
        #expect(result.cv.person.name?.spans.count == 1)
        #expect(result.unplaced.map(\.text) == ["Marco", "Prova"])
    }

    @Test("A last name alone is the name")
    func profileLastNameOnly() throws {
        let result = try Self.read(["Profile.csv": "First Name,Last Name\n,Esempio\n"])

        #expect(result.cv.person.name?.value == "Esempio")
        #expect(result.unplaced.isEmpty)
    }

    @Test("A Profile.csv with a header and no row gives an empty person, and invents nothing")
    func profileWithoutRow() throws {
        let result = try Self.read(["Profile.csv": "First Name,Last Name\n", "Positions.csv": Self.header + "Esempio,Infermiera,,,,\n"])

        #expect(result.cv.person.name == nil && result.cv.person.title == nil)
        #expect(result.cv.person.summary == nil && result.cv.person.location == nil)
        #expect(result.cv.experience.count == 1)
        #expect(result.unplaced.isEmpty)
    }

    @Test("An archive whose only file is a Profile.csv without a row holds nothing to import")
    func profileWithoutRowAlone() {
        #expect(throws: ImportError.empty) {
            try LinkedInArchive(["Profile.csv": Data("First Name,Last Name\n".utf8)], limits: .standard)
        }
    }

    @Test("A column named twice in Profile.csv is read once, at its first place: the second is never read")
    func profileColumnNamedTwice() throws {
        let result = try Self.read(["Profile.csv": "First Name,Last Name,first name\nLucia,Esempio,Prova\n"])

        #expect(result.cv.person.name?.value == "Lucia Esempio")
        #expect(!result.document.text.contains("Prova"))
    }

    // MARK: Education.csv

    @Test("Each row of Education.csv is a study: school, degree, notes and the dates, an empty end being current")
    func education() throws {
        let result = try Self.read(["Education.csv": Self.educationHeader + """
        Università Esempio,Sep 2012,2015,"Tesi sul turno di notte
        Voto alto",Laurea in Infermieristica,Rappresentante
        Liceo Prova,2008,,,,
        """])

        let studies = result.cv.education
        #expect(studies.map { $0.school?.value } == ["Università Esempio", "Liceo Prova"])
        #expect(studies.map { $0.degree?.value } == ["Laurea in Infermieristica", nil])
        #expect(studies.map { $0.details.map(\.value) } == [["Tesi sul turno di notte", "Voto alto"], []])
        #expect(studies.map { $0.period?.value.traceText } == ["2012-09 – 2015", "2008 – current"])
        #expect(studies.map(\.check) == [nil, nil])
        #expect(!result.document.text.contains("Rappresentante"))
        #expect(result.ungrounded.isEmpty)
        #expect(result.unplaced.isEmpty)
    }

    @Test("A date of Education.csv that is no period is text not imported, and the study is marked to check")
    func educationDates() throws {
        let result = try Self.read(["Education.csv": Self.educationHeader + "Scuola Esempio,2020,2018,,,\nScuola Prova,soon,,,,\n"])

        #expect(result.cv.education.map(\.check) == [.periodUnreadable, .periodUnreadable])
        #expect(result.cv.education.allSatisfy { $0.period == nil })
        #expect(result.unplaced.map(\.text) == ["2020", "2018", "soon"])
        #expect(result.unplaced.allSatisfy { $0.section == .education })
    }

    @Test("A study with a degree and dates but an empty school is kept, for the review list to flag; nothing is lost")
    func studyWithoutSchool() throws {
        let result = try Self.read(["Education.csv": Self.educationHeader + ",2012,2015,,Laurea in Infermieristica,\n"])

        let study = try #require(result.cv.education.first)
        #expect(result.cv.education.count == 1)
        #expect(study.school == nil)
        #expect(study.degree?.value == "Laurea in Infermieristica")
        #expect(study.period?.value.traceText == "2012 – 2015")
        #expect(result.unplaced.isEmpty)
    }

    @Test("Without its School Name column, no row of Education.csv is placed: its cells are text not imported")
    func educationMissingColumn() throws {
        let result = try Self.read(["Education.csv": "Degree Name,Notes\nLaurea,Lode\n"])

        #expect(result.cv.education.isEmpty)
        #expect(result.unplaced.map(\.text) == ["Laurea", "Lode"])
    }

    // MARK: The files together

    @Test("Each file is read when present and none is needed: the others of an archive still give their part")
    func filesPresentOrMissing() throws {
        let files = [
            "Profile.csv": Self.profileHeader + "Lucia,Esempio,,,,Infermiera,,,,,,\n",
            "Positions.csv": Self.header + "Ospedale Esempio,Infermiera,,,2019,\n",
            "Education.csv": Self.educationHeader + "Liceo Prova,2008,2013,,,\n",
        ]
        for missing in [nil] + files.keys.map(Optional.some) {
            let result = try Self.read(files.filter { $0.key != missing })
            #expect((result.cv.person.name != nil) == (missing != "Profile.csv"))
            #expect(result.cv.experience.isEmpty == (missing == "Positions.csv"))
            #expect(result.cv.education.isEmpty == (missing == "Education.csv"))
            #expect(result.ungrounded.isEmpty && result.unplaced.isEmpty)
        }
    }

    @Test("A file the import does not read is ignored, whatever it holds")
    func undocumentedFile() throws {
        let files = ["Profile.csv": "First Name\nLucia\n", "Volunteering.csv": "Name\nNever read\n", "Address.csv": "Street\nNever\n"]
        let result = try Self.read(files)

        #expect(!result.document.text.contains("Never"))
        #expect(result.cv.person.name?.value == "Lucia")
    }

    @Test("The lines bound counts the lines of all the files together")
    func linesBoundAcrossFiles() throws {
        let tight = CSVLimits(maximumBytes: 200, maximumRows: 10, maximumColumns: 4, maximumCellCharacters: 50, maximumLines: 4)
        let files = [
            "Profile.csv": "First Name,Last Name\nLucia,Esempio\n",
            "Positions.csv": "Company Name,Title\nA,B\n",
            "Education.csv": "School Name\nScuola\n",
        ]
        #expect(throws: Never.self) { try Self.read(files.filter { $0.key != "Education.csv" }, limits: tight) }
        #expect(throws: LimitReached(.lines)) { try Self.read(files, limits: tight) }
    }

    // MARK: Outcomes

    @Test("An archive without a cell to read is empty, and a file that is not UTF-8 or never ends a quote unreadable")
    func emptyAndUnreadable() {
        let other = ["Notes.csv": Data("Company Name,Title\nEsempio,Infermiera\n".utf8)]
        let positions = { (text: String) in ["Positions.csv": Data(text.utf8)] }
        for files in [[:], positions("Company Name,Title\n"), positions("Company Name,Title\n,\n"), other] {
            #expect(throws: ImportError.empty) { try LinkedInArchive(files, limits: .standard) }
        }
        let notUTF8 = ["Positions.csv": Data([0x43, 0xFF, 0x0A])]
        for files in [notUTF8, positions("Company Name,Title\n\"Esempio,Infermiera\n")] {
            #expect(throws: ImportError.unreadable) { try LinkedInArchive(files, limits: .standard) }
        }
    }

    @Test("A file over its bytes, rows, columns or a cell's characters is refused at that bound")
    func bounds() {
        let tight = CSVLimits(maximumBytes: 200, maximumRows: 3, maximumColumns: 4, maximumCellCharacters: 20, maximumLines: 5)
        let files: [(String, LimitReached)] = [
            (String(repeating: "a", count: 201), LimitReached(.bytes)),
            ("A\nb\nc\nd\n", LimitReached(.lines)),
            ("A,B,C,D,E\n", LimitReached(.cells)),
            ("A\n" + String(repeating: "x", count: 21), LimitReached(.characters)),
        ]
        for (csv, bound) in files {
            #expect(throws: bound) { try Self.read(csv, limits: tight) }
        }
        // A blank row is skipped, so it counts toward no bound
        #expect(throws: Never.self) { try Self.read("Company Name,Title\n\n\r\n" + String(repeating: "x", count: 20), limits: tight) }
    }

    @Test("The lines the archive's text makes are bounded, so a small file of line breaks cannot make a huge text")
    func linesBound() throws {
        let tight = CSVLimits(maximumBytes: 200, maximumRows: 10, maximumColumns: 4, maximumCellCharacters: 50, maximumLines: 5)
        let lines = { (count: Int) in "Company Name,Title\nEsempio,\"" + String(repeating: "a\n", count: count) + "\"\n" }
        // The employer's line and the role's count too: 1 + 4 lines is the bound
        #expect(throws: Never.self) { try Self.read(lines(4), limits: tight) }
        #expect(throws: LimitReached(.lines)) { try Self.read(lines(5), limits: tight) }

        // A file of the standard bytes, whose cells are all line breaks: a million lines
        let row = "Esempio,Infermiera,\"" + String(repeating: "a\n", count: 4_000) + "\"\n"
        let big = "Company Name,Title,Description\n" + String(repeating: row, count: 245)
        #expect(big.utf8.count > 1_900_000 && big.utf8.count <= CSVLimits.standard.maximumBytes)
        #expect(throws: LimitReached(.lines)) { try Self.read(big) }
        // Exactly the standard bound it reads, a line more is refused
        let limit = CSVLimits.standard.maximumLines
        let half = "\"" + String(repeating: "a\n", count: limit / 2 - 2) + "\"\n"
        #expect(throws: Never.self) { try Self.read("Company Name,Title,Description\nE,R," + half + "E,R," + half) }
        #expect(throws: LimitReached(.lines)) { try Self.read("Company Name,Title,Description\nE,R," + half + "E,R," + half + "E\n") }
    }

    @Test("A reading whose task is cancelled stops with the cancellation")
    func cancellation() async throws {
        let archive = try LinkedInArchive(["Positions.csv": Data("Company Name,Title\nEsempio,Infermiera\n".utf8)], limits: .standard)
        let outcome = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return Result { try archive.reading() }
        }.value

        #expect(throws: CancellationError.self) { try outcome.get() }
    }
}
