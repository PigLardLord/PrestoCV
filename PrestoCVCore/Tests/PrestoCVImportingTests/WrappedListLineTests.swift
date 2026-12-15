import Foundation
import Testing
@testable import PrestoCVImporting

/// The text of a one-column PDF, pasted, keeps the PDF's wraps as line breaks (#788). In a list of skills, interests or
/// certifications, a line that ends with a preposition of its heading's language ("with", "für", "pour", "per", "en",
/// "em") goes on in the next line when the next line's first word would not have fitted on it: the paste's longest line
/// is the column. A whole item that ends with a word spelt like a preposition, a conjunction, a line after a gap or
/// with a marker of its own, every other section and a PDF read as before. Every value here is invented.
@Suite("A list line wrapped after a preposition")
struct WrappedListLineTests {

    // MARK: The lists

    /// The kind of list a heading opens, an ordinary item of it that follows the wrapped one, and an item of one long
    /// word: a line before it that ends with a preposition would have to be long to wrap there.
    enum Kind: Sendable {
        case skills, interests, certifications

        var ordinary: String {
            switch self {
            case .skills: "Microsoft Excel"
            case .interests: "Yoga"
            case .certifications: "PRINCE2 Foundation"
            }
        }

        var longWord: String {
            switch self {
            case .skills: "Kubernetes"
            case .interests: "Photography"
            case .certifications: "Accreditation"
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

    /// An item of a list wrapped after a preposition: the line that ends with it and the line that goes on.
    struct Wrap: Sendable, CustomTestStringConvertible {
        let heading: String
        let kind: Kind
        let line: String
        let next: String
        var testDescription: String { "\(heading): \(line) / \(next)" }

        init(_ heading: String, _ kind: Kind, _ line: String, _ next: String) {
            (self.heading, self.kind, self.line, self.next) = (heading, kind, line, next)
        }
    }

    /// Every preposition of every language, in a list under a heading of that language ("Habilidades" and
    /// "Competências" are Spanish and Portuguese alike, "Certificaciones" and "Certificações" one language each). Each
    /// line, a space and the next line's first word are longer than every line of the text, as a wrap is; a skill holds
    /// six words at most.
    static let wraps = [
        Wrap("Skills", .skills, "Experience with", "Diagnostic Equipment"),
        Wrap("Interests", .interests, "Landscape painting with", "Watercolours"),
        Wrap("Certifications", .certifications, "Advanced Life Support with", "Paediatric Modules"),
        Wrap("Kenntnisse", .skills, "Wartung von", "Hydraulikanlagen"),
        Wrap("Kenntnisse", .skills, "Prüfung der Kfz-Elektrik von", "Nutzfahrzeugen"),
        Wrap("Interessen", .interests, "Ehrenamtliche Arbeit für", "Kinder und Jugendliche"),
        Wrap("Zertifikate", .certifications, "Zertifikat für", "Arbeitssicherheit"),
        Wrap("Compétences", .skills, "Évaluation clinique de", "Croissance"),
        Wrap("Centres d'intérêt", .interests, "Bénévolat associatif pour", "Enfants hospitalisés"),
        Wrap("Compétences", .skills, "Communication avec", "Familles et soignants"),
        Wrap("Compétences", .skills, "Gestes d'urgence avec", "Nourrissons"),
        Wrap("Certifications", .certifications, "Licence professionnelle en", "Logistique"),
        Wrap("Competenze", .skills, "Lettura e interpretazione di", "Schemi elettrici"),
        Wrap("Certificazioni", .certifications, "Corso di formazione per", "Addetti antincendio"),
        Wrap("Certificazioni", .certifications, "Corso sull’uso dell’estintore per", "Addetti"),
        Wrap("Habilidades", .skills, "Coordinación de", "Proyectos educativos"),
        Wrap("Habilidades", .skills, "Formación avanzada en", "Seguridad laboral"),
        Wrap("Certificaciones", .certifications, "Curso de manipulación de", "Alimentos"),
        Wrap("Competências", .skills, "Tratamento e cuidados de", "Feridas crónicas"),
        Wrap("Competências", .skills, "Acompanhamento de doentes em", "Casa"),
        Wrap("Certificações", .certifications, "Curso de manipulação de", "Alimentos"),
    ]

    /// How the person wrote the list: as above, every word with a capital, or all in capitals.
    enum Casing: String, CaseIterable, Sendable {
        case asWritten, title, capitals

        func apply(_ line: String) -> String {
            switch self {
            case .asWritten: line
            case .title:
                line.split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
            case .capitals: line.uppercased()
            }
        }
    }

    /// A text with a head of short lines and the list: its longest line is the list's.
    private func imported(_ list: String) throws -> ImportResult {
        try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard)
            .importText("Anna Weber\nanna@example.com\n\n" + list)
    }

    /// The list of a wrap, with or without markers, in a casing.
    private func list(_ wrap: Wrap, casing: Casing, marker: String) -> String {
        let lines = [
            marker + casing.apply(wrap.line), casing.apply(wrap.next), marker + casing.apply(wrap.kind.ordinary),
        ]
        return wrap.heading + "\n" + lines.joined(separator: "\n") + "\n"
    }

    // MARK: Joined

    @Test("A list line that ends with a preposition of its language goes on in the next line", arguments: wraps)
    func joined(wrap: Wrap) throws {
        for marker in ["", "- "] {
            for casing in [Casing.asWritten, .title] where !(casing == .title && wrap.line.hasSuffix(" di")) {
                let result = try imported(list(wrap, casing: casing, marker: marker))
                let item = casing.apply(wrap.line + " " + wrap.next)
                #expect(wrap.kind.values(of: result) == [item, casing.apply(wrap.kind.ordinary)], "\(casing) \(marker)")
            }
        }
    }

    @Test("In a list all in capitals a preposition is no evidence and the lines stay apart", arguments: wraps)
    func capitals(wrap: Wrap) throws {
        // "DE" and "EN" in capitals are codes as often ("TRADUCTION FR > DE")
        let result = try imported(list(wrap, casing: .capitals, marker: "- "))
        let line = wrap.line.uppercased()
        #expect(wrap.kind.values(of: result).contains(line))
        #expect(!wrap.kind.values(of: result).contains { $0.hasPrefix(line + " ") })
    }

    @Test("A line wrapped twice goes on in both lines that follow it")
    func wrappedTwice() throws {
        let result = try imported("Interests\nVolunteering with\nCharities working with\nYoung people\nYoga\n")
        #expect(result.cv.interests.map(\.value) == ["Volunteering with Charities working with Young people", "Yoga"])
    }

    @Test("A consent wrapped after a preposition is left out whole, its last line too")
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
        let result = try imported("Interests\nLandscape painting with\nWatercolours\n\n---\n\nPage 2 of 3\n")
        #expect(result.cv.interests.map(\.value) == ["Landscape painting with Watercolours"])
        #expect(result.leftOut.map(\.reason) == [.markup, .pageNumber])
    }

