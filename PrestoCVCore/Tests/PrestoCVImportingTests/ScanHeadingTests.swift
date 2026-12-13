import DiagnosticLogging
import DiagnosticTrace
import Foundation
import Testing
@testable import PrestoCVImporting

/// Lays out lines as a text recognizer reads them from a scan (#678): each line one recognized line, its height the only
/// size it gives, and no weight. In a line it read, the boxes of the words are spread evenly, a point and a third apart,
/// whatever gaps the page draws between them.
struct ScanSketch {
    static let wordGap = 1.3

    private(set) var words: [ExtractedWord] = []
    private var line = 0

    var page: ExtractedPage { ExtractedPage(width: 595, height: 842, words: words) }

    /// Puts a line of words from `x`, each as wide as its letters at `size`; `height` is the height the recognizer gave
    /// the line.
    mutating func put(_ text: String, x: Double, y: Double, size: Double = 9.3, height: Double) {
        var cursor = x
        for word in text.split(separator: " ") {
            let width = Double(word.count) * size * 0.5
            append(String(word), x: cursor, width: width, y: y, size: size, height: height)
            cursor += width + Self.wordGap
        }
        line += 1
    }

    /// Puts a heading drawn right-aligned at `edge` and the text drawn beside it from `textStart`, as the recognizer reads
    /// them: in one line, the heading's boxes spread up to the text and swallowing the gap; or, when `apart` is given, as a
    /// line of its own whose last box ends that many points before the text.
    mutating func put(
        heading: String, edge: Double, text: String, textStart: Double, y: Double, size: Double = 9.3, height: Double, apart: Double? = nil
    ) {
        let parts = heading.split(separator: " ").map(String.init)
        let drawn = parts.reduce(0.0) { $0 + Double($1.count) * size * 0.5 } + Double(parts.count - 1) * size * 0.28
        let start = edge - drawn
        let end = textStart - (apart ?? Self.wordGap)
        let letters = Double(parts.reduce(0) { $0 + $1.count })
        let room = end - start - Double(parts.count - 1) * Self.wordGap
        var cursor = start
        for part in parts {
            let width = room * Double(part.count) / letters
            append(part, x: cursor, width: width, y: y, size: size, height: height)
            cursor += width + Self.wordGap
        }
        if apart != nil { line += 1 }
        put(text, x: textStart, y: y, size: size, height: height)
    }

    /// A word's box, as high as its line's, centred on the text drawn at `y` in `size`.
    private mutating func append(_ text: String, x: Double, width: Double, y: Double, size: Double, height: Double) {
        let top = y + size * 0.6 - height / 2
        words.append(ExtractedWord(
            text: text, frame: Rect(x: x, y: top, width: width, height: height), fontSize: height, isBold: false, confidence: 0.9,
            recognizedLine: line
        ))
    }
}

/// The section headings of a scan (#678). A text recognizer gives no weight, and the height of its lines, a scan's only
/// size, runs from 8.8 to 20.9 points for one 10-point text: so a heading is told by its words, and split from the text
/// beside it by where that text starts, not by a gap the recognizer does not keep. Each scan here is compared with the
/// same CV drawn with a text layer, whose bold headings the import reads. Every CV here is invented.
@Suite("Finding the section headings of a scan")
struct ScanHeadingTests {

    // MARK: Drawing

    /// The heights the recognizer gives the lines of one 9.3-point text, in turn: as uneven as Vision's.
    private static let heights = [12.3, 13.9, 10.5, 14.8, 12.6, 8.8, 13.4, 15.2, 11.0, 14.2]
    /// The heights it gives a heading on a line of its own and the line of the summary above it, as it gave them in a
    /// German scan: both taller than the text, so that by its look the heading would go on from the summary.
    private static let headingHeight = 20.9
    private static let summaryHeight = 18.2

    /// A section of a CV: its heading, its lines, and how the recognizer reads the heading beside its first line.
    struct Section {
        let heading: String
        let lines: [String]
        /// Nil when the recognizer reads the heading in one line with the text beside it; otherwise how many points
        /// before the text the heading's own line ends.
        var apart: Double?
        /// How far right of the section's text some of its lines start, by their place among the lines after the first.
        var indents: [Int: Double] = [:]
    }

    /// An invented CV: its head and its sections.
    struct CV: CustomTestStringConvertible {
        let language: String
        let head: [String]
        let sections: [Section]
        /// What the case is, when a test has several in one language.
        var label: String?

        var testDescription: String { label.map { "\(language), \($0)" } ?? language }
    }

    /// Draws a CV twice, as a scan and with a text layer. With `rail`, the headings stand right-aligned in a narrow
    /// column on the left, ten points off their section's lines, or left-aligned from `railStart`; otherwise each
    /// heading stands on a line of its own above its section. The sections from `nextPage` on go on a second page; with
    /// `centredHead`, the lines of the head are centred on the page; on the scan, the recognizer reads the text beside
    /// the last rail heading `shift` points right of where the page draws it.
    private static func draw(
        _ cv: CV, rail: Bool, nextPage: Int? = nil, railStart: Double? = nil, centredHead: Bool = false,
        shift: Double = 0
    ) -> (scan: [ExtractedPage], text: [ExtractedPage]) {
        var scans = [ScanSketch()]
        var texts = [PageSketch()]
        var turn = 0
        func height() -> Double {
            defer { turn += 1 }
            return heights[turn % heights.count]
        }
        var y = 40.0
        for (index, line) in cv.head.enumerated() {
            let size = index == 0 ? 20.0 : 9.3
            let x = centredHead ? 297.5 - Double(line.count) * size * 0.25 : 46
            scans[0].put(line, x: x, y: y, size: size, height: index == 0 ? 26 : height())
            texts[0].put(line, x: x, y: y, size: size, bold: index == 0)
            y += index == 0 ? 30 : 16
        }
        y += 14
        let edge = 180.0
        let textStart = rail ? 190.0 : 46
        for (index, section) in cv.sections.enumerated() {
            if index == nextPage {
                scans.append(ScanSketch())
                texts.append(PageSketch())
                y = 90
            }
            var lines = section.lines[...]
            if rail {
                let first = lines.removeFirst()
                let words = section.heading.split(separator: " ")
                func width(_ size: Double) -> Double {
                    words.reduce(0.0) { $0 + Double($1.count) * size * 0.5 } + Double(words.count - 1) * size * 0.28
                }
                scans[scans.count - 1].put(
                    heading: section.heading, edge: railStart.map { $0 + width(9.3) } ?? edge, text: first,
                    textStart: textStart + (index == cv.sections.count - 1 ? shift : 0), y: y, height: height(),
                    apart: section.apart
                )
                texts[texts.count - 1].put(section.heading, x: railStart ?? edge - width(9.5), y: y, size: 9.5,
                                           bold: true)
                texts[texts.count - 1].put(first, x: textStart, y: y, size: 9.3)
                y += 15
            } else {
                scans[scans.count - 1].put(section.heading, x: textStart, y: y, size: 11, height: headingHeight)
                texts[texts.count - 1].put(section.heading, x: textStart, y: y, size: 11, bold: true)
                y += 18
            }
            for (offset, line) in lines.enumerated() {
                let isSummaryEnd = !rail && index == 0 && offset == lines.count - 1
                let x = textStart + (section.indents[offset] ?? 0)
                scans[scans.count - 1].put(line, x: x, y: y, height: isSummaryEnd ? summaryHeight : height())
                texts[texts.count - 1].put(line, x: x, y: y, size: 9.3)
                y += 15
            }
            y += 12
        }
        return (scans.map(\.page), texts.map(\.page))
    }

