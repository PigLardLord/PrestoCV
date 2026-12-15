import Foundation
import Testing
@testable import PrestoCVImporting

/// A head of lines over the CV's body, in one of the six languages the import reads.
struct TownHead: Sendable, CustomTestStringConvertible {
    let lines: [String]
    let language: Language

    var testDescription: String { lines.joined(separator: " / ") }

    enum Language: Sendable {
        case english, german, italian, french, spanish, portuguese

        /// The first lines of the CV under its head.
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

    init(_ lines: String..., in language: Language = .english) {
        self.lines = lines
        self.language = language
    }

    /// The head with the contacts in one of the forms a head gives them, then the body.
    func text(contacts: [String]) -> String {
        (lines + contacts).joined(separator: "\n") + "\n\n" + language.body
    }

    /// The head as it stands, the contacts among its lines, then the body.
    var text: String { lines.joined(separator: "\n") + "\n\n" + language.body }
}

/// A town on a line of its own in the head of a pasted CV (#791). Under a job title of title words, the town is the
/// place, to be checked, and the name and the job title stay what they are. Alone under the name, a town no list knows
/// has the shape of a job title no list knows ("Koesfeld", "Florist"): the line stays the job title, and the person
/// checks it. The people and the small towns are invented.
@Suite("A town on its own line in the head")
struct TownInTheHeadTests {

    private func importing(_ text: String) throws -> ImportResult {
        try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText(text)
    }

    private func importing(pdf lines: [(text: String, size: Double)]) async throws -> ImportResult {
        var sketch = PageSketch()
        var y = 40.0
        for line in lines {
            sketch.put(line.text, x: 50, y: y, size: line.size, bold: line.size > 12)
            y += line.size > 12 ? 30 : 16
        }
        for (index, text) in TownHead.Language.english.body.split(separator: "\n").enumerated() {
            let isHeading = index == 0
            sketch.put(String(text), x: 50, y: y + 14 + Double(index) * 16, size: isHeading ? 12 : 10, bold: isHeading)
        }
        return try await ImportCV(pdfReader: ScriptedPDFReader(layout: .pages([sketch.page])), limits: .standard)
            .importPDF(Data([1]))
    }

    /// The forms of the contacts under the head: an e-mail, an e-mail and a phone, both on one line, a phone first.
    private static let contacts = [
        ["person@example.com"], ["person@example.com", "+44 7700 900123"], ["person@example.com | +44 7700 900123"],
        ["+44 7700 900123", "person@example.com"],
    ]

    // MARK: The town under a job title of title words