    // MARK: The column

    @Test("A line the next line's first word would have fitted on is an item of its own", arguments: [
        Wrap("Compétences", .skills, "Licence en", "Microsoft Excel"),
        Wrap("Compétences", .skills, "Certificat de", "Microsoft Excel"),
        Wrap("Skills", .skills, "Made with", "Microsoft Excel"),
        Wrap("Competenze", .skills, "Pay per", "Microsoft Excel"),
        Wrap("Kenntnisse", .skills, "Fit für", "Microsoft Excel"),
        Wrap("Habilidades", .skills, "Licenciatura en", "Microsoft Excel"),
        Wrap("Competências", .skills, "Certificado de", "Microsoft Excel"),
        Wrap("Competências", .skills, "Licenciatura em", "Microsoft Excel"),
    ])
    func shortLine(wrap: Wrap) throws {
        // The summary's line is the paste's column: "Microsoft" fits after the line, so the line did not wrap there
        for casing in [Casing.asWritten, .title] {
            let result = try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText("""
                Anna Weber
                anna@example.com

                Summary
                Nurse with ten years on busy wards across the region.

                \(wrap.heading)
                \(casing.apply(wrap.line))
                \(wrap.next)
                Python

                """)
            #expect(result.cv.skills.map(\.value) == [casing.apply(wrap.line), wrap.next, "Python"], "\(casing)")
        }
    }

