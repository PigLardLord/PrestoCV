import Foundation
import Testing
@testable import PrestoCVImporting

/// The text of a one-column PDF, pasted, keeps the PDF's wraps as line breaks (#788). In a list of skills, interests or
/// certifications, a line that ends with a connector of its heading's language ("and", "für", "pour", "per", "para",
/// "em") cannot end an item: the item goes on in the next line, which joins it. A whole item that ends with a word
/// spelt like a connector, a line after a gap or with a marker of its own, every other section and a PDF read as
/// before. Every value here is invented.
@Suite("A list line wrapped after a connector word")
struct WrappedListLineTests {

    // MARK: The lists

    /// The kind of list a heading opens, and an ordinary item of it that follows the wrapped one.
    enum Kind: Sendable {
        case skills, interests, certifications

        var ordinary: String {
            switch self {
            case .skills: "Microsoft Excel"
            case .interests: "Yoga"
            case .certifications: "PRINCE2 Foundation"
            }
        }

        func values(of result: ImportResult) -> [String] {
            switch self {
            case .skills: result.cv.skills.map(\.value)
            case .interests: result.cv.interests.map(\.value)
            case .certifications: result.cv.certifications.map(\.name.value)
            }
        }
    }

    /// An item of a list wrapped after a connector: the line that ends with it and the line that goes on.
    struct Wrap: Sendable, CustomTestStringConvertible {
        let heading: String
        let kind: Kind
        let line: String
        let next: String
        var testDescription: String { "\(heading): \(line) / \(next)" }
    }

    /// Every connector of every language, in a list under a heading of that language.
    static let wraps = [
        Wrap(heading: "Skills", kind: .skills, line: "Experience with multimeters and", next: "Diagnostic Equipment"),
        Wrap(heading: "Skills", kind: .skills, line: "Experience with", next: "Diagnostic Equipment"),
        Wrap(heading: "Skills", kind: .skills, line: "Knowledge of", next: "Health and Safety Regulations"),
        Wrap(heading: "Interests", kind: .interests, line: "Cooking for", next: "Friends and Family"),
        Wrap(heading: "Certifications", kind: .certifications, line: "Diploma in Food Safety &", next: "Hygiene"),
        Wrap(heading: "Interests", kind: .interests, line: "Painting with acrylics &", next: "Watercolours"),
        Wrap(heading: "Certifications", kind: .certifications, line: "Certificate in Health and Safety for", next: "Managers"),
        Wrap(heading: "Kenntnisse", kind: .skills, line: "Erfahrung mit Multimetern und", next: "Analysegeräten"),
        Wrap(heading: "Kenntnisse", kind: .skills, line: "Wartung von", next: "Hydraulikanlagen"),
        Wrap(heading: "Interessen", kind: .interests, line: "Kochen für", next: "Freunde und Familie"),
        Wrap(heading: "Kenntnisse", kind: .skills, line: "Diagnose von Motoren &", next: "Getrieben"),
        Wrap(heading: "Kenntnisse", kind: .skills, line: "Wartung von Kfz-Elektrik und", next: "Elektronik"),
        Wrap(heading: "Compétences", kind: .skills, line: "Suivi de croissance et", next: "Vaccination"),
        Wrap(heading: "Compétences", kind: .skills, line: "Communication avec", next: "Les familles"),
        Wrap(heading: "Compétences", kind: .skills, line: "Suivi de", next: "Croissance"),
        Wrap(heading: "Centres d'intérêt", kind: .interests, line: "Cuisine pour", next: "Les amis"),
        Wrap(heading: "Compétences", kind: .skills, line: "Formation en", next: "Premiers secours"),
        Wrap(heading: "Compétences", kind: .skills, line: "Formation aux gestes d'urgence pour", next: "Nourrissons"),
        Wrap(heading: "Compétences", kind: .skills, line: "Recherche en biologie &", next: "Chimie"),
        Wrap(heading: "Competenze", kind: .skills, line: "Analisi dei guasti ed", next: "Interventi rapidi"),
        Wrap(heading: "Competenze", kind: .skills, line: "Lettura di", next: "Schemi elettrici"),
        Wrap(heading: "Certificazioni", kind: .certifications, line: "Corso per", next: "Addetti antincendio"),
        Wrap(heading: "Certificazioni", kind: .certifications, line: "Corso sull’uso dell’estintore per", next: "Addetti"),
        Wrap(heading: "Competenze", kind: .skills, line: "Ricerca in campo medico &", next: "Sviluppo"),
        Wrap(heading: "Habilidades", kind: .skills, line: "Gestión de", next: "Grupos de alumnos"),
        Wrap(heading: "Intereses", kind: .interests, line: "Cocina para", next: "Amigos y familia"),
        Wrap(heading: "Habilidades", kind: .skills, line: "Formación en", next: "Seguridad en el laboratorio"),
        Wrap(heading: "Habilidades", kind: .skills, line: "Investigación en química &", next: "Desarrollo"),
        Wrap(heading: "Intereses", kind: .interests, line: "Lectura de", next: "Novela histórica"),
        Wrap(heading: "Intereses", kind: .interests, line: "Cine de autor &", next: "Teatro"),
        Wrap(heading: "Competências", kind: .skills, line: "Cuidados de", next: "Feridas crónicas"),
        Wrap(heading: "Interesses", kind: .interests, line: "Cozinhar para", next: "Amigos e família"),
        Wrap(heading: "Competências", kind: .skills, line: "Acompanhamento de doentes em", next: "Casa"),
        Wrap(heading: "Competências", kind: .skills, line: "Pesquisa em química &", next: "Desenvolvimento"),
        Wrap(heading: "Interesses", kind: .interests, line: "Leitura de", next: "Romances históricos"),
        Wrap(heading: "Interesses", kind: .interests, line: "Fotografia de natureza &", next: "Vídeo"),
    ]