    // MARK: Importing

    private func importScan(_ pages: [ExtractedPage]) async throws -> ImportResult {
        let drawn = pages.map { ExtractedPage(width: $0.width, height: $0.height, words: []) }
        return try await ImportCV(
            pdfReader: ScriptedPDFReader(layout: .pages(drawn)), textRecognizer: ScriptedRecognizer(layout: .pages(pages)),
            limits: .standard, archiveLimits: .standard, logger: SilentLogger(), clock: ContinuousClock(), tracer: NoTracer()
        ).importPDF(Data([1]))
    }

    private func importText(_ pages: [ExtractedPage]) async throws -> ImportResult {
        try await ImportCV(pdfReader: ScriptedPDFReader(layout: .pages(pages)), limits: .standard).importPDF(Data([1]))
    }

    /// What an import read, field by field, in the CV's order.
    private func reading(_ result: ImportResult) -> [String] {
        let cv = result.cv
        var fields = [
            "name: \(cv.person.name?.value ?? "-")", "title: \(cv.person.title?.value ?? "-")",
            "summary: \(cv.person.summary?.value ?? "-")",
        ]
        fields += cv.experience.map { "job: \($0.role?.value ?? "-") | \($0.employer?.value ?? "-") | \($0.details.map(\.value))" }
        fields += cv.education.map { "study: \($0.degree?.value ?? "-") | \($0.school?.value ?? "-")" }
        fields.append("skills: \(cv.skills.map(\.value))")
        fields.append("languages: \(cv.languages.map(\.name.value))")
        fields.append("interests: \(cv.interests.map(\.value))")
        fields += result.unplaced.map { "not imported: \($0.text)" }
        return fields
    }

    /// The scan reads as the same CV with a text layer, and that reading has every section: so the comparison holds
    /// something.
    private func expectSameReading(_ drawn: (scan: [ExtractedPage], text: [ExtractedPage]), _ label: String) async throws {
        let text = try await importText(drawn.text)
        #expect(!text.cv.experience.isEmpty && !text.cv.education.isEmpty && !text.cv.skills.isEmpty, "\(label): \(reading(text))")
        #expect(!text.cv.languages.isEmpty && !text.cv.interests.isEmpty && text.unplaced.isEmpty, "\(label): \(reading(text))")
        let scan = try await importScan(drawn.scan)
        #expect(reading(scan) == reading(text), "\(label)")
        #expect(scan.ungrounded.isEmpty, "\(label)")
        #expect(Coverage.lostOnAScan(scan).isEmpty, "\(label): \(Coverage.describe(Coverage.lostOnAScan(scan)))")
    }

    // MARK: CVs

    /// The rail CVs: the heading read in one line with a title, a date or a skills list beside it, or alone, ending one to
    /// seven points before its line.
    static let railCVs = [
        CV(language: "en", head: ["James Carter", "iOS Developer", "james.carter@example.com · Leeds"], sections: [
            Section(heading: "Profile", lines: ["Developer with eight years of building apps for retail banks."]),
            Section(heading: "Experience", lines: [
                "Senior iOS Developer", "Example Ltd, Leeds", "03/2019 – 05/2024", "Built the billing service for retail customers.",
            ]),
            Section(heading: "Education", lines: ["09/2012 – 06/2016", "BSc Computer Science", "University of Example, Leeds"]),
            Section(heading: "Skills", lines: ["Swift, SwiftUI, Kotlin, Docker"]),
            Section(heading: "Languages", lines: ["English (native)", "German (B2)"], apart: 3),
            Section(heading: "Interests", lines: ["Hiking, Chess"], apart: 0.5),
        ]),
        CV(language: "de", head: ["Jonas Weber", "Pflegefachmann", "jonas.weber@example.com · Kiel"], sections: [
            Section(heading: "Profil", lines: ["Pflegefachmann mit zehn Jahren in der Alten- und Krankenpflege."]),
            Section(heading: "Berufserfahrung", lines: [
                "Pflegefachmann", "Klinikum Beispiel, Kiel", "04/2018 – 05/2024", "Grundpflege und Dokumentation der Pflege.",
            ]),
            Section(heading: "Ausbildung", lines: ["09/2012 – 08/2015", "Ausbildung zum Pflegefachmann", "Pflegeschule Beispiel, Kiel"]),
            Section(heading: "Kenntnisse", lines: ["Wundversorgung, Pflegedokumentation, Erste Hilfe"]),
            Section(heading: "Sprachen", lines: ["Deutsch (Muttersprache)", "Englisch (B1)"], apart: 6.5),
            Section(heading: "Hobbys", lines: ["Fußball, Kochen"]),
        ]),
        CV(language: "it", head: ["Marco Rossi", "Sviluppatore software", "marco.rossi@example.com · Milano"], sections: [
            Section(heading: "Profilo", lines: ["Sviluppatore con otto anni di esperienza nei servizi di pagamento."]),
            Section(heading: "Esperienza lavorativa", lines: [
                "Sviluppatore backend", "Esempio S.r.l., Milano", "03/2019 – 05/2024", "Sviluppo dei servizi di pagamento.",
            ]),
            Section(heading: "Istruzione", lines: ["09/2012 – 07/2017", "Laurea in Informatica", "Università di Esempio, Milano"]),
            Section(heading: "Competenze", lines: ["Java, Kotlin, Docker, SQL"], apart: 2),
            Section(heading: "Lingue", lines: ["Italiano (madrelingua)", "Inglese (B2)"]),
            Section(heading: "Interessi", lines: ["Ciclismo, Fotografia"], apart: 4),
        ]),
    ]

