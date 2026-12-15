import Foundation
import Testing
import PrestoCVDomain
@testable import PrestoCVImporting

/// A course on one line and, on the next, only a name and a year, with no lead such as "Issued by" (#789): "First Aid
/// at Work" over "Northgate Training Centre, 2023". The line may be the course's issuer and year, or a course of its
/// own with its year: "CS50 Lakewood University, 2023" and "Buchhaltung GmbH, 2023" are courses although they read as
/// a school's or a company's name. So the line stays a certification of its own, which the person checks; it never
/// joins the course above, where a wrong join would lose a certification without a word (#794). Every value here is
/// invented.
@Suite("A line with a name and a year under a course with neither")
struct CertificationIssuerCheckTests {

    private static let course = "First Aid at Work"

    private func read(_ lines: [String]) -> Findings {
        let (document, sections) = pasted((["Certifications"] + lines).joined(separator: "\n"))
        var findings = Findings(document: document)
        for section in sections where section.kind == .certifications {
            CertificationReader.read(section, into: &findings)
        }
        return findings
    }

    private func imported(_ text: String) throws -> ImportResult {
        try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText(text)
    }

    /// The certifications the review list asks the person to check.
    private func checked(_ result: ImportResult) -> [ReviewItem] {
        result.reviewList.filter { item in
            if case .certification = item.field { return true }
            return false
        }
    }

    // MARK: The line stays a certification of its own, and the person checks it

    /// Names that may be the issuer of the course above, in the six languages (a company, a training centre, a school,
    /// an online school, a body, a person, an academy), and courses that read as such names, the six words the reader
    /// takes at most among them.
    private static let names = [
        "Northgate Ltd", "Brenner GmbH", "Formazione Rossi S.r.l.", "Formatec SARL", "Formaciones Norte S.L.",
        "Alvorada Formação Lda.", "Northgate Training Centre", "Bildungszentrum Nord", "Centro di formazione Aurora",
        "Centre de formation Belvédère", "Centro de Formación Alameda", "Centro de Formação Alvorada",
        "Riverside College",
        "Hochschule für Gesundheit", "Università di Lindenau", "Université d'Avignon", "Universidad de Alameda",
        "Universidade de Alvorada", "Coursera", "Red Cross", "Dr. James Carter", "E-Learning Academy",
        "CS50 Lakewood University", "Buchhaltung GmbH", "Universität Lindenau Online-Kurs", "Fiscalité SARL",
        "Alpha Beta Gamma Delta Epsilon Zeta",
    ]

    @Test("A name and a year right under a course with neither stay a certification of its own, checked",
          arguments: names)
    func checksTheLine(name: String) throws {
        let found = read([Self.course, "\(name), 2023"])
        #expect(found.cv.certifications.map(\.name.value) == [Self.course, name])
        let first = try #require(found.cv.certifications.first)
        #expect(first.issuer == nil)
        #expect(first.year == nil)
        #expect(first.check == nil)
        let second = try #require(found.cv.certifications.last)
        #expect(second.year?.value == 2023)
        #expect(second.check == .descriptionOrEntryUnsure, "\(name)")
        #expect(found.unplaced.isEmpty)
    }

    @Test("The year stands after any separator, in brackets or with no separator at all",
          arguments: [" | 2023", " - 2023", " – 2023", "\t2023", ", 03/2023", ", March 2023", " 2023", " (2023)"])
    func separators(year: String) {
        let found = read([Self.course, "Northgate Training Centre\(year)"])
        #expect(found.cv.certifications.map(\.name.value) == [Self.course, "Northgate Training Centre"], "\(year)")
        #expect(found.cv.certifications.map(\.check) == [nil, .descriptionOrEntryUnsure], "\(year)")
    }