    @Test("The column is the longest line of the paste, also where the paste already went on in it")
    func columnInsideAJoinedBlock() throws {
        // "and clinics …" goes on from the line above in lower case: its own length is the column, 43
        let longer = try imported("""
            Summary
            Nurse with ten years on busy wards
            and clinics across the whole of the region.

            Certifications
            Licence professionnelle en
            Logistique

            """)
        #expect(longer.cv.certifications.map(\.name.value) == ["Licence professionnelle en", "Logistique"])
        // Each line counts alone, not the two together: the column is 28, not 35
        let shorter = try imported("""
            Summary
            Nurse with ten years on busy
            wards.

            Skills
            Clinical experience with
            Diagnostic Equipment

            """)
        #expect(shorter.cv.skills.map(\.value) == ["Clinical experience with Diagnostic Equipment"])
    }

    @Test("A next word that would have fitted exactly keeps the line apart; one more letter and it goes on")
    func fitsExactly() throws {
        // "anna@example.com" is the column, 16: "Work with Python" is 16, "Work with Jupyter" 17
        let fits = try imported("Skills\nWork with\nPython\n")
        #expect(fits.cv.skills.map(\.value) == ["Work with", "Python"])
        let overflows = try imported("Skills\nWork with\nJupyter\n")
        #expect(overflows.cv.skills.map(\.value) == ["Work with Jupyter"])
        // What counts is the next line's first word: "Droit" fits, whatever follows it
        let firstWord = try imported("Compétences\nLicence en\nDroit public\n")
        #expect(firstWord.cv.skills.map(\.value) == ["Licence en", "Droit public"])
        // A marker takes room on the line as a word does: "- Work with Python" is 18
        let marked = try imported("Skills\n- Work with\nPython\n")
        #expect(marked.cv.skills.map(\.value) == ["Work with Python"])
    }

    @Test("Spaces before and after a line are no part of its length")
    func spacesAround() throws {
        let spaces = String(repeating: " ", count: 30)
        let head = try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard)
            .importText("Anna Weber\nanna@example.com\(spaces)\n\nSkills\nWork with\nJupyter\n")
        #expect(head.cv.skills.map(\.value) == ["Work with Jupyter"])
        // The second line of a block the paste already went on in counts without its spaces too
        let joined = try imported("""
            Summary
            Nurse with ten years on busy
            wards.\(spaces)

            Skills
            Clinical experience with
            Diagnostic Equipment

            """)
        #expect(joined.cv.skills.map(\.value) == ["Clinical experience with Diagnostic Equipment"])
    }

    // MARK: Apart, as before

    @Test("The three items of the review that end in a connector's spelling stay apart from the next", arguments: [
        ("Skills", "BITWISE AND", "Python"),
        ("Skills", "C++ logical operator and", "Python"),
        ("Compétences", "Traduction fr > en", "Microsoft Excel"),
    ])
    func reviewItems(heading: String, item: String, next: String) throws {
        for casing in Casing.allCases {
            let result = try imported("\(heading)\n\(casing.apply(item))\n\(casing.apply(next))\n")
            #expect(result.cv.skills.map(\.value) == [casing.apply(item), casing.apply(next)], "\(casing)")
        }
    }

    @Test("A line that ends with a conjunction is an item of its own", arguments: [
        Wrap("Skills", .skills, "Experience with multimeters and", "Diagnostic Equipment"),
        Wrap("Interests", .interests, "Painting with acrylics &", "Watercolours"),
        Wrap("Kenntnisse", .skills, "Erfahrung mit Multimetern und", "Analysegeräten"),
        Wrap("Kenntnisse", .skills, "Planung der Wartung &", "Instandhaltung"),
        Wrap("Compétences", .skills, "Suivi de croissance et", "Vaccination"),
        Wrap("Compétences", .skills, "Suivi des chantiers &", "Coordination"),
        Wrap("Competenze", .skills, "Analisi dei guasti ed", "Interventi rapidi"),
        Wrap("Competenze", .skills, "Analisi dei guasti e", "Interventi rapidi"),
        Wrap("Competenze", .skills, "Gestione del magazzino &", "Logistica"),
        Wrap("Habilidades", .skills, "Investigación en química y", "Desarrollo"),
        Wrap("Certificaciones", .certifications, "Curso de prevención &", "Seguridad laboral"),
        Wrap("Competências", .skills, "Pesquisa em química e", "Desenvolvimento"),
        Wrap("Certificações", .certifications, "Curso de prevenção &", "Segurança no trabalho"),
    ])
    func conjunction(wrap: Wrap) throws {
        let values = wrap.kind.values(of: try imported(list(wrap, casing: .asWritten, marker: "")))
        #expect(values.contains(wrap.next))
        #expect(!values.contains { $0.hasSuffix(" " + wrap.next) })
    }