    // MARK: Headings beside their sections

    @Test("A heading in a column beside its section is split from the line beside it: a title, a date, a skills list", arguments: railCVs)
    func railHeadings(cv: CV) async throws {
        try await expectSameReading(Self.draw(cv, rail: true), cv.language)
    }

    @Test("A rail heading in capitals, or with a colon, is split from the line beside it too", arguments: [true, false])
    func railHeadingShapes(capitals: Bool) async throws {
        let cv = Self.railCVs[0]
        let shaped = CV(language: cv.language, head: cv.head, sections: cv.sections.map {
            Section(heading: capitals ? $0.heading.uppercased() : $0.heading + ":", lines: $0.lines, apart: $0.apart)
        })
        try await expectSameReading(Self.draw(shaped, rail: true), capitals ? "capitals" : "colon")
    }

    @Test("A last page that holds one row beside the column has its heading read from the rows of the first page", arguments: railCVs)
    func shortLastPage(cv: CV) async throws {
        try await expectSameReading(Self.draw(cv, rail: true, nextPage: cv.sections.count - 1), cv.language)
    }

    /// A one-page rail CV of two short sections: beside each heading a row, and under it one line. Those two lines are the
    /// only ones that may vouch for a heading, as two lines wrapped from prose that starts with a heading's word are
    /// (`indentedProse`); but each heading starts where no other line of the page starts, and the two rows, of two
    /// sections, have their text at one edge and their headings, right-aligned, a letter apart: two rows of one column
    /// (#690). A recognizer may read one row's text two points off that edge, as most rows of a real scan's column are
    /// from their nearest row of another section.
    static let tinyRail = CV(language: "en", head: railCVs[0].head, sections: [
        Section(heading: "Experience", lines: ["Senior iOS Developer", "Example Ltd, Leeds, 03/2019 – 05/2024"]),
        Section(heading: "Education", lines: ["BSc Computer Science", "University of Example, 2012 – 2016"]),
    ])

    @Test("A one-page rail CV of two short sections reads as with a text layer, its rows' text at one edge or apart",
          arguments: [0.0, 2])
    func tinyRailPage(shift: Double) async throws {
        let drawn = Self.draw(Self.tinyRail, rail: true, shift: shift)
        let text = try await importText(drawn.text)
        #expect(text.cv.experience.count == 1 && text.cv.education.count == 1 && text.unplaced.isEmpty, "\(reading(text))")
        let scan = try await importScan(drawn.scan)
        #expect(Coverage.lostOnAScan(scan).isEmpty, "\(Coverage.describe(Coverage.lostOnAScan(scan)))")
        #expect(reading(scan) == reading(text))
    }

    /// The tiny rail with its headings left-aligned: at the page's margin, two points either side of where the head
    /// starts, as a recognizer may read a line there, where prose that starts with a heading's word starts too
    /// (`indentedProse`); or inside the page, where two titles of a second column start at one margin too
    /// (`columnPages`, two titles as long). Nothing in the boxes tells its rows from those lines: they stay whole.
    @Test("A one-page rail CV whose headings are left-aligned keeps each row whole, as text not imported",
          arguments: [44.0, 48, 100])
    func tinyRailLeftAligned(railStart: Double) async throws {
        let scan = try await importScan(Self.draw(Self.tinyRail, rail: true, railStart: railStart).scan)
        #expect(Coverage.lostOnAScan(scan).isEmpty, "\(Coverage.describe(Coverage.lostOnAScan(scan)))")
        #expect(scan.cv.experience.isEmpty && scan.cv.education.isEmpty, "\(reading(scan))")
        #expect(wholeCount("Experience Senior iOS Developer", in: scan) == 1, "\(reading(scan))")
        #expect(wholeCount("Education BSc Computer Science", in: scan) == 1, "\(reading(scan))")
    }

    // MARK: Headings above their sections

    /// The summary above the heading reaches the column's right edge, its last line starts with a capital letter, and the
    /// recognizer gives the heading and that line more height than the text: by its look, the heading would go on from it.
    static let columnCVs = [
        CV(language: "en", head: ["Emma Clarke", "Electrician", "emma.clarke@example.com · Leeds"], sections: [
            Section(heading: "Profile", lines: [
                "Electrician with ten years of servicing and testing switchboards, wiring and lighting in offices.",
                "Schools, hospitals and workshops in Leeds, where I also trained apprentices on site every day",
            ]),
            Section(heading: "Employment History", lines: ["Senior Electrician", "Example Ltd, Leeds", "03/2019 – 05/2024"]),
            Section(heading: "Education", lines: ["Level 3 Diploma in Electrical Installation", "Leeds College of Example", "2010 – 2012"]),
            Section(heading: "Skills", lines: ["Wiring, Testing, Inspection"]),
            Section(heading: "Languages", lines: ["English (native)"]),
            Section(heading: "Interests", lines: ["Cycling, Climbing"]),
        ]),
        CV(language: "de", head: ["Lena Hartmann", "Elektrikerin", "lena.hartmann@example.com · Leipzig"], sections: [
            Section(heading: "Profil", lines: [
                "Elektrikerin mit zehn Jahren in der Wartung und Prüfung von Anlagen, Leitungen und Beleuchtung in",
                "Büros, Schulen und Krankenhäusern, und in der Ausbildung von Lehrlingen auf der Baustelle jeden Tag",
            ]),
            Section(heading: "Beruflicher Werdegang", lines: ["Elektrikerin", "Beispiel GmbH, Leipzig", "03/2019 – 05/2024"]),
            Section(heading: "Ausbildung", lines: ["Ausbildung zur Elektronikerin", "Berufsschule Beispiel, Leipzig", "2010 – 2013"]),
            Section(heading: "Fähigkeiten", lines: ["Installation, Prüfung, Wartung"]),
            Section(heading: "Sprachen", lines: ["Deutsch (Muttersprache)"]),
            Section(heading: "Hobbys", lines: ["Radfahren, Klettern"]),
        ]),
        CV(language: "it", head: ["Giulia Bianchi", "Elettricista", "giulia.bianchi@example.com · Torino"], sections: [
            Section(heading: "Profilo", lines: [
                "Elettricista con dieci anni di manutenzione e collaudo di quadri, impianti e illuminazione in uffici.",
                "Scuole e ospedali, e formazione degli apprendisti in cantiere e in officina ogni singolo giorno",
            ]),
            Section(heading: "Esperienza lavorativa", lines: ["Elettricista", "Esempio S.r.l., Torino", "03/2019 – 05/2024"]),
            Section(heading: "Istruzione", lines: ["Diploma di perito elettrotecnico", "Istituto Tecnico Esempio, Torino", "2005 – 2010"]),
            Section(heading: "Competenze", lines: ["Cablaggio, Collaudo, Manutenzione"]),
            Section(heading: "Lingue", lines: ["Italiano (madrelingua)"]),
            Section(heading: "Interessi", lines: ["Ciclismo, Arrampicata"]),
        ]),
    ]

