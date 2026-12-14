import Foundation
import Testing
@testable import PrestoCVImporting

/// A head of two lines, one above the other, and what each of them is.
struct HeadLines: Sendable, CustomTestStringConvertible {
    let above: String
    let below: String
    let name: String
    let title: String
    /// The first words of the CV under its head, in the CV's language.
    let body: String

    var testDescription: String { "\(above) / \(below)" }

    /// The title above the name.
    static func titleAbove(_ title: String, _ name: String, _ language: Language) -> HeadLines {
        HeadLines(above: title, below: name, name: name, title: title, body: language.body)
    }

    /// The name above its title.
    static func nameAbove(_ name: String, _ title: String, _ language: Language) -> HeadLines {
        HeadLines(above: name, below: title, name: name, title: title, body: language.body)
    }

    enum Language: Sendable {
        case english, german, italian, french, spanish, portuguese

        var body: String {
            switch self {
            case .english: "Experience\nSales Assistant\nNorthwind Traders\n2019 – 2023"
            case .german: "Berufserfahrung\nVerkäuferin\nNordwind Handel\n2019 – 2023"
            case .italian: "Esperienza\nCommessa\nNegozio Verdi\n2019 – 2023"
            case .french: "Expérience\nVendeuse\nMaison Leroy\n2019 – 2023"
            case .spanish: "Experiencia\nDependienta\nTienda Norte\n2019 – 2023"
            case .portuguese: "Experiência\nVendedora\nLoja Norte\n2019 – 2023"
            }
        }
    }

    /// The head over the lines under it and the CV's body.
    func text(under tail: String) -> String {
        "\(above)\n\(below)\(tail)\n\n\(body)"
    }
}

/// A job title written above the person's name (#539): the title is the title and the name is the name, in every
/// language the import reads, with or without contacts under the name. Nothing tells the order apart but the words, so
/// both stay to be checked, and nothing of the head is lost. The other shapes of a head keep the reading they had.
@Suite("A job title above the name")
struct TitleAboveTheNameTests {

    private func importing(_ text: String) throws -> ImportResult {
        try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText(text)
    }

    /// What may come under the two lines: nothing, an e-mail, a labelled e-mail, an e-mail and a phone on one line, a
    /// known town and an e-mail.
    private static let tails = [
        "", "\nperson@example.com", "\nEmail: person@example.com", "\nperson@example.com | +44 20 7946 0000",
        "\nBerlin\nperson@example.com",
    ]

    // MARK: The title above the name