    /// A whole item whose last word is spelt like a preposition, here or in another language.
    struct Whole: Sendable, CustomTestStringConvertible {
        let heading: String
        let kind: Kind
        let item: String
        var testDescription: String { "\(heading): \(item)" }
    }

    static let wholeItems = [
        // Names that end with a preposition: no "for", "of" (en), "para" (es, pt), "mit" (de), "con" (it, es),
        // "com" (pt)
        Whole(heading: "Skills", kind: .skills, item: "C++ range-based for"),
        Whole(heading: "Skills", kind: .skills, item: "Java enhanced for"),
        Whole(heading: "Skills", kind: .skills, item: "OpenMP parallel for"),
        Whole(heading: "Interests", kind: .interests, item: "Spoken For"),
        Whole(heading: "Interests", kind: .interests, item: "Sort Of"),
        Whole(heading: "Interesses", kind: .interests, item: "O Tempo Não Para"),
        Whole(heading: "Intereses", kind: .interests, item: "Nadie nos para"),
        Whole(heading: "Interessen", kind: .interests, item: "Im Chor singe ich mit"),
        Whole(heading: "Interessen", kind: .interests, item: "Mach mit"),
        Whole(heading: "Interessi", kind: .interests, item: "Comic con"),
        Whole(heading: "Intereses", kind: .interests, item: "Comic Con"),
        Whole(heading: "Interesses", kind: .interests, item: "Bolha ponto com"),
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
        Whole(heading: "Skills", kind: .skills, item: "Logic gates NOT, OR, AND"),
        Whole(heading: "Interessen", kind: .interests, item: "Bildung für alle"),
        Whole(heading: "Kenntnisse", kind: .skills, item: "Gästebetreuung beim Check in"),
        Whole(heading: "Kenntnisse", kind: .skills, item: "Logisches Und"),
        Whole(heading: "Interessi", kind: .interests, item: "Lady Di"),
        Whole(heading: "Interessi", kind: .interests, item: "Vitamina e"),
        Whole(heading: "Competenze", kind: .skills, item: "Accoglienza e check in"),
        Whole(heading: "Habilidades", kind: .skills, item: "Corte de pelo"),
        Whole(heading: "Intereses", kind: .interests, item: "Generación Y"),
        Whole(heading: "Habilidades", kind: .skills, item: "TRADUCCIÓN ALEMÁN > EN"),
        Whole(heading: "Compétences", kind: .skills, item: "Comic sans"),
        Whole(heading: "Compétences", kind: .skills, item: "TRADUCTION ANGLAIS > DE"),
        Whole(heading: "Competências", kind: .skills, item: "Curso de marketing para empresas ponto com"),
        Whole(heading: "Interesses", kind: .interests, item: "Vitamina e"),
        // A language pair or code before the preposition: a word of three letters or more never ends such a line
        Whole(heading: "Compétences", kind: .skills, item: "Traduction fr en"),
        Whole(heading: "Compétences", kind: .skills, item: "Langues de travail : fr, en"),
        Whole(heading: "Habilidades", kind: .skills, item: "Interpretación es ↔ en"),
        Whole(heading: "Habilidades", kind: .skills, item: "Traducción inglés > de"),
        Whole(heading: "Competências", kind: .skills, item: "Tradução pt de"),
    ]

    @Test(
        "A whole item that ends with a word spelt like a preposition stays apart from the next", arguments: wholeItems
    )
    func wholeItem(whole: Whole) throws {
        // The next item is one long word: the item, a space and that word are longer than every line of the text
        let next = whole.kind.longWord
        for marker in ["", "- "] {
            let result = try imported("\(whole.heading)\n\(marker)\(whole.item)\n\(next)\n")
            let values = whole.kind.values(of: result)
            #expect(values.last == next, "\(marker)")
            #expect(!values.contains { $0.hasSuffix(" " + next) }, "\(marker)")
        }
    }