    @Test("A heading on a line of its own never goes on from the prose above it, whatever height the recognizer gives each", arguments: columnCVs)
    func headingAfterProse(cv: CV) async throws {
        try await expectSameReading(Self.draw(cv, rail: false), cv.language)
    }

    @Test("A heading in capitals, or with a colon, on a line of its own never goes on from the prose above it", arguments: [true, false])
    func headingAfterProseShapes(capitals: Bool) async throws {
        let cv = Self.columnCVs[0]
        let shaped = CV(language: cv.language, head: cv.head, sections: cv.sections.map {
            Section(heading: capitals ? $0.heading.uppercased() : $0.heading + ":", lines: $0.lines)
        })
        try await expectSameReading(Self.draw(shaped, rail: false), capitals ? "capitals" : "colon")
    }

    // MARK: Lines that only start with a heading's word

    @Test("A job title that starts with a heading's word stays whole: at the margin, and in the column beside the headings", arguments: [false, true])
    func titleStartingWithAHeading(rail: Bool) async throws {
        let cv = rail ? Self.railCVs[0] : Self.columnCVs[0]
        var sections = cv.sections
        let jobs = rail
            ? ["Senior iOS Developer", "Example Ltd, Leeds", "03/2019 – 05/2024", "Education Consultant", "Sample Trust, York", "01/2015 – 02/2019"]
            : ["Experience Designer", "Example Ltd, Leeds", "03/2019 – 05/2024", "Education Consultant", "Sample Trust, York", "01/2015 – 02/2019"]
        sections[1] = Section(heading: sections[1].heading, lines: jobs)
        let drawn = Self.draw(CV(language: cv.language, head: cv.head, sections: sections), rail: rail)
        try await expectSameReading(drawn, "rail: \(rail)")
        let roles = try await importScan(drawn.scan).cv.experience.map { $0.role?.value }
        #expect(roles == (rail ? ["Senior iOS Developer", "Education Consultant"] : ["Experience Designer", "Education Consultant"]))
    }

    /// Two jobs with the same title that starts with a heading's word: their second words start at one place, and no other
    /// line starts there. A line that starts with a heading's word never vouches for another.
    @Test("The same title twice, its second word at one place in both, stays whole")
    func sameTitleTwice() async throws {
        let cv = Self.columnCVs[0]
        var sections = cv.sections
        sections[1] = Section(heading: sections[1].heading, lines: [
            "Training Manager", "Example Ltd, Leeds", "03/2019 – 05/2024", "Training Manager", "Sample Trust, York", "01/2015 – 02/2019",
        ])
        let drawn = Self.draw(CV(language: cv.language, head: cv.head, sections: sections), rail: false)
        try await expectSameReading(drawn, "same title")
        #expect(try await importScan(drawn.scan).cv.experience.map { $0.role?.value } == ["Training Manager", "Training Manager"])
    }

    /// The summary's last line is one word, a heading's ("Erfahrung"), ending the sentence: it goes on from the prose.
    @Test("A wrapped line that is a heading's word ending a sentence goes on from the prose above it")
    func headingWordEndingASentence() async throws {
        let cv = Self.columnCVs[1]
        var sections = cv.sections
        sections[0] = Section(heading: "Profil", lines: [
            "Elektrikerin mit zehn Jahren in der Wartung und Prüfung von Anlagen, Leitungen und Beleuchtung, mit viel",
            "Erfahrung.",
        ])
        let drawn = Self.draw(CV(language: cv.language, head: cv.head, sections: sections), rail: false)
        try await expectSameReading(drawn, "Erfahrung.")
        #expect(try await importScan(drawn.scan).cv.person.summary?.value.hasSuffix("mit viel Erfahrung.") == true)
    }

    // MARK: Prose that starts with a heading's word

    /// For each column CV, in order: a line of prose that starts with a heading's word, and the two lines it wraps to,
    /// which start where its second word starts. Two such lines do not vouch for a heading; three would, and no CV of
    /// the corpus wraps prose so.
    private static let indentedProse = [
        ("Experience in retail banking and payments", "for eight years, building apps for banks", "and their customers in Leeds and York."),
        ("Erfahrung in der Wartung von Anlagen", "und Leitungen in Büros und Schulen", "seit zehn Jahren in Leipzig."),
        ("Lingue e culture straniere studiate", "a Milano e a Torino per cinque anni", "con viaggi di studio all'estero."),
    ]

    /// The prose CVs, and the English one again with a short heading's word: "Skills such as …".
    static let indentedProseCVs: [CV] = zip(columnCVs, indentedProse).map { cv, prose in
        CV(language: cv.language, head: cv.head, sections: [indented(cv.sections[0].heading, prose)] + cv.sections.dropFirst())
    } + [CV(language: "en", head: columnCVs[0].head, sections: [
        indented("Profile", ("Skills such as wiring, testing and", "inspection, learnt over ten years on", "sites in Leeds and York.")),
    ] + columnCVs[0].sections.dropFirst(), label: "a short word")]