    /// How the person wrote the list: as above, every word with a capital, or all in capitals.
    enum Casing: String, CaseIterable, Sendable {
        case asWritten, title, capitals

        func apply(_ line: String) -> String {
            switch self {
            case .asWritten: line
            case .title: line.split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
            case .capitals: line.uppercased()
            }
        }
    }

    private func imported(_ list: String) throws -> ImportResult {
        try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard)
            .importText("Anna Weber\nanna.weber@example.com\n\n" + list)
    }

    /// The list of a wrap, with or without markers, in a casing.
    private func list(_ wrap: Wrap, casing: Casing, marker: String) -> String {
        let lines = [marker + casing.apply(wrap.line), casing.apply(wrap.next), marker + casing.apply(wrap.kind.ordinary)]
        return wrap.heading + "\n" + lines.joined(separator: "\n") + "\n"
    }

    // MARK: Joined

    @Test("A list line that ends with a connector of its language goes on in the next line", arguments: wraps)
    func joined(wrap: Wrap) throws {
        for marker in ["", "- "] {
            for casing in [Casing.asWritten, .title] where !(casing == .title && wrap.line.hasSuffix(" di")) {
                let result = try imported(list(wrap, casing: casing, marker: marker))
                let item = casing.apply(wrap.line + " " + wrap.next)
                #expect(wrap.kind.values(of: result) == [item, casing.apply(wrap.kind.ordinary)], "\(casing) \(marker)")
            }
        }
    }

    @Test("In a list all in capitals a word is no evidence and the lines stay apart; an ampersand has no case", arguments: wraps)
    func capitals(wrap: Wrap) throws {
        // "AND" and "DE" in capitals are names and codes as often ("BITWISE AND", "TRADUCTION FR > DE")
        let result = try imported(list(wrap, casing: .capitals, marker: "- "))
        let (line, next) = (wrap.line.uppercased(), wrap.next.uppercased())
        if wrap.line.hasSuffix("&") {
            #expect(wrap.kind.values(of: result) == [line + " " + next, wrap.kind.ordinary.uppercased()])
        } else {
            #expect(wrap.kind.values(of: result).contains(line))
            #expect(!wrap.kind.values(of: result).contains { $0.hasPrefix(line + " ") })
        }
    }

    @Test("A line wrapped twice goes on in both lines that follow it")
    func wrappedTwice() throws {
        let result = try imported("Skills\nPlanning of\nMaintenance for\nProduction Lines\nMicrosoft Excel\n")
        #expect(result.cv.skills.map(\.value) == ["Planning of Maintenance for Production Lines", "Microsoft Excel"])
    }

    @Test("A consent wrapped after a connector is left out whole, its last line too")
    func consent() throws {
        let result = try imported("""
            Interessen
            Schach
            Ich willige in die Verarbeitung meiner personenbezogenen Daten für
            Bewerbungszwecke ein

            """)
        #expect(result.cv.interests.map(\.value) == ["Schach"])
        #expect(result.leftOut.map(\.text).contains(
            "Ich willige in die Verarbeitung meiner personenbezogenen Daten für Bewerbungszwecke ein"
        ))
    }

    @Test("A text with a joined line keeps what the noise and the lines' markup leave out elsewhere")
    func leftOutElsewhere() throws {
        let result = try imported("Interests\nCooking for\nFriends and Family\n\n---\n\nPage 2 of 3\n")
        #expect(result.cv.interests.map(\.value) == ["Cooking for Friends and Family"])
        #expect(result.leftOut.map(\.reason) == [.markup, .pageNumber])
    }

    // MARK: Apart, as before

    /// A whole item whose last word is spelt like a connector, here or in another language.
    struct Whole: Sendable, CustomTestStringConvertible {
        let heading: String
        let kind: Kind
        let item: String
        var testDescription: String { "\(heading): \(item)" }
    }

    static let wholeItems = [
        Whole(heading: "Skills", kind: .skills, item: "Log in"),
        Whole(heading: "Skills", kind: .skills, item: "Check in"),
        Whole(heading: "Interests", kind: .interests, item: "Linked In"),
        Whole(heading: "Skills", kind: .skills, item: "Hands on"),
        Whole(heading: "Interests", kind: .interests, item: "Tae kwon do"),
        Whole(heading: "Skills", kind: .skills, item: "Open sans"),
        Whole(heading: "Skills", kind: .skills, item: "Arduino Uno"),
        Whole(heading: "Interests", kind: .interests, item: "Vitamin E"),
        Whole(heading: "Skills", kind: .skills, item: "Tool and die"),
        Whole(heading: "Skills", kind: .skills, item: "Special ed"),
        // "em" ends an item in Portuguese only: under "Skills" it is the CSS unit
        Whole(heading: "Skills", kind: .skills, item: "Font sizing in rem and em"),
        Whole(heading: "Skills", kind: .skills, item: "Microsoft COM"),
        Whole(heading: "Interests", kind: .interests, item: "Comic Con"),
        Whole(heading: "Skills", kind: .skills, item: "Logic gates NOT, OR, AND"),
        Whole(heading: "Interessen", kind: .interests, item: "Bildung für alle"),
        Whole(heading: "Interessen", kind: .interests, item: "Im Chor singe ich mit"),
        Whole(heading: "Kenntnisse", kind: .skills, item: "Gästebetreuung beim Check in"),
        Whole(heading: "Interessi", kind: .interests, item: "Comic con"),
        Whole(heading: "Interessi", kind: .interests, item: "Lady Di"),
        Whole(heading: "Interessi", kind: .interests, item: "Vitamina e"),
        Whole(heading: "Competenze", kind: .skills, item: "Accoglienza e check in"),
        Whole(heading: "Intereses", kind: .interests, item: "Comic con"),
        Whole(heading: "Habilidades", kind: .skills, item: "Corte de pelo"),
        Whole(heading: "Intereses", kind: .interests, item: "Generación Y"),
        Whole(heading: "Habilidades", kind: .skills, item: "TRADUCCIÓN ALEMÁN > EN"),
        Whole(heading: "Compétences", kind: .skills, item: "Comic sans"),
        Whole(heading: "Compétences", kind: .skills, item: "TRADUCTION ANGLAIS > DE"),
        Whole(heading: "Competências", kind: .skills, item: "Curso de marketing para empresas ponto com"),
        Whole(heading: "Interesses", kind: .interests, item: "Vitamina e"),
        // The name of an operator: a conjunction after fewer than three words is one as often
        Whole(heading: "Skills", kind: .skills, item: "bitwise and"),
        Whole(heading: "Skills", kind: .skills, item: "Boolean and"),
        Whole(heading: "Skills", kind: .skills, item: "Logical And"),
        Whole(heading: "Skills", kind: .skills, item: "C bitwise and"),
        Whole(heading: "Kenntnisse", kind: .skills, item: "Logisches Und"),
        // A language pair or code before the connector: a word of three letters or more never ends such a line
        Whole(heading: "Compétences", kind: .skills, item: "Traduction fr en"),
        Whole(heading: "Compétences", kind: .skills, item: "Langues de travail : fr, en"),
        Whole(heading: "Habilidades", kind: .skills, item: "Interpretación es ↔ en"),
        Whole(heading: "Habilidades", kind: .skills, item: "Traducción inglés > de"),
        Whole(heading: "Competências", kind: .skills, item: "Tradução pt de"),
    ]

    @Test("A whole item that ends with a word spelt like a connector stays apart from the next", arguments: wholeItems)
    func wholeItem(whole: Whole) throws {
        let next = whole.kind.ordinary
        for marker in ["", "- "] {
            let result = try imported("\(whole.heading)\n\(marker)\(whole.item)\n\(next)\n")
            let values = whole.kind.values(of: result)
            #expect(values.last == next, "\(marker)")
            #expect(!values.contains { $0.hasSuffix(" " + next) }, "\(marker)")
        }
    }

    @Test("An operator's name in capitals and a language pair stay apart from the next item")
    func operatorAndLanguagePair() throws {
        let operatorName = try imported("Skills\nBITWISE AND\nPython\n")
        #expect(operatorName.cv.skills.map(\.value) == ["BITWISE AND", "Python"])
        let pair = try imported("Compétences\nTraduction fr > en\nMicrosoft Excel\n")
        #expect(pair.cv.skills.map(\.value) == ["Traduction fr > en", "Microsoft Excel"])
    }

    @Test("An English line that holds a clause may end with its preposition", arguments: [
        "Tools I work with", "Software I'm familiar with", "Causes we stand for", "Clubs we're part of",
        "Tools you work with", "Everything they stand for", "Recipes to die for", "Causes worth fighting for",
        "The Stuff Heroes Are Made Of", "The Cause That Women Fought For", "Something One Could Die For",
    ])
    func clause(line: String) throws {
        let result = try imported("Skills\n\(line)\nMicrosoft Excel\n")
        #expect(result.cv.skills.map(\.value) == [line, "Microsoft Excel"])
    }

    @Test("A line with a language pair keeps its break, whatever word ends it", arguments: [
        ">", "<", "→", "←", "↔", "⇄", "⇒", "/", "=", "|",
    ])
    func languagePair(mark: String) throws {
        let result = try imported("Compétences\nTraduction anglais \(mark) français pour\nÉditeurs\n")
        // A slash or a bar also splits the line into skills: what counts is that the next line stays its own
        #expect(result.cv.skills.map(\.value).last == "Éditeurs")
        #expect(!result.cv.skills.contains { $0.value.hasSuffix(" Éditeurs") })
    }

    @Test("A line the paste already took a line in lower case into is no line of its own: it keeps its break")
    func continuedLine() throws {
        let result = try imported("Skills\nInventory control and ordering of spare parts\nlogical and\nTeam Leadership\n")
        #expect(result.cv.skills.map(\.value) == ["Team Leadership"])
        #expect(result.unplaced.map(\.text) == ["Inventory control and ordering of spare parts logical and"])
    }

    @Test("A next line with a marker of its own is an item of its own")
    func markedNextLine() throws {
        let result = try imported("Skills\n- Experience with multimeters and\n- Diagnostic Equipment\n")
        #expect(result.cv.skills.map(\.value) == ["Experience with multimeters and", "Diagnostic Equipment"])
    }

    @Test("A Markdown heading is one line, whatever word ends it")
    func markdownHeading() throws {
        let result = try imported("Skills\n### Office tools for\nExcel\nWord\n")
        #expect(result.cv.skills.map(\.value) == ["Office tools for", "Excel", "Word"])
    }

    @Test("A next line after a gap is an item of its own")
    func gap() throws {
        let result = try imported("Interests\nCooking for\n\nChess\n")
        #expect(result.cv.interests.map(\.value) == ["Cooking for", "Chess"])
    }

    @Test("A page number between the lines keeps them apart, and stays left out")
    func pageNumber() throws {
        let result = try imported("Interessen\nEhrenamt für\nSeite 2 von 3\nKinder\n")
        #expect(result.cv.interests.map(\.value) == ["Ehrenamt für", "Kinder"])
        #expect(result.leftOut.map(\.text) == ["Seite 2 von 3"])
    }

    @Test("A row of cells, above or below, is no wrapped line")
    func rows() throws {
        let above = try imported("Skills\nMacros for\tExcel\nAccess\n")
        #expect(above.cv.skills.map(\.value) == ["Macros for", "Excel", "Access"])
        let below = try imported("Skills\nOffice tools for\nExcel\tWord\n")
        #expect(below.cv.skills.map(\.value) == ["Office tools for", "Excel", "Word"])
    }

    @Test("Outside a list, a line that ends with a connector keeps its line break")
    func outsideLists() throws {
        let summary = try imported("Summary\nNurse with ten years on busy wards and\nClinics across the region.\n")
        #expect(summary.cv.person.summary?.value == "Nurse with ten years on busy wards and\nClinics across the region.")
        let job = try imported("Experience\nSenior Engineer\nNorthern Centre for\nRenewable Energy, Leeds\n2019 – 2023\n")
        #expect(job.document.text.contains("Northern Centre for\nRenewable Energy"))
    }

    @Test("A PDF's lines go on by the page's geometry alone")
    func openedPDF() async throws {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 70, y: 30, size: 20, bold: true)
        sketch.put("anna.weber@example.com", x: 70, y: 56, size: 10)
        sketch.put("Led a team of eight on the night shift, trained the new staff of the ward and wrote it", x: 46, y: 74)
        sketch.put("Skills", x: 70, y: 98, size: 12, bold: true)
        sketch.put("Experience with multimeters and", x: 70, y: 118)
        sketch.put("Diagnostic Equipment", x: 70, y: 132)
        let result = try await ImportCV(pdfReader: ScriptedPDFReader(layout: .pages([sketch.page])), limits: .standard)
            .importPDF(Data([1]))
        #expect(result.cv.skills.map(\.value) == ["Experience with multimeters and", "Diagnostic Equipment"])
    }

    // MARK: What it costs

    @Test("A joined line has the document read once more, and that counts (R8)")
    func secondReadingCounts() throws {
        func document(_ list: String) -> SourceDocument {
            let text = "Anna Weber\nanna.weber@example.com\n\nInterests\n\(list)\nChess\n"
            return DocumentBuilder.build(lines: PlainTextReader.lines(of: text).map { RawLine(text: $0) }, format: .pastedText).0
        }
        func steps(_ list: String) throws -> Int {
            try CVReader.readSections(document(list), leftOut: [], work: .standard).findings.work.steps
        }
        var once = AnalysisWork.standard
        _ = try SectionSegmenter.sections(of: document("Cooking for Friends"), work: &once)
        let extra = try steps("Cooking for\nFriends") - steps("Cooking\nFriends")
        #expect(once.steps > 0)
        #expect(extra >= once.steps, "\(extra) steps more, a reading of the sections takes \(once.steps)")
    }
}