    @Test("An English line that holds a clause may end with its preposition", arguments: [
        "Tools I work with", "Software I'm familiar with", "Teams we work with", "Tools you work with",
        "Everything they deal with", "Projects he helped with", "Projects she helped with", "Recipes to cook with",
        "Tools worth working with", "Brands that partner with", "Firms which partner with", "Everything Is Made With",
        "Something One Could Live With",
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
        let result = try imported(
            "Skills\nInventory control and ordering of spare parts\ntogether with\nTeam Leadership\n"
        )
        #expect(result.cv.skills.map(\.value).last == "Team Leadership")
        #expect(!result.cv.skills.contains { $0.value.hasSuffix(" Team Leadership") })
    }

    @Test("A next line with a marker of its own is an item of its own")
    func markedNextLine() throws {
        let result = try imported("Skills\n- Experience with\n- Diagnostic Equipment\n")
        #expect(result.cv.skills.map(\.value) == ["Experience with", "Diagnostic Equipment"])
    }

    @Test("A Markdown heading is one line, whatever word ends it")
    func markdownHeading() throws {
        let result = try imported("Skills\n### Office automation with\nExcel\nWord\n")
        #expect(result.cv.skills.map(\.value) == ["Office automation with", "Excel", "Word"])
    }

    @Test("A next line after a gap is an item of its own")
    func gap() throws {
        let result = try imported("Interests\nLandscape painting with\n\nPhotography\n")
        #expect(result.cv.interests.map(\.value) == ["Landscape painting with", "Photography"])
    }

    @Test("A page number between the lines keeps them apart, and stays left out")
    func pageNumber() throws {
        let result = try imported("Interessen\nEhrenamt für\nSeite 2 von 3\nKinder\n")
        #expect(result.cv.interests.map(\.value) == ["Ehrenamt für", "Kinder"])
        #expect(result.leftOut.map(\.text) == ["Seite 2 von 3"])
    }

    @Test("A row of cells, above or below, is no wrapped line")
    func rows() throws {
        let above = try imported("Skills\nMacros with\tExcel\nAccess\n")
        #expect(above.cv.skills.map(\.value) == ["Macros with", "Excel", "Access"])
        let below = try imported("Skills\nOffice automation with\nExcel\tWord\n")
        #expect(below.cv.skills.map(\.value) == ["Office automation with", "Excel", "Word"])
    }

    @Test("Outside a list, a line that ends with a preposition keeps its line break")
    func outsideLists() throws {
        let summary = try imported("Summary\nWard nurse experienced with\nClinics across the region.\n")
        #expect(summary.cv.person.summary?.value == "Ward nurse experienced with\nClinics across the region.")
        let job = try imported(
            "Experience\nSenior Engineer\nLaboratory partnership with\nRenewable Energy, Leeds\n2019 – 2023\n"
        )
        #expect(job.document.text.contains("Laboratory partnership with\nRenewable Energy"))
    }

    @Test("A PDF's lines go on by the page's geometry alone")
    func openedPDF() async throws {
        var sketch = PageSketch()
        sketch.put("Anna Weber", x: 70, y: 30, size: 20, bold: true)
        sketch.put("anna@example.com", x: 70, y: 56, size: 10)
        sketch.put("Skills", x: 70, y: 98, size: 12, bold: true)
        sketch.put("Experience with", x: 70, y: 118)
        sketch.put("Diagnostic Equipment", x: 70, y: 132)
        let result = try await ImportCV(pdfReader: ScriptedPDFReader(layout: .pages([sketch.page])), limits: .standard)
            .importPDF(Data([1]))
        #expect(result.cv.skills.map(\.value) == ["Experience with", "Diagnostic Equipment"])
    }

    // MARK: What it costs

    @Test("A joined line has the document read once more, and that counts (R8)")
    func secondReadingCounts() throws {
        func document(_ list: String) -> SourceDocument {
            let text = "Anna Weber\nanna@example.com\n\nInterests\n\(list)\nChess\n"
            let lines = PlainTextReader.lines(of: text).map { RawLine(text: $0) }
            return DocumentBuilder.build(lines: lines, format: .pastedText).0
        }
        func steps(_ list: String) throws -> Int {
            try CVReader.readSections(document(list), leftOut: [], work: .standard).findings.work.steps
        }
        var once = AnalysisWork.standard
        _ = try SectionSegmenter.sections(of: document("Painting with Watercolours"), work: &once)
        let extra = try steps("Painting with\nWatercolours") - steps("Painting\nWatercolours")
        #expect(once.steps > 0)
        #expect(extra >= once.steps, "\(extra) steps more, a reading of the sections takes \(once.steps)")
    }
}