    /// A section of three lines whose last two start where the first one's second word starts.
    private static func indented(_ heading: String, _ prose: (String, String, String)) -> Section {
        let first = prose.0.split(separator: " ")[0]
        let indent = Double(first.count) * 9.3 * 0.5 + ScanSketch.wordGap
        return Section(heading: heading, lines: [prose.0, prose.1, prose.2], indents: [1: indent, 2: indent])
    }

    @Test("A line of prose that starts with a heading's word stays whole when the two lines under it start at its second word", arguments: indentedProseCVs)
    func indentedProse(cv: CV) async throws {
        try await expectSameReading(Self.draw(cv, rail: false), cv.testDescription)
    }

    /// The English prose under a centred head, where no other line starts at its margin: alone on the page, or with the
    /// lines of the other sections indented under their headings. It starts where no other line does, as a rail's
    /// heading does; but no other such line pairs with it (#690).
    static let marginlessProseCVs: [CV] = {
        let profile = indented("Profile", indentedProse[0])
        let others = columnCVs[0].sections.dropFirst().map { section in
            let indents = Dictionary(uniqueKeysWithValues: section.lines.indices.map { ($0, 14.0) })
            return Section(heading: section.heading, lines: section.lines, indents: indents)
        }
        return [
            CV(language: "en", head: columnCVs[0].head, sections: [profile], label: "alone"),
            CV(language: "en", head: columnCVs[0].head, sections: [profile] + others, label: "others indented"),
        ]
    }()

    @Test("A line of prose that starts with a heading's word stays whole where no other line starts at its margin",
          arguments: marginlessProseCVs)
    func marginlessProse(cv: CV) async throws {
        let scan = try await importScan(Self.draw(cv, rail: false, centredHead: true).scan)
        let prose = Self.indentedProse[0]
        #expect(scan.cv.person.summary?.value == [prose.0, prose.1, prose.2].joined(separator: " "), "\(reading(scan))")
        #expect(Coverage.lostOnAScan(scan).isEmpty, "\(Coverage.describe(Coverage.lostOnAScan(scan)))")
    }

    /// Two paragraphs under a centred head that start with the words of two sections, each wrapped to a line at its
    /// second word, or both to lines that start at one place between them: no other line starts at their margin, and
    /// the words after their first words start a letter apart, as no two rows of a column do (#690).
    @Test("Two paragraphs that start with two sections' words stay whole where no other line starts at their margin",
          arguments: [false, true])
    func marginlessParagraphs(oneIndent: Bool) async throws {
        let first = ("Experience in retail banking and payments", "for eight years, building apps for banks.")
        let second = ("Education matters to me, so I trained", "apprentices on site for five years.")
        let experience = Double("Experience".count) * 9.3 * 0.5 + ScanSketch.wordGap
        let education = Double("Education".count) * 9.3 * 0.5 + ScanSketch.wordGap
        let between = (experience + education) / 2
        let indents = oneIndent ? [1: between, 3: between] : [1: experience, 3: education]
        let cv = CV(language: "en", head: Self.columnCVs[0].head, sections: [
            Section(heading: "Profile", lines: [first.0, first.1, second.0, second.1], indents: indents),
        ])
        let scan = try await importScan(Self.draw(cv, rail: false, centredHead: true).scan)
        #expect(wholeCount(first.0, in: scan) == 1, "\(reading(scan))")
        #expect(wholeCount(second.0, in: scan) == 1, "\(reading(scan))")
        #expect(scan.cv.experience.isEmpty && scan.cv.education.isEmpty, "\(reading(scan))")
        #expect(Coverage.lostOnAScan(scan).isEmpty, "\(Coverage.describe(Coverage.lostOnAScan(scan)))")
    }

    /// A page of a second column whose lines start with a heading's word: the name and a title, then a main column at
    /// 300, and a sidebar at 46 that starts beside the main column's line `sidebarFrom`, so that the lines above share
    /// no row with it.
    struct ColumnPage: CustomTestStringConvertible {
        let label: String
        /// The main column's lines: how far right of the column each starts, and its text.
        let lines: [(indent: Double, text: String)]
        let sidebarFrom: Int
        /// The lines that stay whole, and how many times the page holds each.
        let whole: [String]
        let count: Int

        var testDescription: String { label }

        var page: ExtractedPage {
            var sketch = ScanSketch()
            sketch.put("Emma Clarke", x: 46, y: 40, size: 20, height: 26)
            sketch.put("Electrician", x: 46, y: 70, height: ScanHeadingTests.heights[0])
            let heights = ScanHeadingTests.heights
            for (index, line) in lines.enumerated() {
                let y = 100 + Double(index) * 15
                sketch.put(line.text, x: 300 + line.indent, y: y, height: heights[(index + 1) % 10])
            }
            let sidebar = ["emma.clarke@example.com", "Leeds", "Wiring, Testing", "English (native)"]
            for (index, line) in sidebar.enumerated() {
                sketch.put(line, x: 46, y: 100 + Double(sidebarFrom + index) * 15, height: heights[(index + 5) % 10])
            }
            return sketch.page
        }
    }

