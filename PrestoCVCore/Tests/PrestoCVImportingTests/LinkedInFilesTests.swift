import Foundation
import Testing
@testable import PrestoCVImporting
import PrestoCVDomain

/// A LinkedIn proficiency level and what the import makes of it (#166, the owner's decision D2): only the native level
/// is read as a level; every other one is shown as LinkedIn's words, to check.
struct LinkedInProficiency: Sendable, CustomTestStringConvertible {
    let words: String
    let isNative: Bool
    var testDescription: String { words }
}

/// Skills.csv, Languages.csv and Certifications.csv of LinkedIn's data archive, their files already read (#166). Every
/// archive is invented, built here.
@Suite("Reading the skills, languages and certifications of LinkedIn's data archive")
struct LinkedInFilesTests {

    private static let skillsHeader = "Name\n"
    private static let languagesHeader = "Name,Proficiency\n"
    private static let certificationsHeader = "Name,Url,Authority,Started On,Finished On,License Number\n"

    /// A complete archive: every file LinkedIn's export holds that the import reads.
    private static var complete: [String: String] {
        [
            "Profile.csv": "First Name,Last Name,Headline\nLucia,Esempio,Infermiera\n",
            "Positions.csv": "Company Name,Title,Started On\nOspedale Esempio,Infermiera,Mar 2019\n",
            "Education.csv": "School Name,Degree Name,Start Date,End Date\nUniversità Esempio,Laurea,2012,2015\n",
            "Skills.csv": skillsHeader + "Assistenza ai pazienti\nTriage\n",
            "Languages.csv": languagesHeader + "Italiano,Native or bilingual proficiency\nInglese,Professional working proficiency\n",
            "Certifications.csv": certificationsHeader
                + "BLSD,https://esempio.invalid/blsd,Croce Esempio,Jan 2021,Jan 2023,BL-123\n",
        ]
    }

    // MARK: A complete archive

    @Test("A complete archive of six files fills every mapped field, each value quoting its cell")
    func completeArchive() throws {
        let result = try LinkedInImportTests.read(Self.complete)
        let cv = result.cv

        #expect(cv.person.name?.value == "Lucia Esempio")
        #expect(cv.experience.map { $0.employer?.value } == ["Ospedale Esempio"])
        #expect(cv.education.map { $0.school?.value } == ["Università Esempio"])
        #expect(cv.skills.map(\.value) == ["Assistenza ai pazienti", "Triage"])
        #expect(cv.languages.map(\.name.value) == ["Italiano", "Inglese"])
        #expect(cv.languages.map { $0.level?.value } == [.native, nil])
        #expect(cv.languages.map { $0.levelWords?.value } == [nil, "Professional working proficiency"])
        let certification = try #require(cv.certifications.first)
        #expect(cv.certifications.count == 1)
        #expect(certification.name.value == "BLSD")
        #expect(certification.issuer?.value == "Croce Esempio")
        #expect(certification.year?.value == 2021)
        #expect(certification.link?.value.value == "https://esempio.invalid/blsd")
        #expect(certification.check == nil)
        // Only the license number is left over: it is no field, and the person can copy it
        #expect(result.unplaced.map(\.text) == ["BL-123"])
        #expect(result.unplaced.map(\.section) == [.certifications])
        #expect(result.ungrounded.isEmpty)
    }

    @Test("Each of the three files missing on its own, and all three missing, is no error: the rest still reads")
    func filesMissing() throws {
        let three = ["Skills.csv", "Languages.csv", "Certifications.csv"]
        let subsets = three.map { [$0] } + [three]
        for missing in subsets {
            let result = try LinkedInImportTests.read(Self.complete.filter { !missing.contains($0.key) })
            #expect(result.cv.skills.isEmpty == missing.contains("Skills.csv"))
            #expect(result.cv.languages.isEmpty == missing.contains("Languages.csv"))
            #expect(result.cv.certifications.isEmpty == missing.contains("Certifications.csv"))
            #expect(result.cv.person.name?.value == "Lucia Esempio")
            #expect(result.cv.experience.count == 1 && result.cv.education.count == 1)
            #expect(result.ungrounded.isEmpty)
        }
    }