    @Test("The line is checked in capitals and in lower case too",
          arguments: ["NORTHGATE TRAINING CENTRE", "brenner gmbh", "UNIVERSIDAD DE ALAMEDA",
                      "cs50 lakewood university"])
    func casings(name: String) {
        let found = read([Self.course, "\(name), 2021"])
        #expect(found.cv.certifications.map(\.name.value) == [Self.course, name])
        #expect(found.cv.certifications.map(\.check) == [nil, .descriptionOrEntryUnsure])
    }

    @Test("The issue's example: four certifications, and the review list asks about the two lines that may be issuers")
    func issueExample() throws {
        let result = try imported("""
        Lena Marsh
        lena@example.org

        Certifications
        First Aid at Work
        Northgate Training Centre, 2023
        Food Hygiene Level 2
        Riverside College, 2021
        """)
        let certifications = result.cv.certifications
        #expect(certifications.map(\.name.value)
            == ["First Aid at Work", "Northgate Training Centre", "Food Hygiene Level 2", "Riverside College"])
        #expect(certifications.map { $0.year?.value } == [nil, 2023, nil, 2021])
        #expect(certifications.allSatisfy { $0.issuer == nil })
        #expect(checked(result).map(\.reason) == [.descriptionOrEntryUnsure, .descriptionOrEntryUnsure])
        #expect(checked(result).map(\.text) == ["Northgate Training Centre", "Riverside College"])
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    // MARK: A course that reads as a school's or a company's name is never joined to the course above

    @Test("Through the import, a course named like a school or a company stays a certification of its own, checked",
          arguments: ["CS50 Lakewood University, 2023", "Buchhaltung GmbH, 2023"])
    func reviewedText(line: String) throws {
        let result = try imported("Lena Marsh\nlena@example.org\n\nCertifications\nFirst Aid at Work\n\(line)\n")
        let name = String(line.prefix { $0 != "," })
        #expect(result.cv.certifications.map(\.name.value) == ["First Aid at Work", name])
        #expect(result.cv.certifications.map { $0.issuer?.value } == [nil, nil])
        #expect(result.cv.certifications.map { $0.year?.value } == [nil, 2023])
        #expect(checked(result).map(\.text) == [name])
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    @Test("In a PDF the course stays a certification of its own, checked, at the course's edge or indented and smaller",
          arguments: [("CS50 Lakewood University, 2023", 0.0, 9.5), ("CS50 Lakewood University, 2023", 12.0, 8.5),
                      ("Buchhaltung GmbH, 2023", 0.0, 9.5), ("Buchhaltung GmbH, 2023", 12.0, 8.5)])
    func reviewedPDF(line: String, indent: Double, size: Double) async throws {
        var sketch = PageSketch()
        sketch.put("Lena Marsh", x: 46, y: 50, size: 20, bold: true)
        sketch.put("Certifications", x: 46, y: 130, size: 11, bold: true)
        sketch.put("First Aid at Work", x: 46, y: 150, size: 9.5)
        sketch.put(line, x: 46 + indent, y: 164, size: size)
        let reader = ScriptedPDFReader(layout: .pages([sketch.page]))
        let result = try await ImportCV(pdfReader: reader, limits: .standard).importPDF(Data([1]))
        let name = String(line.prefix { $0 != "," })
        #expect(result.cv.certifications.map(\.name.value) == ["First Aid at Work", name])
        #expect(result.cv.certifications.map { $0.issuer?.value } == [nil, nil])
        #expect(result.cv.certifications.map { $0.year?.value } == [nil, 2023])
        #expect(checked(result).map(\.text) == [name])
    }

    // MARK: Guards: what stays as it was (green before and after the change)

    /// Courses whose names hold an organisation's or a school's word, or read as a school's or a company's name, in the
    /// six languages.
    private static let courseNames = [
        "ITIL Foundation", "Summer School", "Leadership Academy", "AWS Academy Cloud Foundations", "Bar Exam",
        "Basics of PLC", "Programming in SAS", "Preparing for College", "Running a Limited Company", "Doctoral School",
        "CS50 Lakewood University", "ECON 101 Riverside College", "University of Lakewood Online", "Bookkeeping Ltd",
        "Sommerakademie", "Universitätslehrgang Marketing", "Buchhaltung für die GmbH", "Buchhaltung GmbH",
        "Steuerrecht GmbH", "Universität Lindenau Online-Kurs", "Weiterbildung Hochschule Nordstadt", "Robotik AG",
        "Scuola estiva di statistica", "Contabilità S.r.l.", "Università di Lindenau Online", "Université d'été",
        "Fiscalité SARL", "Université de Belvédère MOOC", "Universidad de verano", "Nóminas S.L.",
        "Universidad de Alameda Online", "Universidade de verão", "Salários Lda", "Universidade de Alvorada MOOC",
    ]

    @Test("Under a bare course, a course named like an organisation or a school stays a certification of its own",
          arguments: courseNames)
    func courseUnderACourse(name: String) {
        let found = read([Self.course, "\(name), 2021", "Manual Handling", "Food Hygiene Level 2, 2019"])
        #expect(found.cv.certifications.map(\.name.value)
            == [Self.course, name, "Manual Handling", "Food Hygiene Level 2"], "\(name)")
        #expect(found.cv.certifications.map { $0.issuer?.value } == [nil, nil, nil, nil])
        #expect(found.cv.certifications.map { $0.year?.value } == [nil, 2021, nil, 2019])
    }