    /// The prose wrapped at its second word at the top of the main column, with more lines at the column's margin or
    /// alone; the same title twice, a line under each at its second word; two titles of two sections, a line under each
    /// and only one of them at the word after its title, or both, their first words a letter apart or as long, the
    /// last as a recognizer may read a line at a margin, two points off it. Each first word starts where no other line
    /// of the main column does in all but the first; only one line, or one section, or one line at the edge, or the
    /// words after two titles a letter apart, or two titles that start at one margin, as no two rows of a right-aligned
    /// column do.
    static let columnPages: [ColumnPage] = {
        let prose = indentedProse[0]
        let indent = Double("Experience".count) * 9.3 * 0.5 + ScanSketch.wordGap
        let job = ["Example Ltd, Leeds", "03/2019 – 05/2024", "Rewired the operating theatres of a hospital.",
                   "Sample Trust, York"]
        let consultant = Double("Education".count) * 9.3 * 0.5 + ScanSketch.wordGap
        let eightLetters = Double("Projects".count) * 9.3 * 0.5 + ScanSketch.wordGap
        let wrapped: [(indent: Double, text: String)] = [(0, prose.0), (indent, prose.1), (indent, prose.2)]
        return [
            ColumnPage(label: "prose over more lines", lines: wrapped + job.map { (indent: 0, text: $0) },
                       sidebarFrom: 3, whole: [prose.0], count: 1),
            ColumnPage(label: "prose alone", lines: wrapped, sidebarFrom: 3, whole: [prose.0], count: 1),
            ColumnPage(label: "the same title twice", lines: [
                (0, "Education Consultant"), (consultant, "Sample Trust, York, 2015 – 2019"),
                (0, "Education Consultant"), (consultant, "Example Ltd, Leeds, 2019 – 2024"),
            ], sidebarFrom: 4, whole: ["Education Consultant"], count: 2),
            ColumnPage(label: "two titles, one line at the edge", lines: [
                (0, "Experience Designer"), (indent, "Example Ltd, Leeds, 2019 – 2024"),
                (0, "Education Consultant"), (20, "Sample Trust, York, 2015 – 2019"),
            ], sidebarFrom: 4, whole: ["Education Consultant"], count: 1),
            ColumnPage(label: "two titles, both lines at the edge", lines: [
                (0, "Experience Designer"), (indent, "Example Ltd, Leeds, 2019 – 2024"),
                (0, "Education Consultant"), (consultant, "Sample Trust, York, 2015 – 2019"),
            ], sidebarFrom: 4, whole: ["Experience Designer", "Education Consultant"], count: 1),
            ColumnPage(label: "two titles as long, both lines at the edge", lines: [
                (0, "Projects Manager"), (eightLetters, "Example Ltd, Leeds, 2019 – 2024"),
                (0, "Training Lead"), (eightLetters, "Sample Trust, York, 2015 – 2019"),
            ], sidebarFrom: 4, whole: ["Projects Manager", "Training Lead"], count: 1),
            ColumnPage(label: "two titles as long, read two points apart", lines: [
                (0, "Projects Manager"), (eightLetters, "Example Ltd, Leeds, 2019 – 2024"),
                (2, "Training Lead"), (eightLetters, "Sample Trust, York, 2015 – 2019"),
            ], sidebarFrom: 4, whole: ["Projects Manager", "Training Lead"], count: 1),
        ]
    }()

    @Test("A line that starts with a heading's word at the top of a second column stays whole: one row is no column",
          arguments: columnPages)
    func secondColumn(page: ColumnPage) async throws {
        let scan = try await importScan([page.page])
        for line in page.whole {
            #expect(wholeCount(line, in: scan) == page.count, "\(line): \(reading(scan))")
        }
        #expect(Coverage.lostOnAScan(scan).isEmpty, "\(Coverage.describe(Coverage.lostOnAScan(scan)))")
    }

    /// A table of key facts inside the page, its labels from x 100 and its values from x 190, each row read as one line
    /// whose label's box swallows the gap before the value, as a recognizer reads a row with no gap between its cells.
    /// Two labels are a heading's words, and their values go on to a second line at the values' edge.
    @Test("A table row whose first cell is a heading's word, read with no gap between the cells, opens no section")
    func tableRowWithAHeadingsWord() async throws {
        var sketch = ScanSketch()
        sketch.put("James Carter", x: 46, y: 40, size: 20, height: 26)
        sketch.put("iOS Developer", x: 46, y: 70, height: Self.heights[0])
        sketch.put("james.carter@example.com · Leeds", x: 46, y: 86, height: Self.heights[1])
        let rows: [(label: String, values: [String])] = [
            ("Experience", ["8 years in retail banking,", "payments and insurance"]),
            ("Education", ["BSc Computer Science,", "University of Example"]),
            ("Location", ["Leeds"]),
            ("Availability", ["from June 2025"]),
        ]
        var y = 116.0
        for (index, row) in rows.enumerated() {
            let edge = 100 + Double(row.label.count) * 9.3 * 0.5
            sketch.put(
                heading: row.label, edge: edge, text: row.values[0], textStart: 190, y: y,
                height: Self.heights[(index + 2) % 10]
            )
            for value in row.values.dropFirst() {
                y += 15
                sketch.put(value, x: 190, y: y, height: Self.heights[(index + 6) % 10])
            }
            y += 15
        }
        let scan = try await importScan([sketch.page])
        #expect(scan.cv.experience.isEmpty && scan.cv.education.isEmpty, "\(reading(scan))")
        #expect(wholeCount("Experience 8 years in retail banking", in: scan) == 1, "\(reading(scan))")
        #expect(wholeCount("Education BSc Computer Science", in: scan) == 1, "\(reading(scan))")
        #expect(Coverage.lostOnAScan(scan).isEmpty, "\(Coverage.describe(Coverage.lostOnAScan(scan)))")
    }

    // MARK: Nothing goes without a trace

    /// For each column CV, in order: a line of prose, a heading's word that may end it, and another heading's word over a
    /// line its section does not read.
    private static let lonelyWords = [
        ("Electrician with ten years of servicing switchboards and wiring in offices, with a focus on Training", "Projects",
         "Languages", "Rewired the operating theatres of a hospital."),
        ("Elektrikerin mit zehn Jahren in der Wartung von Anlagen und Leitungen, mit viel Freude an der", "Projekte",
         "Sprachen", "Ich habe die Anlagen eines Krankenhauses gewartet."),
        ("Elettricista con dieci anni di manutenzione di quadri e impianti, con particolare attenzione ai", "Progetti",
         "Lingue", "Ho rifatto gli impianti delle sale operatorie."),
    ]

    /// A heading's word alone on the summary's last line: at the end of the CV, before the next heading, and over a line
    /// its section does not read. Nothing on a scan tells it from a heading: whatever the reading, its word is kept.
    static let lonelyHeadingCVs: [CV] = zip(columnCVs, lonelyWords).flatMap { cv, words in
        let heading = cv.sections[0].heading
        let rest = Array(cv.sections.dropFirst())
        return [
            CV(language: cv.language, head: cv.head, sections: [Section(heading: heading, lines: [words.0, words.1])], label: "at the end"),
            CV(language: cv.language, head: cv.head, sections: [Section(heading: heading, lines: [words.0, words.1])] + rest,
               label: "before a heading"),
            CV(language: cv.language, head: cv.head, sections: [Section(heading: heading, lines: [words.0, words.2, words.3])] + rest,
               label: "over a line not of its kind"),
        ]
    }