    /// Both lines have the shape of a name; only the words of the first one make it the title.
    @Test("A title above the name is the title and the name the name, both to be checked", arguments: [
        HeadLines.titleAbove("Web Developer", "Anna Weber", .english),
        HeadLines.titleAbove("Senior Software Engineer", "Rebecca Cook", .english),
        HeadLines.titleAbove("WEB DEVELOPER", "ANNA WEBER", .english),
        HeadLines.titleAbove("Data Analyst", "Lena van der Berg", .english),
        HeadLines.titleAbove("Teamleiter Vertrieb", "Lena Fischer", .german),
        HeadLines.titleAbove("Senior Softwareentwickler", "Anna Koch", .german),
        HeadLines.titleAbove("Responsabile Comunicazione", "Maria Rossi", .italian),
        HeadLines.titleAbove("RESPONSABILE COMUNICAZIONE", "MARIA ROSSI", .italian),
        HeadLines.titleAbove("Sviluppatore Web", "Marco De Luca", .italian),
        HeadLines.titleAbove("Ingegnera Civile", "Giulia Romano", .italian),
        HeadLines.titleAbove("Ingegnere Edile", "Giulia Romano", .italian),
        HeadLines.titleAbove("Project Manager", "Anna Weber", .english),
        HeadLines.titleAbove("Directeur Commercial", "Claire Martin", .french),
        HeadLines.titleAbove("Développeur Full Stack", "Jean-Luc Dubois", .french),
        HeadLines.titleAbove("Desarrolladora Web", "María José García López", .spanish),
        HeadLines.titleAbove("Ingeniero de Software", "Carlos Herrero", .spanish),
        // "Junior" is a given name too, and the line under it may be a name: the two lines change places (#769)
        HeadLines.titleAbove("Junior Developer", "Anna Weber", .english),
        HeadLines.titleAbove("Junior Director", "Anna Weber", .english),
        HeadLines.titleAbove("JUNIOR DIRECTOR", "ANNA WEBER", .english),
        HeadLines.titleAbove("Junior Berater", "Lena Fischer", .german),
        HeadLines.titleAbove("Sviluppatore Junior", "Maria Rossi", .italian),
        HeadLines.titleAbove("Développeur Junior", "Claire Martin", .french),
        HeadLines.titleAbove("Desarrollador Junior", "Lucía Pérez", .spanish),
        HeadLines.titleAbove("Desenvolvedor Júnior", "Ana Costa", .portuguese),
        // A surname may be a word of a field: only a line that opens with one is no name
        HeadLines.titleAbove("Junior Developer", "Michael Kitchen", .english),
        HeadLines.titleAbove("Desenvolvedor Júnior", "Ana Stack", .portuguese),
    ], tails)
    func titleInTheShapeOfANameAbove(head: HeadLines, tail: String) throws {
        let result = try importing(head.text(under: tail))
        let person = result.cv.person
        #expect(person.name?.value == head.name)
        #expect(person.name?.check == .nameByPosition)
        #expect(person.title?.value == head.title)
        #expect(person.title?.check == .titleByPosition)
        #expect(person.email?.value.value == (tail.contains("@") ? "person@example.com" : nil))
        #expect(result.unplaced.isEmpty, "\(result.unplaced.map(\.text))")
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    /// A title in one word, with a slash or with a word in lower case has no shape of a name.
    @Test("A title with no shape of a name above a name with no title under it is the title, checked", arguments: [
        HeadLines.titleAbove("Electrician", "Anna Weber", .english),
        HeadLines.titleAbove("UX/UI Designer", "Anna Weber", .english),
        HeadLines.titleAbove("Head of Sales", "Rebecca Cook", .english),
        HeadLines.titleAbove("Krankenpfleger", "Lena Fischer", .german),
        HeadLines.titleAbove("Kauffrau für Büromanagement", "Lena van der Berg", .german),
        HeadLines.titleAbove("Full-Stack Developer", "Anna Weber", .english),
        HeadLines.titleAbove("Softwareentwickler", "Lena Fischer", .german),
        HeadLines.titleAbove("Elettricista", "Mario Rossi", .italian),
        HeadLines.titleAbove("Ingegnere informatico", "Maria Rossi", .italian),
        HeadLines.titleAbove("Responsabile di Magazzino", "Mario Rossi", .italian),
        HeadLines.titleAbove("Chargée de communication", "Claire Martin", .french),
        HeadLines.titleAbove("Electricista", "María José García López", .spanish),
    ], tails)
    func titleWithNoShapeOfANameAbove(head: HeadLines, tail: String) throws {
        let result = try importing(head.text(under: tail))
        let person = result.cv.person
        #expect(person.name?.value == head.name)
        #expect(person.name?.check == .nameByPosition)
        #expect(person.title?.value == head.title)
        #expect(person.title?.check == .titleByPosition)
        #expect(result.unplaced.isEmpty, "\(result.unplaced.map(\.text))")
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    @Test("A title above the name under the document's title is the title, and the name the name")
    func titleAboveUnderTheDocumentTitle() throws {
        for (text, name, title) in [
            ("CURRICULUM VITAE\nWeb Developer\nAnna Weber\nperson@example.com", "Anna Weber", "Web Developer"),
            ("Lebenslauf\nTeamleiter Vertrieb\nLena Fischer\nperson@example.de", "Lena Fischer", "Teamleiter Vertrieb"),
            ("Curriculum Vitae\nElettricista\nMario Rossi\nperson@example.it", "Mario Rossi", "Elettricista"),
        ] {
            let person = try importing(text).cv.person
            #expect(person.name?.value == name, "\(text)")
            #expect(person.title?.value == title, "\(text)")
            #expect(person.title?.check == .titleByPosition, "\(text)")
        }
    }

    // MARK: The shapes that keep their reading

    @Test("The name above its title stays the name, whatever the title's words", arguments: [
        HeadLines.nameAbove("Anna Weber", "Web Developer", .english),
        HeadLines.nameAbove("ANNA WEBER", "WEB DEVELOPER", .english),
        HeadLines.nameAbove("Rebecca Cook", "Senior Nurse", .english),
        HeadLines.nameAbove("Lena Fischer", "Teamleiter Vertrieb", .german),
        HeadLines.nameAbove("Maria Rossi", "Responsabile Comunicazione", .italian),
        HeadLines.nameAbove("Claire Martin", "Directeur Commercial", .french),
        HeadLines.nameAbove("María José García López", "Desarrolladora Web", .spanish),
    ], tails)
    func nameAboveItsTitle(head: HeadLines, tail: String) throws {
        let result = try importing(head.text(under: tail))
        #expect(result.cv.person.name?.value == head.name)
        #expect(result.cv.person.title?.value == head.title)
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    @Test("A name with a word of a trade or of a rank, above a line no list knows, stays the name", arguments: [
        HeadLines.nameAbove("Rebecca Cook", "Community Outreach", .english),
        HeadLines.nameAbove("Anna Planner", "Community Outreach", .english),
        HeadLines.nameAbove("Rebecca Nurse", "Community Outreach", .english),
        HeadLines.nameAbove("Mark Mason", "Site Supervisor", .english),
        HeadLines.nameAbove("Paul Head", "Full Stack", .english),
        HeadLines.nameAbove("Anna Senior", "Team Payments", .english),
        HeadLines.nameAbove("Line Cook", "Community Outreach", .english),
        HeadLines.nameAbove("Anna Koch", "Community Outreach", .german),
        HeadLines.nameAbove("Anna Hofmeister", "Community Outreach", .german),
        HeadLines.nameAbove("Thomas Kaufmann", "Community Outreach", .german),
        HeadLines.nameAbove("Lena Pfleger", "Community Outreach", .german),
        HeadLines.nameAbove("Anna Leiter", "Community Outreach", .german),
        // A surname that ends in a compound role or starts with its stem, alone or beside a word of rank, in any case
        // and order: no evidence of a title, whatever the line under it
        HeadLines.nameAbove("Anna Schneider-Kaufmann", "Community Outreach", .german),
        HeadLines.nameAbove("ANNA SCHNEIDER-KAUFMANN", "COMMUNITY OUTREACH", .german),
        HeadLines.nameAbove("Anna Gotthelfer", "Community Outreach", .german),
        HeadLines.nameAbove("GOTTHELFER Anna", "Community Outreach", .german),
        HeadLines.nameAbove("Anna von Gotthelfer", "Community Outreach", .german),
        HeadLines.nameAbove("Thomas Meier-Leiter", "Customer Success", .german),
        HeadLines.nameAbove("Anna Müller-Fahrer", "Bad Liebenstein", .german),
        HeadLines.nameAbove("Marco Ingegneri", "Community Outreach", .italian),
        HeadLines.nameAbove("Ingegneri Marco", "Community Outreach", .italian),
        HeadLines.nameAbove("John Cook Senior", "Community Outreach", .english),
        HeadLines.nameAbove("Junior Carpinteiro", "Community Outreach", .spanish),
        HeadLines.nameAbove("Ana Sales Carpintero", "Community Outreach", .spanish),
        // A role word that no list takes for a name, as the surname or a part of it: the given name or the other part
        // is no word of a title, so the line stays the name
        HeadLines.nameAbove("Anna Müller-Director", "Community Outreach", .english),
        HeadLines.nameAbove("ANNA MÜLLER-DIRECTOR", "COMMUNITY OUTREACH", .english),
        HeadLines.nameAbove("Müller-Director Anna", "Community Outreach", .english),
        HeadLines.nameAbove("MÜLLER-DIRECTOR Anna", "Community Outreach", .english),
        HeadLines.nameAbove("Anna Director-Müller", "Community Outreach", .english),
        HeadLines.nameAbove("Anna Director", "Community Outreach", .english),
        HeadLines.nameAbove("Director Anna", "Community Outreach", .english),
        HeadLines.nameAbove("Lena Schulz-Ingenieur", "Community Outreach", .german),
        HeadLines.nameAbove("Maria Rossi-Responsabile", "Community Outreach", .italian),
        HeadLines.nameAbove("Claire Martin-Directeur", "Community Outreach", .french),
        HeadLines.nameAbove("Lucía García-Gerente", "Community Outreach", .spanish),
    ], tails)
    func nameWithAWordOfATrade(head: HeadLines, tail: String) throws {
        let result = try importing(head.text(under: tail))
        #expect(result.cv.person.name?.value == head.name)
        #expect(result.cv.person.name?.check == .nameByPosition)
        #expect(result.cv.person.title?.value == head.title)
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    @Test("Two names, or a name over a title in a word of a trade, keep the first line as the name", arguments: [
        HeadLines.nameAbove("Rebecca Cook", "Anna Weber", .english),
        HeadLines.nameAbove("Line Cook", "Rebecca Cook", .english),
        HeadLines.nameAbove("Web Developer", "Senior Nurse", .english),
        HeadLines.nameAbove("Web Developer", "Nordlicht Media GmbH", .english),
        HeadLines.nameAbove("Web Developer", "Riverside Community College", .english),
    ], tails)
    func noNameUnderATitle(head: HeadLines, tail: String) throws {
        let result = try importing(head.text(under: tail))
        #expect(result.cv.person.name?.value == head.above)
        #expect(result.cv.person.name?.check == .nameByPosition)
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    /// A compound role ends as a surname may ("Vertriebsleiter", "Gotthelfer"), and "Junior" may be a given name.
    @Test("A title no list knows, or one a name could be, above the name is read as before, both checked", arguments: [
        HeadLines.titleAbove("Grace Hopper Fellow", "Anna Weber", .english),
        HeadLines.titleAbove("Full Stack", "Anna Weber", .english),
        HeadLines.titleAbove("Technischer Vertriebsleiter", "Lena Fischer", .german),
        HeadLines.titleAbove("Junior Nurse", "Anna Weber", .english),
        // "Art" is a given name, and "Director" a surname
        HeadLines.titleAbove("Art Director", "Anna Weber", .english),
    ], tails)
    func titleNoListKnows(head: HeadLines, tail: String) throws {
        let result = try importing(head.text(under: tail))
        #expect(result.cv.person.name?.value == head.above)
        #expect(result.cv.person.name?.check == .nameByPosition)
        #expect(result.cv.person.title?.value == head.below)
        #expect(result.cv.person.title?.check == .titleByPosition)
    }

    /// A name made only of words that a title holds too ("Junior" a given name, "Director" a surname) over a line
    /// that holds a word of a field ("Community", "Kundendienst", "Recursos"), which no name holds: the first line
    /// stays the name and the second the title (#769). Both stay to be checked, as when the two changed places.
    @Test("A name made only of title words over a line that is no name stays the name, both checked", arguments: [
        HeadLines.nameAbove("Junior Director", "Community Outreach", .english),
        HeadLines.nameAbove("Junior Sales-Director", "Community Outreach", .english),
        HeadLines.nameAbove("JUNIOR DIRECTOR", "Community Outreach", .english),
        HeadLines.nameAbove("JUNIOR DIRECTOR", "COMMUNITY OUTREACH", .english),
        HeadLines.nameAbove("Director Junior", "Community Outreach", .english),
        HeadLines.nameAbove("Junior Director", "Front-End Platform", .english),
        HeadLines.nameAbove("DIRECTOR JUNIOR", "COMMUNITY OUTREACH", .english),
        HeadLines.nameAbove("Junior Berater", "Technischer Kundendienst", .german),
        HeadLines.nameAbove("Berater Junior", "Vertrieb Innendienst", .german),
        HeadLines.nameAbove("Junior Responsabile", "Ufficio Acquisti", .italian),
        HeadLines.nameAbove("Direttore Junior", "Risorse Umane", .italian),
        HeadLines.nameAbove("Junior Gérant", "Ressources Humaines", .french),
        HeadLines.nameAbove("JUNIOR DIRECTEUR", "SERVICE ACHATS", .french),
        HeadLines.nameAbove("Júnior Gerente", "Recursos Humanos", .spanish),
        HeadLines.nameAbove("Gerente Junior", "Community Outreach", .spanish),
        HeadLines.nameAbove("Júnior Diretor", "Recursos Humanos", .portuguese),
        HeadLines.nameAbove("Diretor Júnior", "Equipe Vendas", .portuguese),
    ], tails)
    func nameOfTitleWordsOnly(head: HeadLines, tail: String) throws {
        let result = try importing(head.text(under: tail))
        let person = result.cv.person
        #expect(person.name?.value == head.name)
        #expect(person.name?.check == .nameByPosition)
        #expect(person.title?.value == head.title)
        #expect(person.title?.check == .titleByPosition)
        #expect(result.unplaced.isEmpty, "\(result.unplaced.map(\.text))")
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    /// Only a given name among the words of a title can make them a person's name: a title without one changes
    /// places with the line under it, whatever that line (#539, #769).
    @Test("A title with no given name over a line that is no name is the title, both checked", arguments: [
        HeadLines.titleAbove("Web Developer", "Community Outreach", .english),
        HeadLines.titleAbove("Senior Director", "Community Outreach", .english),
        HeadLines.titleAbove("SENIOR SOFTWARE ENGINEER", "COMMUNITY OUTREACH", .english),
        HeadLines.titleAbove("Senior Softwareentwickler", "Technischer Kundendienst", .german),
        HeadLines.titleAbove("Responsabile Comunicazione", "Ufficio Acquisti", .italian),
        HeadLines.titleAbove("Directeur Commercial", "Ressources Humaines", .french),
        HeadLines.titleAbove("Desarrolladora Web", "Recursos Humanos", .spanish),
        HeadLines.titleAbove("Gerente Sênior", "Equipe Vendas", .portuguese),
    ], tails)
    func titleWithNoGivenNameOverALineNoName(head: HeadLines, tail: String) throws {
        let result = try importing(head.text(under: tail))
        let person = result.cv.person
        #expect(person.title?.value == head.title)
        #expect(person.title?.check == .titleByPosition)
        #expect(person.name?.check == .nameByPosition)
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    /// A name made only of words of a title, drawn larger or as large as the line under it (#769).
    @Test("In a PDF, a name made only of title words over a line that is no name stays the name", arguments: [
        ("Junior Director", 18.0, "Community Outreach", 10.0), ("JUNIOR DIRECTOR", 10.0, "COMMUNITY OUTREACH", 10.0),
        ("Júnior Diretor", 18.0, "Recursos Humanos", 10.0),
    ])
    func nameOfTitleWordsInAPDF(name: String, nameSize: Double, below: String, belowSize: Double) async throws {
        var sketch = PageSketch()
        sketch.put(name, x: 50, y: 40, size: nameSize)
        sketch.put(below, x: 50, y: 66, size: belowSize)
        sketch.put("person@example.com", x: 50, y: 92)
        sketch.put("EXPERIENCE", x: 50, y: 146, size: 12, bold: true)
        sketch.put("2019 - 2021 Nurse, Northgate Hospital", x: 50, y: 166)
        let result = try await ImportCV(pdfReader: ScriptedPDFReader(layout: .pages([sketch.page])), limits: .standard)
            .importPDF(Data([1]))
        #expect(result.cv.person.name?.value == name)
        #expect(result.cv.person.name?.check == .nameByPosition)
        #expect(result.cv.person.title?.value == below)
        #expect(result.cv.person.title?.check == .titleByPosition)
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    @Test("A title over a name with more on one of the lines keeps its reading, and nothing is lost", arguments: [
        ("Web Developer, MBA\nAnna Weber", "Web Developer"), ("Web Developer\nAnna Weber, RN", "Web Developer"),
        ("Web Developer\nAnna Weber · Open to work", "Web Developer"),
    ])
    func moreOnTheLine(head: String, name: String) throws {
        let result = try importing(head + "\nperson@example.com\n\n" + HeadLines.Language.english.body)
        #expect(result.cv.person.name?.value == name)
        #expect(result.cv.person.name?.check == .nameByPosition)
        #expect(result.cv.person.title?.check == .titleByPosition)
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    @Test("A line above the name that names no role, or holds dates, is no title and stays visible", arguments: [
        ("Mason", ["Mason"]), ("Open to relocation", ["Open to relocation"]),
        ("Available for relocation", ["Available for relocation"]),
        ("Web Developer 2019 – 2023", ["Web Developer 2019", "2023"]),
        ("Web Developer since 2019", ["Web Developer since 2019"]),
    ])
    func noTitleAbove(line: String, shown: [String]) throws {
        let result = try importing(line + "\nAnna Weber\nperson@example.com\n\n" + HeadLines.Language.english.body)
        #expect(result.cv.person.name?.value == "Anna Weber")
        #expect(result.cv.person.title == nil)
        #expect(result.unplaced.map(\.text) == shown)
    }

    /// A surname on a line of its own may end in a compound role or be a role word: it is no title above the given
    /// names.
    @Test("A surname alone above the given names is no title and stays visible", arguments: [
        ("SCHNEIDER-KAUFMANN", "Anna Maria"), ("GOTTHELFER", "Anna Maria"), ("KOCH", "Anna Maria"),
        ("INGEGNERI", "Marco Antonio"), ("MÜLLER-DIRECTOR", "Anna Maria"), ("Müller-Director", "Anna Maria"),
        ("SCHULZ-INGENIEUR", "Lena Maria"),
    ], tails)
    func surnameAboveTheGivenNames(lines: (String, String), tail: String) throws {
        let (surname, givenNames) = lines
        let result = try importing("\(surname)\n\(givenNames)\(tail)\n\n" + HeadLines.Language.german.body)
        #expect(result.cv.person.name?.value == givenNames)
        #expect(result.cv.person.title == nil)
        #expect(result.unplaced.map(\.text) == [surname])
    }

    /// One part of the surname is a role word, the other is no word of a title.
    @Test("A hyphenated surname alone above a line no list knows is no title and stays visible", arguments: [
        ("Müller-Director", "Community Outreach"), ("MÜLLER-DIRECTOR", "COMMUNITY OUTREACH"),
    ], tails)
    func hyphenatedSurnameAboveALineNoListKnows(lines: (String, String), tail: String) throws {
        let (surname, below) = lines
        let result = try importing("\(surname)\n\(below)\(tail)\n\n" + HeadLines.Language.english.body)
        #expect(result.cv.person.title == nil)
        #expect(result.unplaced.map(\.text) == [surname])
    }

    @Test("A name with a title under it keeps that title; the role above it stays visible")
    func titleUnderTheName() throws {
        let head = "Electrician\nAnna Weber\nSolar Installer\nperson@example.com"
        let result = try importing(head + "\n\n" + HeadLines.Language.english.body)
        #expect(result.cv.person.name?.value == "Anna Weber")
        #expect(result.cv.person.title?.value == "Solar Installer")
        #expect(result.unplaced.map(\.text) == ["Electrician"])
    }

    /// A name above a larger name is no title: it stays visible as text not imported.
    @Test("In a PDF, a title above the name is the title, whichever of the two is drawn larger", arguments: [
        ("Senior Software Engineer", 10.0, "Anna Weber", 18.0, "Senior Software Engineer" as String?),
        ("SENIOR SOFTWARE ENGINEER", 18.0, "Anna Weber", 10.0, "SENIOR SOFTWARE ENGINEER"),
        ("Rebecca Cook", 10.0, "Anna Weber", 18.0, nil),
    ])
    func titleAboveInAPDF(
        above: String, aboveSize: Double, name: String, nameSize: Double, title: String?
    ) async throws {
        var sketch = PageSketch()
        sketch.put(above, x: 50, y: 40, size: aboveSize)
        sketch.put(name, x: 50, y: 66, size: nameSize)
        sketch.put("person@example.com", x: 50, y: 92)
        sketch.put("EXPERIENCE", x: 50, y: 146, size: 12, bold: true)
        sketch.put("2019 - 2021 Nurse, Northgate Hospital", x: 50, y: 166)
        let result = try await ImportCV(pdfReader: ScriptedPDFReader(layout: .pages([sketch.page])), limits: .standard)
            .importPDF(Data([1]))
        #expect(result.cv.person.name?.value == name)
        #expect(result.cv.person.title?.value == title)
        #expect(result.cv.person.title.map { $0.check == .titleByPosition } ?? true)
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    @Test("A sentence above the name that names a role is the summary it was, not the title")
    func sentenceAboveTheName() throws {
        let sentence = "Experienced web developer building accessible online shops for small family businesses "
            + "across Europe"
        let result = try importing(sentence + "\nAnna Weber\nperson@example.com\n\n" + HeadLines.Language.english.body)
        #expect(result.cv.person.name?.value == "Anna Weber")
        #expect(result.cv.person.summary?.value == sentence)
        #expect(result.cv.person.title == nil)
    }

    @Test("What the words of a line say of it as a title", arguments: [
        ("Web Developer", EntryVocabulary.TitleEvidence.ofATitleOnly), ("Software-Entwickler", .ofATitleOnly),
        ("IT-Projektleiterin", .ofATitleOnly), ("Ingegnera Civile", .ofATitleOnly), ("Registered Nurse", .ofATitleOnly),
        ("Truck Driver", .ofATitleOnly), ("Head of Sales", .ofATitleOnly),
        ("Kauffrau für Büromanagement", .ofATitleOnly), ("Chef de projet", .ofATitleOnly),
        ("Technischer Vertriebsleiter", .alsoOfAName), ("Anna Schneider-Kaufmann", .alsoOfAName),
        ("GOTTHELFER Anna", .alsoOfAName), ("Marco Ingegneri", .alsoOfAName), ("John Cook Senior", .alsoOfAName),
        ("Junior Carpinteiro", .alsoOfAName), ("Ana Sales Carpintero", .alsoOfAName), ("Head Of Sales", .alsoOfAName),
        ("Senior Nurse", .alsoOfAName), ("Anna Head Cook", .alsoOfAName), ("Anna Staff Cook", .alsoOfAName),
        ("Ana Principal Carpintero", .alsoOfAName), ("Anna Cloud Cook", .alsoOfAName),
        ("Tecnico Software", .ofATitleOnly),
        ("Senior Software Engineer", .ofATitleOnly), ("Project Manager", .ofATitleOnly),
        ("Elettricista", .ofATitleOnly), ("Ingegnere Edile", .ofATitleOnly), ("Full-Stack Developer", .ofATitleOnly),
        ("UX/UI Designer", .ofATitleOnly), ("Responsabile di Magazzino", .ofATitleOnly),
        ("Softwareentwickler", .ofATitleOnly),
        ("Anna Müller-Director", .alsoOfAName), ("ANNA MÜLLER-DIRECTOR", .alsoOfAName),
        ("Müller-Director Anna", .alsoOfAName), ("Müller-Director", .alsoOfAName), ("Anna Director", .alsoOfAName),
        ("Director Anna", .alsoOfAName), ("Senior Director", .ofATitleOnly),
        ("Anna von Koch", .none), ("Ana de la Koch", .none), ("Ana García y Carpintero", .none),
        ("Ana Silva e Carpinteiro", .none),
        ("Rebecca Cook", .none), ("Anna Hofmeister", .none), ("Paul Head", .none),
        ("Community Outreach", .none), ("KOCH", .none), ("Anna Koch geb. Meier", .none),
    ])
    func evidence(line: String, evidence: EntryVocabulary.TitleEvidence) {
        #expect(EntryVocabulary.titleEvidence(line) == evidence)
    }

    /// "Director" is a surname too, and any role word may be one or a part of one: beside a given name or another part
    /// that no list knows, it is a word of a title that a name may hold as well.
    @Test("A role word beside a word no list knows makes no line a title, in any order, case or compound")
    func roleWordBesideAWordNoListKnows() {
        for word in EntryVocabulary.titleOnlyWords.sorted() {
            let role = word.prefix(1).uppercased() + word.dropFirst()
            for line in [
                "Anna \(role)", "\(role) Anna", "Anna Müller-\(role)", "Müller-\(role) Anna",
                "ANNA MÜLLER-\(role.uppercased())", "Anna \(role)-Müller", "Müller-\(role)",
            ] {
                #expect(EntryVocabulary.titleEvidence(line) == .alsoOfAName, "\(line)")
            }
        }
    }

    @Test("Every word that alone makes a line a title is a role word as well")
    func titleWordsAreRoles() {
        let notRoles = EntryVocabulary.titleOnlyWords.filter { !EntryVocabulary.isRole($0) }
        #expect(notRoles.isEmpty, "\(notRoles.sorted())")
    }

    @Test("A name alone, with its contacts, is the name with no title")
    func nameAlone() throws {
        for tail in Self.tails {
            let person = try importing("Anna Weber" + tail + "\n\n" + HeadLines.Language.english.body).cv.person
            #expect(person.name?.value == "Anna Weber", "\(tail)")
            #expect(person.title == nil, "\(tail)")
        }
    }
}