    @Test("A list with one course and its year on each line stays one certification per line, with nothing to check",
          arguments: courseNames)
    func listWithYears(name: String) {
        let found = read(["\(Self.course), 2022", "\(name), 2021", "Manual Handling, 2020"])
        #expect(found.cv.certifications.map(\.name.value) == [Self.course, name, "Manual Handling"], "\(name)")
        #expect(found.cv.certifications.map { $0.year?.value } == [2022, 2021, 2020])
        #expect(found.cv.certifications.allSatisfy { $0.check == nil })
    }

    @Test("Under a course with an issuer or a year, a name and a year stay a certification of its own, unchecked",
          arguments: ["First Aid at Work - Brenner GmbH", "First Aid at Work, 2022"])
    func courseWithIssuerOrYear(title: String) {
        let found = read([title, "Northgate Training Centre, 2023"])
        #expect(found.cv.certifications.map(\.name.value) == ["First Aid at Work", "Northgate Training Centre"])
        #expect(found.cv.certifications.allSatisfy { $0.check == nil })
    }

    /// Lines that are not one name, then one date: the date first, a period, two dates, more than six words, a second
    /// part, an address, no date.
    private static let otherLines = [
        "2023, Northgate Ltd", "01/2024 Erste Hilfe Auffrischung", "Northgate Ltd, 2021 – 2023",
        "Northgate Ltd, 2021, 2023", "Northgate Regional Safety and Rescue Training Board, 2023",
        "Northgate Ltd, Lakewood, 2023", "Northgate Ltd, 2023 https://northgate.example/first-aid",
        "Northgate Training Centre",
    ]

    @Test("A line that is not one name, then one date, stays as it reads, unchecked as a description",
          arguments: otherLines)
    func otherShapes(line: String) {
        let found = read([Self.course, line])
        #expect(found.cv.certifications.count == 2, "\(line)")
        #expect(found.cv.certifications.first?.issuer == nil, "\(line)")
        // "Lakewood" after a name names no organisation: the person checks it as the issuer (#790)
        let issuerToCheck = line == "Northgate Ltd, Lakewood, 2023"
        #expect(found.cv.certifications.map(\.check) == [nil, issuerToCheck ? .issuerUnsure : nil], "\(line)")
    }

    @Test("A line under the course's description is not taken for the course's issuer, and stays unchecked")
    func underADescription() {
        let description = "Covers resuscitation and the safe use of a defibrillator."
        let found = read([Self.course, description, "Northgate Ltd, 2023"])
        #expect(found.cv.certifications.map(\.name.value) == [Self.course, "Northgate Ltd"])
        #expect(found.cv.certifications.first?.issuer == nil)
        #expect(found.cv.certifications.last?.check == nil)
    }
}