    @Test("A heading's word alone on a line is kept in a value or in the text not imported, whatever follows it", arguments: lonelyHeadingCVs)
    func lonelyHeadingWord(cv: CV) async throws {
        let drawn = Self.draw(cv, rail: false)
        let scan = try await importScan(drawn.scan)
        #expect(Coverage.lostOnAScan(scan).isEmpty, "\(Coverage.describe(Coverage.lostOnAScan(scan))): \(reading(scan))")
        let text = try await importText(drawn.text)
        #expect(scan.cv.experience.count == text.cv.experience.count && scan.cv.education.count == text.cv.education.count, "\(reading(scan))")
    }

    /// The CV as a pasted text: its head, then each section's heading over its lines, a blank line between the parts.
    private static func pasted(_ cv: CV) -> String {
        var parts = [cv.head.joined(separator: "\n")]
        parts += cv.sections.map { ([$0.heading] + $0.lines).joined(separator: "\n") }
        return parts.joined(separator: "\n\n")
    }

    /// How many times an import keeps the line whole: in the summary, as a job's title, or in a passage of the text not
    /// imported.
    private func wholeCount(_ line: String, in result: ImportResult) -> Int {
        let summary = [result.cv.person.summary?.value].compactMap { $0 }
        let texts = summary + result.cv.experience.compactMap { $0.role?.value } + result.unplaced.map(\.text)
        return texts.reduce(0) { $0 + $1.components(separatedBy: line).count - 1 }
    }

    /// Where the word is: the text not imported, or a value of the CV.
    private func shows(_ word: String, in result: ImportResult) -> Bool {
        result.unplaced.contains { $0.text.contains(word) } || result.cv.person.summary.map { $0.value.contains(word) } == true
    }

    @Test("A heading's word with nothing under it is shown in a pasted text", arguments: lonelyHeadingCVs.filter { $0.label != "over a line not of its kind" })
    func lonelyHeadingWordWithoutAScan(cv: CV) async throws {
        let word = try #require(["en": "Projects", "de": "Projekte", "it": "Progetti"][cv.language])
        let text = try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText(Self.pasted(cv))
        #expect(shows(word, in: text), "pasted: \(reading(text))")
        #expect(Coverage.lost(text).isEmpty, "pasted: \(Coverage.describe(Coverage.lost(text)))")
    }

    /// The same CVs with the word as a bold title of its own, over nothing: the next title, or the end of the page.
    @Test("A bold title with nothing under it is shown as text not imported in a PDF with a text layer", arguments: lonelyHeadingCVs.filter { $0.label != "over a line not of its kind" })
    func titleWithNothingUnderItInATextLayer(cv: CV) async throws {
        let word = try #require(["en": "Projects", "de": "Projekte", "it": "Progetti"][cv.language])
        let first = cv.sections[0]
        let summary = Section(heading: first.heading, lines: [first.lines[0]])
        var sections = [summary, Section(heading: word, lines: [])]
        sections += cv.sections.dropFirst()
        let layer = try await importText(Self.draw(CV(language: cv.language, head: cv.head, sections: sections), rail: false).text)
        #expect(layer.unplaced.map(\.text).contains(word), "text layer: \(reading(layer))")
        #expect(Coverage.lost(layer).isEmpty, "text layer: \(Coverage.describe(Coverage.lost(layer)))")
    }

    /// A text-layer PDF whose page 1 ends in an unfinished sentence under "Profile" and whose page 2 starts with a bold
    /// "Skills" over nothing: the rows of page 2 follow, each as cells `(x, text, bold)`.
    private static func openSentencePages(_ second: [[(x: Double, text: String, bold: Bool)]]) -> [ExtractedPage] {
        var first = PageSketch()
        first.put("Emma Clarke", x: 46, y: 40, size: 20, bold: true)
        first.put("emma.clarke@example.com", x: 46, y: 70, size: 9.3)
        first.put("Profile", x: 46, y: 100, size: 11, bold: true)
        first.put("Electrician with focus on", x: 46, y: 118, size: 9.3)
        var next = PageSketch()
        for (index, row) in second.enumerated() {
            for cell in row {
                next.put(cell.text, x: cell.x, y: 90 + Double(index) * 18, size: cell.bold ? 11 : 9.3, bold: cell.bold)
            }
        }
        return [first.page, next.page]
    }

    @Test("A title over the Languages group at the top of a page, after a sentence cut off at the foot of the last, is shown (#754)")
    func titleAtThePageBreakBeforeLanguages() async throws {
        let found = try await importText(Self.openSentencePages([
            [(46, "Skills", true)], [(46, "Languages", true)], [(46, "German C1", false)],
            [(46, "Trade skills", true)], [(46, "Welding", false)],
        ]))
        #expect(found.cv.person.summary?.value == "Electrician with focus on", "\(reading(found))")
        #expect(found.cv.languages.map(\.name.value) == ["German"], "\(reading(found))")
        #expect(found.cv.skills.map(\.value) == ["Welding"], "\(reading(found))")
        withKnownIssue("#754: a page break counts as a gap, so the word at the top of the next page is hidden") {
            #expect(shows("Skills", in: found), "\(reading(found))")
        }
    }

    @Test("A title repeated by the first row at the top of a page, after a sentence cut off at the foot of the last, is shown (#754)")
    func titleAtThePageBreakBeforeARepeatedRow() async throws {
        let found = try await importText(Self.openSentencePages([
            [(46, "Skills", true)], [(46, "Skills", false), (100, "Git, Docker", false)],
        ]))
        #expect(found.cv.person.summary?.value == "Electrician with focus on", "\(reading(found))")
        #expect(found.cv.skills.map(\.value) == ["Git", "Docker"], "\(reading(found))")
        withKnownIssue("#754: a page break counts as a gap, so the word at the top of the next page is hidden") {
            #expect(shows("Skills", in: found), "\(reading(found))")
        }
    }