    @Test("Each of the three files alone is an archive")
    func eachFileAlone() throws {
        for file in ["Skills.csv", "Languages.csv", "Certifications.csv"] {
            let result = try LinkedInImportTests.read([file: try #require(Self.complete[file])])
            #expect(result.cv.skills.count + result.cv.languages.count + result.cv.certifications.count > 0)
        }
    }

    // MARK: Required columns

    @Test("A file without its required column places none of its rows: their cells are text not imported", arguments: [
        ("Skills.csv", "Level\nExpert,Extra\nBeginner\n", ["Extra"], SectionKind.skills),
        ("Languages.csv", "Proficiency\nNative or bilingual proficiency\n", ["Native or bilingual proficiency"], SectionKind.languages),
        ("Certifications.csv", "Authority,Started On\nCroce Esempio,2021\n", ["Croce Esempio", "2021"], SectionKind.certifications),
    ])
    func missingRequiredColumn(file: String, csv: String, unplaced: [String], section: SectionKind) throws {
        let result = try LinkedInImportTests.read([file: csv, "Positions.csv": "Company Name,Title\nEsempio,Infermiera\n"])

        #expect(result.cv.skills.isEmpty && result.cv.languages.isEmpty && result.cv.certifications.isEmpty)
        #expect(result.cv.experience.count == 1)
        #expect(result.unplaced.map(\.text) == unplaced)
        #expect(result.unplaced.allSatisfy { $0.section == section })
    }

    // MARK: Skills

    @Test("Each row's name of Skills.csv is a skill, in order; a blank name is none, and every other column is never read")
    func skillRows() throws {
        let result = try LinkedInImportTests.read(["Skills.csv": "Name,Level\nTriage,Expert\n ,\nAssistenza,\n"])

        #expect(result.cv.skills.map(\.value) == ["Triage", "Assistenza"])
        #expect(!result.document.text.contains("Expert"))
        #expect(result.unplaced.isEmpty)
        #expect(result.ungrounded.isEmpty)
    }

    @Test("Two rows with one skill name are two skills: the import follows the file")
    func repeatedSkill() throws {
        let result = try LinkedInImportTests.read(["Skills.csv": "Name\nTriage\nTriage\n"])

        #expect(result.cv.skills.map(\.value) == ["Triage", "Triage"])
    }

    @Test("Control characters are removed from a cell, and a cell with nothing visible left is empty, in a new file and an old one")
    func controlCharacters() throws {
        let skills = try LinkedInImportTests.read(["Skills.csv": "Name\n\"\u{07}\u{200B}\"\nTriage\u{07}\n"])
        #expect(skills.cv.skills.map(\.value) == ["Triage"])

        let certifications = try LinkedInImportTests.read(["Certifications.csv": Self.certificationsHeader + "BLSD,,\"\u{07}Auth\u{0}x\",,,\n"])
        #expect(certifications.cv.certifications.first?.issuer?.value == "Authx")

        let positions = try LinkedInImportTests.read(["Positions.csv": "Company Name,Title\n\"\u{07}Ospedale\u{85}\",\"\u{200B} \u{7F}\"\n"])
        #expect(positions.cv.experience.first?.employer?.value == "Ospedale")
        #expect(positions.cv.experience.first?.role == nil)
        #expect(!positions.document.text.unicodeScalars.contains { $0.value < 0x20 && $0 != "\n" && $0 != "\t" })
    }

    @Test("VT, FF and NEL are line breaks, and the domain's text rule still breaks a line at each of them")
    func lineBreakControls() throws {
        let positions = try LinkedInImportTests.read(["Positions.csv": "Company Name,Title,Description\nOspedale\u{85}Esempio,Infermiera,\"Triage\u{0B}Turni di notte\u{0C}Pronto soccorso\u{85}Reparto\"\n"])
        let entry = try #require(positions.cv.experience.first)
        #expect(entry.details.map(\.value) == ["Triage", "Turni di notte", "Pronto soccorso", "Reparto"])
        #expect(entry.employer?.value == "Ospedale Esempio")

        let certifications = try LinkedInImportTests.read(["Certifications.csv": Self.certificationsHeader + "BLSD,,Croce\u{0B}Rossa,,,\n"])
        #expect(certifications.cv.certifications.first?.issuer?.value == "Croce Rossa")

        #expect(TextRules.multiLine("a\u{0B}b\u{0C}c\u{85}d") == "a\nb\nc\nd")
    }

    @Test("A dropped control character still counts as content: a quote after it does not open a quoted cell")
    func controlBeforeQuote() throws {
        let result = try LinkedInImportTests.read(["Positions.csv": "Company Name,Title,Location\nEsempio,\u{07}\"Infermiera,x\n"])

        #expect(result.cv.experience.first?.employer?.value == "Esempio")
        #expect(result.cv.experience.first?.role?.value == "\"Infermiera")
        #expect(result.cv.experience.first?.location?.value == "x")
    }

    @Test("A line with no visible character is an empty line; a cell of such lines is empty", arguments: [
        "\u{3164}", "\u{2800}", "\u{115F}\u{1160}", "\u{FFA0}", "\u{200B}\n\u{2060}",
    ])
    func invisibleCell(cell: String) throws {
        let result = try LinkedInImportTests.read(["Skills.csv": "Name\n\"\(cell)\"\nTriage\n"])

        #expect(result.cv.skills.map(\.value) == ["Triage"])
    }

    @Test("An invisible line is dropped from a multi-line cell, and what is visible stays")
    func invisibleLine() throws {
        let result = try LinkedInImportTests.read(["Positions.csv": "Company Name,Title,Description\nA,B,\"Led team\n\u{200B}\nShipped\"\n"])
        #expect(result.cv.experience.first?.details.map(\.value) == ["Led team", "Shipped"])

        let skill = try LinkedInImportTests.read(["Skills.csv": "Name\n\"Triage\n\u{200B}\"\n"])
        #expect(skill.cv.skills.map(\.value) == ["Triage"])
    }

    @Test("A description broken with a line or paragraph separator reads like one broken with an ordinary line break", arguments: ["\u{2028}", "\u{2029}"])
    func separatorsBreakLines(separator: String) throws {
        func details(_ breakText: String) throws -> [String] {
            let csv = "Company Name,Title,Description\nA,B,\"Led\(breakText)\u{200B}\(breakText)Shipped\(breakText)Done\"\n"
            return try LinkedInImportTests.read(["Positions.csv": csv]).cv.experience.first?.details.map(\.value) ?? []
        }

        #expect(try details("\n") == ["Led", "Shipped", "Done"])
        #expect(try details(separator) == ["Led", "Shipped", "Done"])
    }

    @Test("The reader breaks a line at exactly the scalars the domain's text rule breaks it at, over the controls and the separators")
    func lineBreaksMirrorTheTextRule() throws {
        let candidates = Array(0...0x9F) + [0x2028, 0x2029]
        for value in candidates {
            let scalar = try #require(Unicode.Scalar(UInt32(value)))
            let text = "a\(scalar)b"
            let domainBreaks = TextRules.multiLine(text).contains("\n")
            let csv = "Company Name,Title,Description\nA,B,\"\(text)\"\n"
            let details = try LinkedInImportTests.read(["Positions.csv": csv]).cv.experience.first?.details.map(\.value) ?? []
            #expect((details.count == 2) == domainBreaks, "U+\(String(value, radix: 16, uppercase: true))")
        }
    }

    /// Every shape of a line that shows nothing: no scalar of it draws on its own.
    private static let invisibleLines = [
        "\u{0301}", "\u{FFFC}", "\u{0301}\u{0302}", "\u{FFFC}\u{0301}", "\u{200B}\u{0301}", "\u{0903}", "\u{20DD}",
        "\u{FE0F}", "\u{034F}", "\u{E000}", "\u{0378}", " \u{FFFC} ", "\u{2800}\u{FFFC}", "\u{3164}\u{0301}", "\u{FEFF}",
    ]

    @Test("A skill made only of an accent, an object placeholder or another scalar that draws nothing is no skill", arguments: invisibleLines)
    func invisibleSkill(cell: String) throws {
        let result = try LinkedInImportTests.read(["Skills.csv": "Name\n\"\(cell)\"\nTriage\n"])

        #expect(result.cv.skills.map(\.value) == ["Triage"])
    }

    @Test("A line of a description that draws nothing is no detail, whatever its kind and whichever line break surrounds it", arguments: invisibleLines)
    func invisibleDetail(line: String) throws {
        for separator in ["\n", "\u{2028}", "\r\n"] {
            let csv = "Company Name,Title,Description\nA,B,\"Led\(separator)\(line)\(separator)Shipped\"\n"
            let details = try LinkedInImportTests.read(["Positions.csv": csv]).cv.experience.first?.details.map(\.value)
            #expect(details == ["Led", "Shipped"])
        }
    }

    @Test("A mark after a letter and a placeholder beside text stay: the line draws on its own")
    func marksAndPlaceholdersWithText() throws {
        let result = try LinkedInImportTests.read(["Skills.csv": "Name\ne\u{0301}\n\u{FFFC}Triage\n\u{0301}x\n"])

        #expect(result.cv.skills.map(\.value) == ["e\u{0301}", "\u{FFFC}Triage", "\u{0301}x"])
    }

    @Test("Text without these characters reads exactly as before", arguments: ["Triage", "C++ / C#", "42", "a © 2020", "¿Qué?", "a ★ b", "Q&A (2020)"])
    func plainTextUnchanged(text: String) throws {
        let result = try LinkedInImportTests.read(["Skills.csv": "Name\n\"\(text)\"\n"])
        #expect(result.cv.skills.map(\.value) == [text])

        let details = try LinkedInImportTests.read(["Positions.csv": "Company Name,Title,Description\nA,B,\"\(text)\nsecond\"\n"])
        #expect(details.cv.experience.first?.details.map(\.value) == [text, "second"])
    }

    @Test("Text that is visible stays as it was: tabs, CRLF and CR in quotes, joiners, emoji, Devanagari and CJK", arguments: [
        "می\u{200C}خواهم", "👩\u{200D}⚕\u{FE0F}", "नमस्ते", "看護師", "a\tb",
    ])
    func visibleStays(text: String) throws {
        let result = try LinkedInImportTests.read(["Skills.csv": "Name\n\"\(text)\"\n"])
        #expect(result.cv.skills.first?.value == text)

        let breaks = try LinkedInImportTests.read(["Positions.csv": "Company Name,Title,Description\nA,B,\"x\r\ny\rz\"\n"])
        #expect(breaks.cv.experience.first?.details.map(\.value) == ["x", "y", "z"])
    }

    // MARK: Languages

    @Test("Native or bilingual is the native level; every other LinkedIn level is words to check, with no level", arguments: [
        LinkedInProficiency(words: "Native or bilingual proficiency", isNative: true),
        LinkedInProficiency(words: "Full professional proficiency", isNative: false),
        LinkedInProficiency(words: "Professional working proficiency", isNative: false),
        LinkedInProficiency(words: "Limited working proficiency", isNative: false),
        LinkedInProficiency(words: "Elementary proficiency", isNative: false),
        LinkedInProficiency(words: "Fluente", isNative: false),
        LinkedInProficiency(words: "Not native", isNative: false),
        LinkedInProficiency(words: "Non-native speaker", isNative: false),
        LinkedInProficiency(words: "Elementary proficiency (not native)", isNative: false),
        LinkedInProficiency(words: "Native proficiency", isNative: false),
        LinkedInProficiency(words: "Native or bilingual", isNative: false),
        LinkedInProficiency(words: "NATIVE OR BILINGUAL PROFICIENCY", isNative: true),
        LinkedInProficiency(words: "native  or bilingual proficiency", isNative: true),
    ])
    func proficiency(_ level: LinkedInProficiency) throws {
        let result = try LinkedInImportTests.read(["Languages.csv": Self.languagesHeader + "Inglese,\(level.words)\n"])

        let language = try #require(result.cv.languages.first)
        #expect(language.name.value == "Inglese")
        if level.isNative {
            #expect(language.level?.value == .native)
            #expect(language.level?.reading == .languageLevel)
            #expect(language.levelWords == nil)
        } else {
            #expect(language.level == nil)
            #expect(language.levelWords?.value == level.words)
            #expect(language.levelWords?.check == .levelNotCEFR)
        }
        #expect(result.unplaced.isEmpty)
        #expect(result.ungrounded.isEmpty)
    }

    @Test("Case and the spaces around and inside LinkedIn's native words do not matter")
    func nativeWithOddSpaces() throws {
        let result = try LinkedInImportTests.read(["Languages.csv": Self.languagesHeader + "Italiano,\"  NATIVE OR BILINGUAL PROFICIENCY \"\n"])

        #expect(result.cv.languages.first?.level?.value == .native)
        #expect(result.cv.languages.first?.levelWords == nil)
        #expect(result.ungrounded.isEmpty)
    }

    @Test("A language with no proficiency has neither a level nor words; one that reads as a CEFR level is still no level")
    func languageWithoutLevel() throws {
        let result = try LinkedInImportTests.read(["Languages.csv": Self.languagesHeader + "Tedesco,\nFrancese,B2\n"])

        #expect(result.cv.languages.map(\.name.value) == ["Tedesco", "Francese"])
        #expect(result.cv.languages.allSatisfy { $0.level == nil })
        #expect(result.cv.languages.map { $0.levelWords?.value } == [nil, "B2"])
        #expect(result.cv.languages.map { $0.levelWords?.check } == [nil, .levelNotCEFR])
        #expect(result.ungrounded.isEmpty)
    }

    @Test("A row of Languages.csv with a proficiency and no name is not placed: its cell is text not imported")
    func languageWithoutName() throws {
        let result = try LinkedInImportTests.read(["Languages.csv": Self.languagesHeader + ",Native or bilingual proficiency\nItaliano,\n"])

        #expect(result.cv.languages.map(\.name.value) == ["Italiano"])
        #expect(result.unplaced.map(\.text) == ["Native or bilingual proficiency"])
    }

    // MARK: Certifications

    @Test("A certification with only a name has no issuer, year or link, and nothing is invented")
    func certificationWithOnlyAName() throws {
        let result = try LinkedInImportTests.read(["Certifications.csv": Self.certificationsHeader + "BLSD,,,,,\n"])

        let certification = try #require(result.cv.certifications.first)
        #expect(certification.name.value == "BLSD")
        #expect(certification.issuer == nil && certification.year == nil && certification.link == nil)
        #expect(certification.check == nil)
        #expect(result.unplaced.isEmpty)
    }

    @Test("The year of a certification is the year of its start, in either date form", arguments: [
        ("Jan 2021", 2021), ("JAN 2021", 2021), (" 2021 ", 2021), ("Sept 2020", 2020), ("2019", 2019), ("Dec 1999", 1999),
    ])
    func certificationYear(started: String, year: Int) throws {
        let result = try LinkedInImportTests.read(["Certifications.csv": Self.certificationsHeader + "BLSD,,,\(started),,\n"])

        #expect(result.cv.certifications.first?.year?.value == year)
        #expect(result.cv.certifications.first?.year?.reading == .year)
        #expect(result.unplaced.isEmpty)
        #expect(result.ungrounded.isEmpty)
    }

    @Test("An unparseable start has no year: the cell is text not imported, and the finish is never read", arguments: [
        "soon", "13/2021", "Jan 1800", "2021 to 2023", "",
    ])
    func certificationUnreadableDate(started: String) throws {
        let result = try LinkedInImportTests.read(["Certifications.csv": Self.certificationsHeader + "BLSD,,,\(started),Jan 2023,\n"])

        let certification = try #require(result.cv.certifications.first)
        #expect(certification.year == nil)
        #expect(result.unplaced.map(\.text) == (started.isEmpty ? [] : [started]))
        #expect(!result.document.text.contains("Jan 2023"))
        #expect(result.cv.certifications.count == 1)
    }

    @Test("A URL that is not http or https is no link: its cell is text not imported", arguments: [
        "javascript:alert(1)", "ftp://esempio.invalid/c", "esempio.invalid/c", "file:///etc/passwd", "https://user:pw@esempio.invalid",
    ])
    func certificationBadURL(url: String) throws {
        let result = try LinkedInImportTests.read(["Certifications.csv": Self.certificationsHeader + "BLSD,\(url),,,,\n"])

        let certification = try #require(result.cv.certifications.first)
        #expect(certification.link == nil)
        #expect(result.unplaced.map(\.text) == [url])
        #expect(result.ungrounded.isEmpty)
    }

    @Test("An http address is a link, as is an https one")
    func certificationHTTP() throws {
        let result = try LinkedInImportTests.read(["Certifications.csv": Self.certificationsHeader + "A,http://esempio.invalid/a,,,,\nB,https://esempio.invalid/b,,,,\n"])

        #expect(result.cv.certifications.map { $0.link?.value.value } == ["http://esempio.invalid/a", "https://esempio.invalid/b"])
        #expect(result.unplaced.isEmpty)
    }

    @Test("The license number is no field: it is text not imported, to copy, and is never in a field")
    func licenseNumber() throws {
        let result = try LinkedInImportTests.read(["Certifications.csv": Self.certificationsHeader + "BLSD,,Croce Esempio,2021,,LIC-7788\n"])

        #expect(result.unplaced.map(\.text) == ["LIC-7788"])
        #expect(result.unplaced.map(\.section) == [.certifications])
        let certification = try #require(result.cv.certifications.first)
        #expect([certification.name.value, certification.issuer?.value].allSatisfy { $0?.contains("LIC-7788") == false })
    }

    @Test("A row of Certifications.csv without a name is not placed: its cells are text not imported")
    func certificationWithoutName() throws {
        let result = try LinkedInImportTests.read(["Certifications.csv": Self.certificationsHeader + ",,Croce Esempio,2021,,\nBLSD,,,,,\n"])

        #expect(result.cv.certifications.map(\.name.value) == ["BLSD"])
        #expect(result.unplaced.map(\.text) == ["Croce Esempio", "2021"])
    }

    // MARK: Hostile cells and bounds

    @Test("A cell that looks like a formula stays text in each file, never evaluated")
    func formulas() throws {
        let result = try LinkedInImportTests.read([
            "Skills.csv": "Name\n=HYPERLINK(\"http://esempio.invalid\")\n+1\n",
            "Languages.csv": "Name,Proficiency\n@Italiano,=1+1\n",
            "Certifications.csv": "Name,Url,Authority\n=CMD|' /C calc'!A0,,@Croce\n",
        ])

        #expect(result.cv.skills.map(\.value) == ["=HYPERLINK(\"http://esempio.invalid\")", "+1"])
        #expect(result.cv.languages.map(\.name.value) == ["@Italiano"])
        #expect(result.cv.languages.first?.levelWords?.value == "=1+1")
        #expect(result.cv.certifications.map(\.name.value) == ["=CMD|' /C calc'!A0"])
        #expect(result.cv.certifications.first?.issuer?.value == "@Croce")
        #expect(result.ungrounded.isEmpty)
    }

    @Test("The CSV bounds hold for the three files, and the lines bound counts them with the others")
    func bounds() throws {
        let tight = CSVLimits(maximumBytes: 200, maximumRows: 10, maximumColumns: 6, maximumCellCharacters: 20, maximumLines: 4)
        #expect(throws: LimitReached(.lines)) { try LinkedInImportTests.read(["Skills.csv": "Name\na\nb\nc\nd\ne\n"], limits: tight) }
        #expect(throws: LimitReached(.bytes)) { try LinkedInImportTests.read(["Languages.csv": String(repeating: "a", count: 201)], limits: tight) }
        #expect(throws: LimitReached(.characters)) {
            try LinkedInImportTests.read(["Certifications.csv": "Name\n" + String(repeating: "x", count: 21)], limits: tight)
        }
        #expect(throws: LimitReached(.cells)) {
            try LinkedInImportTests.read(["Skills.csv": "Name,A,B,C,D,E,F\n"], limits: tight)
        }
        let files = ["Skills.csv": "Name\na\nb\n", "Languages.csv": "Name\nx\ny\n", "Certifications.csv": "Name\nz\n"]
        #expect(throws: Never.self) { try LinkedInImportTests.read(files.filter { $0.key != "Certifications.csv" }, limits: tight) }
        #expect(throws: LimitReached(.lines)) { try LinkedInImportTests.read(files, limits: tight) }
    }

    @Test("A file of the three that is not UTF-8, or whose quote never closes, is unreadable")
    func unreadable() {
        for file in ["Skills.csv", "Languages.csv", "Certifications.csv"] {
            #expect(throws: ImportError.unreadable) { try LinkedInArchive([file: Data([0x4E, 0xFF, 0x0A])], limits: .standard) }
            #expect(throws: ImportError.unreadable) { try LinkedInArchive([file: Data("Name\n\"never".utf8)], limits: .standard) }
        }
    }
}