    /// The name, a job title made only of a title's words, and a town no list knows or a town that is also a word.
    @Test("A town under a job title of title words is the place, checked, and the name and the job title stay",
          arguments: [
        TownHead("Anna Weber", "Registered Nurse", "Wexby"),
        TownHead("Anna Weber", "Web Developer", "Reading"),
        TownHead("ANNA WEBER", "REGISTERED NURSE", "WEXBY"),
        TownHead("Mary Jane Holt", "Senior Software Engineer", "Ashcombe"),
        TownHead("Rebecca Baker", "Registered Nurse", "Wexby"),
        TownHead("Tom Cook Senior", "Registered Nurse", "Wexby"),
        TownHead("Lena Fischer", "Teamleiter Vertrieb", "Koesfeld", in: .german),
        TownHead("Jonas Schneider-Kaufmann", "Teamleiter Vertrieb", "Koesfeld", in: .german),
        TownHead("Jonas Becker", "Teamleiter Vertrieb", "Essen", in: .german),
        TownHead("Maria Rossi", "Responsabile Vendite", "Valdorno", in: .italian),
        TownHead("Luca Bianchi", "Addetta Vendite", "Como", in: .italian),
        TownHead("Marco Ferrari", "Responsabile Vendite", "Valdorno", in: .italian),
        TownHead("Claire Martin", "Directeur Commercial", "Montbrise", in: .french),
        TownHead("Julien Moreau", "Directeur Commercial", "Tours", in: .french),
        TownHead("Claire Boulanger", "Directeur Commercial", "Montbrise", in: .french),
        TownHead("Lucía Pérez", "Auxiliar Administrativo", "Valdeloma", in: .spanish),
        TownHead("Carlos Ruiz", "Desarrolladora Web", "León", in: .spanish),
        TownHead("Ana Sales Carpintero", "Auxiliar Administrativo", "Valdeloma", in: .spanish),
        TownHead("João Silva", "Assistente Administrativa", "Alvorinha", in: .portuguese),
        TownHead("Ana Costa", "Engenheiro Civil", "Guarda", in: .portuguese),
        TownHead("João Ferreira", "Assistente Administrativa", "Alvorinha", in: .portuguese),
    ], contacts)
    func townUnderATitle(head: TownHead, contacts: [String]) throws {
        let result = try importing(head.text(contacts: contacts))
        let person = result.cv.person
        #expect(person.name?.value == head.lines[0])
        #expect(person.title?.value == head.lines[1])
        #expect(person.location?.value == head.lines[2])
        #expect(person.location?.check == .locationByPosition)
        // The reading before took the title for the name: the name and the title stay to be checked
        #expect(person.name?.check == .nameByPosition)
        #expect(person.title?.check == .titleByPosition)
        #expect(result.unplaced.isEmpty, "\(result.unplaced.map(\.text))")
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    /// Under a name with its job title above it, a town no list knows and a second job title no list knows have the
    /// same shape ("Electrician / Anna Weber / Solar Installer"): the line is the job title, and the person checks it.
    @Test("A town under the name, with a job title of title words above the name, is the job title, to be checked",
          arguments: [
        TownHead("Registered Nurse", "Anna Weber", "Wexby", "person@example.com"),
        TownHead("Registered Nurse", "Anna Weber", "Florist", "person@example.com"),
        TownHead("Web Developer", "Rebecca Lane", "Reading", "person@example.com | +44 7700 900123"),
        TownHead("Teamleiter Vertrieb", "Lena Fischer", "Koesfeld", "person@example.de", in: .german),
        TownHead("Responsabile Vendite", "Maria Rossi", "Valdorno", "person@example.it", in: .italian),
        TownHead("Directeur Commercial", "Claire Martin", "Montbrise", "person@example.fr", in: .french),
        TownHead("Auxiliar Administrativo", "Lucía Pérez", "Valdeloma", "person@example.es", in: .spanish),
        TownHead("Assistente Administrativa", "João Silva", "Alvorinha", "person@example.pt", in: .portuguese),
        TownHead("Web Developer", "Tom Carpenter", "Wexby", "person@example.com"),
        TownHead("Teamleiter Vertrieb", "Lena Müller", "Koesfeld", "person@example.de", in: .german),
        TownHead("Directeur Commercial", "Claire Boulanger", "Montbrise", "person@example.fr", in: .french),
        TownHead("Auxiliar Administrativo", "Lucía Herrero", "Valdeloma", "person@example.es", in: .spanish),
    ])
    func townUnderANameUnderItsTitle(head: TownHead) throws {
        let result = try importing(head.text)
        let person = result.cv.person
        #expect(person.name?.value == head.lines[1])
        #expect(person.title?.value == head.lines[2])
        #expect(person.title?.check == .titleByPosition)
        #expect(person.location == nil)
        #expect(result.unplaced.map(\.text) == [head.lines[0]])
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    /// A name may hold the words of a job title ("Anna Head Cook", "Ana Sales Carpintero", "Schneider-Kaufmann"): under
    /// a job title, or under a town in the shape of a name, it is no job title under a name, and the line under it
    /// stays the job title, to be checked, as the reading before read it.
    @Test("A name that holds words of a job title, under a job title or a town, stays the name", arguments: [
        TownHead("Registered Nurse", "Anna Head Cook", "Florist", "person@example.com"),
        TownHead("Senior Nurse", "Anna Head Cook", "Wexby", "person@example.com"),
        TownHead("Registered Nurse", "Tom Cook Senior", "Ashcombe", "person@example.com", "+44 7700 900123"),
        TownHead("Little Wexby", "Tom Cook Senior", "Welder", "person@example.com | +44 7700 900123"),
        TownHead("Teamleiter Vertrieb", "Jonas Schneider-Kaufmann", "Koesfeld", "person@example.de", in: .german),
        TownHead("Bad Koesfeld", "Eva Bergleiter", "Floristin", "+49 30 1234567", "person@example.de", in: .german),
        TownHead("Responsabile Vendite", "Sara Ingegneri", "Valdorno", "person@example.it", in: .italian),
        TownHead("San Valdorno", "Sara Ingegneri", "Fiorista", "person@example.it", in: .italian),
        TownHead("Auxiliar Administrativo", "Ana Sales Carpintero", "Valdeloma", "person@example.es", in: .spanish),
        TownHead(
            "Assistente Administrativa", "João Junior Carpinteiro", "Vilarelho", "person@example.pt", in: .portuguese
        ),
    ])
    func nameWithTitleWordsUnderATitleOrATown(head: TownHead) throws {
        let result = try importing(head.text)
        let person = result.cv.person
        #expect(person.name?.value == head.lines[1])
        #expect(person.name?.check == .nameByPosition)
        #expect(person.title?.value == head.lines[2])
        #expect(person.title?.check == .titleByPosition)
        #expect(person.location == nil)
        #expect(result.unplaced.map(\.text) == [head.lines[0]])
    }

    /// A job title whose words a name may hold ("Head Cook", "Staatlich Geprüfter Techniker") has the shape of such a
    /// name ("Little Wexby / Tom Cook Senior / Welder"): no rule tells the two heads apart, so the town under it is no
    /// place, and every line stays shown, the name and the job title to be checked.
    @Test("A town under a job title whose words a name may hold is no place, and the name and the title are checked",
          arguments: [
        TownHead("Anna Weber", "Head Cook", "Wexby", "person@example.com"),
        TownHead("Jonas Becker", "Staatlich Geprüfter Techniker", "Koesfeld", "person@example.de", in: .german),
    ])
    func townUnderATitleANameMayHold(head: TownHead) throws {
        let result = try importing(head.text)
        let person = result.cv.person
        #expect(person.name?.check == .nameByPosition)
        #expect(person.title?.check == .titleByPosition)
        #expect(person.location == nil)
        let shown = [person.name?.value, person.title?.value].compactMap(\.self) + result.unplaced.map(\.text)
        #expect(Set(shown) == Set(head.lines.prefix(3)), "\(shown)")
    }

    /// The town is the place only under a job title right under the name, in its section. With no line in the shape of
    /// a name right above the job title ("Weber, Anna"), or with a heading between them, the reading stays as before:
    /// the town is the job title, to be checked, and every line stays shown.
    @Test("With no name right above the job title in its section, the town under it stays the job title, to be checked",
          arguments: [
        TownHead("Weber, Anna", "Registered Nurse", "Wexby", "person@example.com"),
        TownHead("Anna Weber", "Personal details", "Registered Nurse", "Koesfeld", "person@example.com"),
    ])
    func townUnderATitleWithNoNameRightAbove(head: TownHead) throws {
        let result = try importing(head.text)
        let person = result.cv.person
        let town = head.lines[head.lines.count - 2]
        #expect(person.title?.value == town)
        #expect(person.title?.check == .titleByPosition)
        #expect(person.location == nil)
        #expect(person.name?.check == .nameByPosition)
        let shown = [person.name?.value, person.title?.value].compactMap(\.self) + result.unplaced.map(\.text)
        #expect(Set(head.lines.dropLast()).isSubset(of: shown), "\(shown)")
    }

    @Test("A town after the contacts, under a job title of title words, is the place", arguments: [
        TownHead("Anna Weber", "Registered Nurse", "person@example.com", "Wexby"),
        TownHead("Lena Fischer", "Teamleiter Vertrieb", "person@example.de", "+49 30 1234567", "Koesfeld", in: .german),
        TownHead("Maria Rossi", "Responsabile Vendite", "person@example.it", "Valdorno", in: .italian),
    ])
    func townAfterTheContacts(head: TownHead) throws {
        let result = try importing(head.text)
        let person = result.cv.person
        #expect(person.name?.value == head.lines[0])
        #expect(person.title?.value == head.lines[1])
        #expect(person.location?.value == head.lines.last)
        #expect(person.location?.check == .locationByPosition)
        #expect(result.unplaced.isEmpty, "\(result.unplaced.map(\.text))")
    }

    // MARK: A line that may be a town or a job title

    /// A short line of capitalised words right above or under the contacts: a town no list knows, a town that is also a
    /// word, and job titles no list knows, which no rule tells apart.
    @Test("A line alone under the name, next to the contacts, is the job title, to be checked", arguments: [
        TownHead("Lena Fischer", "Koesfeld", "person@example.de", in: .german),
        TownHead("Anna Weber", "Wexby", "person@example.com", "+44 7700 900123"),
        TownHead("Anna Weber", "Reading", "person@example.com | +44 7700 900123"),
        TownHead("Anna Weber", "Florist", "person@example.com"),
        TownHead("Lena Fischer", "Floristin", "+49 30 1234567", "person@example.de", in: .german),
        TownHead("Maria Rossi", "Fiorista", "person@example.it", in: .italian),
        TownHead("Claire Martin", "Fleuriste", "person@example.fr", in: .french),
        TownHead("Lucía Pérez", "Florista", "person@example.es", in: .spanish),
        TownHead("João Silva", "Soldador", "person@example.pt", in: .portuguese),
        TownHead("Anna Weber", "person@example.com", "Wexby"),
    ])
    func townOrTitleUnderTheName(head: TownHead) throws {
        let result = try importing(head.text)
        let person = result.cv.person
        let line = head.lines[1].contains("@") ? head.lines[2] : head.lines[1]
        #expect(person.name?.value == head.lines[0])
        #expect(person.title?.value == line)
        #expect(person.title?.check == .titleByPosition)
        #expect(person.location == nil)
        #expect(result.unplaced.isEmpty, "\(result.unplaced.map(\.text))")
    }

    /// A town no list knows over a role, or over a line that only its place next to the contacts makes the place, has
    /// the shape of a job title no list knows over a town ("Florist / Wexby").
    /// The line under it stays where it was read: a role is shown as text not imported, and a line next to the contacts
    /// is the place, to be checked.
    @Test("A line in the shape of a town over a role or over the head's place is the job title, to be checked",
          arguments: [
        (TownHead("Anna Weber", "Wexby", "Barista", "person@example.com"), String?.none),
        (TownHead("Anna Weber", "Wexby", "Registered Nurse", "person@example.com"), nil),
        (TownHead("Lena Fischer", "Koesfeld", "Elektriker", "person@example.de", in: .german), nil),
        (TownHead("Anna Weber", "Wexby", "Florist", "person@example.com"), "Florist"),
        (TownHead("Anna Weber", "Florist", "Wexby", "person@example.com"), "Wexby"),
        (TownHead("Maria Rossi", "Fiorista", "Valdorno", "person@example.it", in: .italian), "Valdorno"),
    ])
    func townShapeOverARoleOrAPlace(head: TownHead, place: String?) throws {
        let result = try importing(head.text)
        let person = result.cv.person
        #expect(person.name?.value == head.lines[0])
        #expect(person.title?.value == head.lines[1])
        #expect(person.title?.check == .titleByPosition)
        #expect(person.location?.value == place)
        #expect(person.location?.check == (place == nil ? nil : .locationByPosition))
        #expect(result.unplaced.map(\.text) == (place == nil ? [head.lines[2]] : []))
    }

    @Test("In a PDF a town alone under a name drawn the largest is the job title, to be checked")
    func townUnderALargestName() async throws {
        let result = try await importing(pdf: [("Lena Fischer", 20), ("Koesfeld", 10), ("person@example.de", 10)])
        #expect(result.cv.person.name?.value == "Lena Fischer")
        #expect(result.cv.person.title?.value == "Koesfeld")
        #expect(result.cv.person.title?.check == .titleByPosition)
    }

    @Test("In a PDF a town under a name drawn the largest, with a job title above it, is the job title, to be checked")
    func townUnderALargestNameUnderItsTitle() async throws {
        let result = try await importing(pdf: [
            ("Registered Nurse", 10), ("Anna Weber", 20), ("Wexby", 10), ("person@example.com", 10),
        ])
        let person = result.cv.person
        #expect(person.name?.value == "Anna Weber")
        #expect(person.title?.value == "Wexby")
        #expect(person.title?.check == .titleByPosition)
        #expect(person.location == nil)
        #expect(result.unplaced.map(\.text) == ["Registered Nurse"])
    }

    /// The job title drawn larger than the name gave the title the evidence of the name, with the town under it.
    @Test("In a PDF with the job title drawn larger than the name, a town under it is the place, and the name stays",
          arguments: [10.0, 14.0])
    func townUnderATitleDrawnLargerThanTheName(nameSize: Double) async throws {
        let result = try await importing(pdf: [
            ("Anna Weber", nameSize), ("Registered Nurse", 20), ("Wexby", 10), ("person@example.com", 10),
        ])
        let person = result.cv.person
        #expect(person.name?.value == "Anna Weber")
        #expect(person.name?.check == .nameByPosition)
        #expect(person.title?.value == "Registered Nurse")
        #expect(person.title?.check == .titleByPosition)
        #expect(person.location?.value == "Wexby")
        #expect(person.location?.check == .locationByPosition)
        #expect(result.unplaced.isEmpty, "\(result.unplaced.map(\.text))")
    }

    // MARK: Guards: what stays as it was (green before and after the change)

    @Test("A job title a list knows, alone under the name and next to the contacts, stays the job title with no check",
          arguments: [
        TownHead("Anna Weber", "Barista", "person@example.com"),
        TownHead("Anna Weber", "Developer", "person@example.com | +44 7700 900123"),
        TownHead("Lena Fischer", "Elektriker", "person@example.de", in: .german),
        TownHead("Maria Rossi", "Elettricista", "person@example.it", in: .italian),
        TownHead("Claire Martin", "Serveuse", "person@example.fr", in: .french),
        TownHead("Lucía Pérez", "Camarero", "person@example.es", in: .spanish),
        TownHead("João Silva", "Rececionista", "person@example.pt", in: .portuguese),
    ])
    func knownTitleNextToTheContacts(head: TownHead) throws {
        let result = try importing(head.text)
        let person = result.cv.person
        #expect(person.name?.value == head.lines[0])
        #expect(person.name?.check == nil)
        #expect(person.title?.value == head.lines[1])
        #expect(person.title?.check == nil)
        #expect(person.location == nil)
    }

    /// The place under a job title a list knows, or in two words, a city a list knows or a street, and the checks of
    /// the job title: a two-word job title could have been the name, a word no list knows over a city or a street is
    /// no town.
    @Test("A town under a job title a list knows, a town in two words, a known city and a street stay as read",
          arguments: [
        (TownHead("Anna Weber", "Barista", "Wexby", "person@example.com"), nil, CheckReason?.some(.locationByPosition)),
        (TownHead("Maria Rossi", "Elettricista", "Valdorno", "person@example.it", in: .italian), nil,
         .locationByPosition),
        (TownHead("Anna Weber", "Registered Nurse", "Little Wexby", "person@example.com"), .titleByPosition,
         .locationByPosition),
        (TownHead("Anna Weber", "Registered Nurse", "Manchester", "person@example.com"), .titleByPosition, nil),
        (TownHead("Lena Fischer", "Teamleiter Vertrieb", "Erfurt", "person@example.de", in: .german),
         .titleByPosition, nil),
        (TownHead("Anna Weber", "Florist", "Manchester", "person@example.com"), nil, nil),
        (TownHead("Anna Weber", "Florist", "12 High Street", "person@example.com"), nil, nil),
        (TownHead("Anna Weber", "Community outreach", "Wexby", "person@example.com"), nil, .locationByPosition),
        (TownHead("Anna Weber", "Senior software engineer", "Wexby", "person@example.com"), nil, .locationByPosition),
    ] as [(TownHead, CheckReason?, CheckReason?)])
    func placesReadBefore(head: TownHead, titleCheck: CheckReason?, placeCheck: CheckReason?) throws {
        let result = try importing(head.text)
        let person = result.cv.person
        #expect(person.name?.value == head.lines[0])
        #expect(person.title?.value == head.lines[1])
        #expect(person.title?.check == titleCheck)
        #expect(person.location?.value == head.lines[2])
        #expect(person.location?.check == placeCheck)
    }

    /// A town after a heading under the job title belongs to the heading's section: it tells nothing of the job title
    /// over the heading, which stays as it was read, with no check.
    @Test("A job title over a heading takes no check from a town in the heading's section", arguments: [
        TownHead("Anna Weber", "Florist", "Personal details", "Wexby", "person@example.com"),
        TownHead("Lena Fischer", "Floristin", "Kontakt", "person@example.de", "Koesfeld", in: .german),
    ])
    func titleOverAHeadingWithATownUnderIt(head: TownHead) throws {
        let result = try importing(head.text)
        let person = result.cv.person
        let town = head.lines.last { !$0.contains("@") }
        #expect(person.name?.value == head.lines[0])
        #expect(person.title?.value == head.lines[1])
        #expect(person.title?.check == nil)
        #expect(person.location?.value == town)
        #expect(person.location?.check == .locationByPosition)
    }

    /// A job title above a name next to the contacts: the name is no town, though it has the shape of one.
    @Test("A name under its job title and next to the contacts stays the name", arguments: [
        TownHead("Registered Nurse", "Rebecca Lane", "person@example.com"),
        TownHead("Teamleiter Vertrieb", "Jonas Becker", "person@example.de", in: .german),
        TownHead("Senior Software Engineer", "Mary Jane Holt", "+44 7700 900123", "person@example.com"),
    ])
    func nameUnderItsTitleNextToTheContacts(head: TownHead) throws {
        let result = try importing(head.text)
        let person = result.cv.person
        #expect(person.name?.value == head.lines[1])
        #expect(person.title?.value == head.lines[0])
        #expect(person.location == nil)
    }

    @Test("""
        In a PDF a town under a job title of title words, under the name drawn the largest, is the place, and the name \
        keeps the check it had
        """)
    func townUnderATitleUnderALargestName() async throws {
        let result = try await importing(pdf: [
            ("Anna Weber", 20), ("Registered Nurse", 10), ("Wexby", 10), ("person@example.com", 10),
        ])
        let person = result.cv.person
        #expect(person.name?.value == "Anna Weber")
        #expect(person.name?.check == .nameByPosition)
        #expect(person.title?.value == "Registered Nurse")
        #expect(person.title?.check == .titleByPosition)
        #expect(person.location?.value == "Wexby")
        #expect(person.location?.check == .locationByPosition)
    }
}