    /// A label in a heading's words over some lines of a job ("Projects:"): as with a text layer, it opens a section of its
    /// own, whose lines are shown as text not imported. Read as a part of the job, the lines of a real section of
    /// projects after the jobs would go into the last one unseen.
    @Test("A label in a heading's words inside a job keeps the job, and the lines under it are shown, as with a text layer", arguments: columnCVs)
    func labelInsideAJob(cv: CV) async throws {
        let labels = [
            "en": ("Projects:", ["Rewired the operating theatres of a hospital.", "Installed the lighting of three offices."]),
            "de": ("Projekte:", ["Neuverkabelung der Operationssäle eines Krankenhauses.", "Beleuchtung in drei Büros installiert."]),
            "it": ("Progetti:", ["Rifatto gli impianti delle sale operatorie.", "Installato l'illuminazione di tre uffici."]),
        ]
        let (label, lines) = try #require(labels[cv.language])
        var sections = cv.sections
        sections[1] = Section(heading: sections[1].heading, lines: sections[1].lines + [label] + lines)
        let drawn = Self.draw(CV(language: cv.language, head: cv.head, sections: sections), rail: false)
        let scan = try await importScan(drawn.scan)
        let text = try await importText(drawn.text)
        #expect(reading(scan) == reading(text))
        #expect(scan.cv.experience.count == 1 && scan.unplaced.contains { $0.text.contains(lines[0]) }, "\(reading(scan))")
        #expect(Coverage.lostOnAScan(scan).isEmpty, "\(Coverage.describe(Coverage.lostOnAScan(scan))): \(reading(scan))")
    }

    /// Heading words listed among the skills, one to a line: "Training" opens the studies and "Leadership" becomes one, as
    /// with a text layer; "Languages", over the next heading, opens nothing. Every word stays in a value or in the text
    /// not imported.
    @Test("Heading words listed among the skills keep every word in a value or in the text not imported")
    func headingWordsAmongSkills() async throws {
        let cv = Self.columnCVs[0]
        var sections = cv.sections
        sections[3] = Section(heading: sections[3].heading, lines: ["Wiring", "Training", "Leadership", "Languages"])
        let scan = try await importScan(Self.draw(CV(language: cv.language, head: cv.head, sections: sections), rail: false).scan)
        #expect(Coverage.lostOnAScan(scan).isEmpty, "\(Coverage.describe(Coverage.lostOnAScan(scan))): \(reading(scan))")
        withKnownIssue("#305: a heading's word among the skills ends them") {
            #expect(scan.cv.skills.map(\.value) == ["Wiring", "Training", "Leadership", "Languages"])
        }
    }

    // MARK: Recognized words

    @Test("Only a word on a line a recognizer read is a scan's: a confidence alone does not make one")
    func recognizedWords() {
        let frame = Rect(x: 46, y: 40, width: 30, height: 12)
        #expect(!ExtractedWord(text: "Skills", frame: frame, fontSize: 12, isBold: false, confidence: 0.9).isRecognized)
        #expect(ExtractedWord(text: "Skills", frame: frame, fontSize: 12, isBold: false, confidence: 0.9, recognizedLine: 0).isRecognized)
    }

    // MARK: Rows of a column

    @Test("Rows pair as the rule says: a row of another section has its text as near and its heading apart",
          arguments: [UInt64(1), 2, 3, 4])
    func rowsPairAsTheRuleSays(seed: UInt64) throws {
        var state = seed
        func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 11) / Double(UInt64(1) << 53)
        }
        let sections: [SectionKind] = [.experience, .education, .skills]
        // Starts on whole points, so that rows lie exactly at the reach of one another too
        let rows = (0..<60).map {
            LayoutAnalyzer.RecognizedHeadings.Row(
                line: $0, end: 1, section: sections[min(Int(next() * 3), 2)], headingStart: (next() * 8).rounded(),
                textStart: (next() * 120).rounded()
            )
        }
        var work = AnalysisWork(budget: 100_000)
        let paired = try LayoutAnalyzer.RecognizedHeadings.paired(rows, within: 2, work: &work).map(\.line).sorted()
        let reversed = try LayoutAnalyzer.RecognizedHeadings.paired(rows.reversed(), within: 2, work: &work).map(\.line)
        let expected = rows.filter { row in
            rows.contains {
                $0.line != row.line && $0.section != row.section && abs($0.textStart - row.textStart) <= 2
                    && abs($0.headingStart - row.headingStart) > 2
            }
        }
        #expect(paired == expected.map(\.line))
        #expect(reversed.sorted() == paired)
        #expect(!expected.isEmpty && expected.count < rows.count)
    }

    // MARK: Bounds

    /// Every other line starts with a heading's word, and the lines between them start left of it: no line vouches, and
    /// each heading looks at as many lines as it may before it gives up.
    @Test("Lines that start with a heading's word, many times over, are analysed within the budget of a sort")
    func hostileLines() throws {
        var words: [ExtractedWord] = []
        for line in 0..<1_000 {
            let isHeading = line.isMultiple(of: 2)
            for column in 0..<10 {
                words.append(ExtractedWord(
                    text: isHeading ? "Skills" : "text", frame: Rect(x: (isHeading ? 20 : 10) + Double(column) * 31.3, y: Double(line) * 0.8, width: 30, height: 0.6),
                    fontSize: 0.6, isBold: false, confidence: 0.9, recognizedLine: line
                ))
            }
        }
        let page = ExtractedPage(width: 595, height: 842, words: words)
        let limits = ImportLimits(
            maximumPDFBytes: 1_000_000, maximumPages: 10, maximumCharacters: 1_000_000,
            maximumWords: 20_000, maximumLines: 2_000, maximumCells: 20_000,
            maximumAnalysisSteps: 16 * AnalysisWork.sortSteps(words.count)
        )
        var work = AnalysisWork(budget: limits.maximumAnalysisSteps)
        let analysis = try LayoutAnalyzer.analyze([page], limits: limits, work: &work)
        #expect(analysis.lines.count == 1_000)
    }
}

extension Coverage {
    /// What the person wrote that no value, no text not imported and no text left out holds, a heading counted only when
    /// its section holds a line too: on a scan, a heading's word alone on a line may be the end of the line above, and a
    /// heading that opens nothing must not take it away (#678).
    static func lostOnAScan(_ result: ImportResult) -> [Piece] {
        var covered = Self.spans(in: result.cv)
        covered += result.unplaced.map(\.span)
        covered += result.leftOut.compactMap(\.span)
        covered += SectionSegmenter.sections(of: result.document).filter { !$0.blocks.isEmpty }.compactMap(\.headingSpan)
        return lost(in: result.document, by: covered)
    }
}
