import Foundation
import Testing
@testable import PrestoCVImporting

/// A PDF line measured by its own words (#520): a date, a page number, an icon's glyph, a logo or a bullet drawn larger
/// beside a line makes its row larger, not the line. The rules that compare lines by their look, the name as the largest
/// text of its page and a heading drawn as the known headings, measure the line's words that hold a letter. And two
/// limits of #283: a date column on the right of a sparse page, and a sentence with no certification above it. Every
/// value here is invented.
@Suite("Measuring a PDF line by its own text")
struct LineOwnTextTests {

    private func importedPDF(_ place: (inout PageSketch) -> Void) async throws -> ImportResult {
        var sketch = PageSketch()
        place(&sketch)
        return try await ImportCV(pdfReader: ScriptedPDFReader(layout: .pages([sketch.page])), limits: .standard).importPDF(Data([1]))
    }

    /// A piece drawn beside a line: an icon font's glyph (a private-use character the import leaves out) or a date.
    enum Piece: String, CaseIterable, Sendable {
        case icon, date

        var text: String { self == .icon ? "\u{E0BE}" : "2024" }
    }

    // MARK: The name, the largest text of its page

    /// A head whose name has a line in the shape of a name under it, then a sentence, the e-mail and a job.
    struct HeadUnderTheName: Sendable, CustomTestStringConvertible {
        let name: String
        let under: String
        let sentence: String
        let heading: String
        let job: String
        var testDescription: String { under }
    }

    static let headsUnderTheName = [
        HeadUnderTheName(name: "Anna Weber", under: "Community Outreach", sentence: "Built a scheduling application for the clinic",
                         heading: "Experience", job: "2019 – 2023 Nurse, Northgate Hospital"),
        HeadUnderTheName(name: "Anna Weber", under: "Gemeinde Projekte", sentence: "Eine Terminplanung für die Klinik gebaut",
                         heading: "Berufserfahrung", job: "2019 – 2023 Pflegefachkraft, Klinikum Nord"),
        HeadUnderTheName(name: "Anna Weber", under: "Progetti Comunitari", sentence: "Costruita un'agenda per la clinica",
                         heading: "Esperienza", job: "2019 – 2023 Infermiera, Ospedale Nord"),
    ]

    /// A line across the page under the job: a piece at the page's right edge then stands beside its line, in the main
    /// column, and not in a column of its own.
    private func putALineAcross(_ sketch: inout PageSketch, y: Double) {
        sketch.put("Led a team of eight on the night shift, trained the new staff of the ward and wrote the reports", x: 46, y: y, size: 10)
    }

    /// The head, with `piece` drawn in `size` on the right of the line under the name, or on the right of the name; on a
    /// page with a line across it unless `sparse`.
    private func importedHead(
        _ head: HeadUnderTheName, piece: Piece?, size: Double, besideTheName: Bool = false, sparse: Bool = false
    ) async throws -> ImportResult {
        try await importedPDF { sketch in
            sketch.put(head.name, x: 46, y: 40, size: 14, bold: true)
            sketch.put(head.under, x: 46, y: 62, size: 10)
            if let piece {
                // On the line's baseline, in a larger size: its box reaches above the line's, not into the name's
                let y = besideTheName ? 40 + 14 * 1.2 - size * 1.2 : 62 + 10 * 1.2 - size * 1.2
                sketch.put(piece.text, x: 480, y: y, size: size)
            }
            sketch.put(head.sentence, x: 46, y: 80, size: 10)
            sketch.put("anna.weber@example.com", x: 46, y: 94, size: 10)
            sketch.put(head.heading, x: 46, y: 120, size: 12, bold: true)
            sketch.put(head.job, x: 46, y: 136, size: 10)
            if !sparse { putALineAcross(&sketch, y: 150) }
        }
    }

    @Test("In a PDF, a piece larger than the name beside the line under it does not make that line the name, on a sparse page too; both lines stay to be checked, as without the piece", arguments: headsUnderTheName, Piece.allCases)
    func pieceBesideTheLineUnderTheName(head: HeadUnderTheName, piece: Piece) async throws {
        for sparse in [false, true] {
            let plain = try await importedHead(head, piece: nil, size: 0, sparse: sparse)
            let result = try await importedHead(head, piece: piece, size: 20, sparse: sparse)
            let label = "\(piece), sparse \(sparse)"
            #expect(result.cv.person.name?.value == head.name, "\(label): the line under the name is 10 points, the name 14")
            #expect(result.cv.person.title?.value == head.under, "\(label)")
            // The line under the name could be it: measured by its row, it would have been
            #expect(plain.cv.person.name?.check == .nameByPosition, "\(label)")
            #expect(result.cv.person.name?.check == .nameByPosition, "\(label)")
            #expect(result.cv.person.title?.check == plain.cv.person.title?.check, "\(label)")
            #expect(Coverage.lost(result).isEmpty, "\(label): \(Coverage.describe(Coverage.lost(result)))")
        }
    }

    @Test("In a PDF, a piece larger than the name beside the name leaves it the name, on a sparse page too, where the date stands alone on the right", arguments: headsUnderTheName, Piece.allCases)
    func pieceBesideTheName(head: HeadUnderTheName, piece: Piece) async throws {
        for sparse in [false, true] {
            let plain = try await importedHead(head, piece: nil, size: 0, sparse: sparse)
            let result = try await importedHead(head, piece: piece, size: 20, besideTheName: true, sparse: sparse)
            let label = "\(piece), sparse \(sparse)"
            #expect(result.cv.person.name?.value == head.name, "\(label)")
            #expect(result.cv.person.name?.check == plain.cv.person.name?.check, "\(label)")
            #expect(Coverage.lost(result).isEmpty, "\(label): \(Coverage.describe(Coverage.lost(result)))")
        }
    }

    /// A title over the name, the name in the largest type, the e-mail under it.
    struct TitleOverTheName: Sendable, CustomTestStringConvertible {
        let title: String
        let name: String
        var testDescription: String { name }
    }

    static let titlesOverTheName = [
        TitleOverTheName(title: "iOS Engineer", name: "Tobias Renn"),
        TitleOverTheName(title: "iOS-Entwickler", name: "Jonas Keller"),
        TitleOverTheName(title: "Sviluppatrice iOS", name: "Giulia Bianchi"),
    ]

    @Test("In a PDF, a piece larger than the name beside the title over it leaves the name the name, and to be checked: measured by its row, the name is not the largest text", arguments: titlesOverTheName, Piece.allCases)
    func pieceBesideTheTitleOverTheName(head: TitleOverTheName, piece: Piece) async throws {
        let result = try await importedPDF { sketch in
            sketch.put(head.title, x: 46, y: 40, size: 10)
            sketch.put(piece.text, x: piece == .icon ? 28 : 480, y: 40 + 12 - 24 * 1.2, size: 24)
            sketch.put(head.name, x: 46, y: 64, size: 20, bold: true)
            sketch.put("person@example.com", x: 46, y: 94, size: 10)
            sketch.put("Experience", x: 46, y: 120, size: 12, bold: true)
            sketch.put("2019 – 2023 Developer, Example Bank", x: 46, y: 136, size: 10)
            putALineAcross(&sketch, y: 150)
        }
        #expect(result.cv.person.name?.value == head.name, "\(piece)")
        #expect(result.cv.person.name?.check == .nameByPosition, "\(piece): a check the rows' sizes give stays")
        #expect(Coverage.lost(result).isEmpty, "\(piece): \(Coverage.describe(Coverage.lost(result)))")
    }

    // MARK: A heading drawn as the known headings

    /// A CV whose third heading the vocabulary does not know, in capitals, drawn as the known ones, over an entry of
    /// its own.
    struct HeadingsOfACV: Sendable, CustomTestStringConvertible {
        let known: [String]
        let unknown: String
        let summary: String
        let job: [String]
        let venture: [String]
        let skills: String
        var testDescription: String { unknown }
    }

    static let headingsOfCVs = [
        HeadingsOfACV(known: ["SUMMARY", "EXPERIENCE", "SKILLS"], unknown: "OWN VENTURES", summary: "Nurse with ten years on surgical wards.",
                      job: ["Nurse, Northgate Hospital", "2019 – 2023", "• Built a scheduling application for the clinic."],
                      venture: ["Tidepool Notes — maker, solo", "2022 – Present · a notes app", "• Designed and shipped the app."],
                      skills: "Triage, Wound care"),
        HeadingsOfACV(known: ["PROFIL", "BERUFSERFAHRUNG", "KENNTNISSE"], unknown: "EIGENE VORHABEN",
                      summary: "Pflegefachkraft mit zehn Jahren auf chirurgischen Stationen.",
                      job: ["Pflegefachkraft, Klinikum Nord", "2019 – 2023", "• Eine Terminplanung für die Klinik gebaut."],
                      venture: ["Tidepool Notes — Notizen, solo", "2022 – heute · eine Notiz-App", "• Die App entworfen und veröffentlicht."],
                      skills: "Triage, Wundversorgung"),
        HeadingsOfACV(known: ["PROFILO", "ESPERIENZA", "COMPETENZE"], unknown: "INIZIATIVE PROPRIE",
                      summary: "Infermiera con dieci anni nei reparti di chirurgia.",
                      job: ["Infermiera, Ospedale Nord", "2019 – 2023", "• Costruita un'agenda per la clinica."],
                      venture: ["Tidepool Notes — note, da sola", "2022 – oggi · un'app di note", "• Progettata e pubblicata l'app."],
                      skills: "Triage, Cura delle ferite"),
    ]

    /// The CV, its headings at 11 points over a body of 10, not bold, after a wider gap; `piece` in `pieceSize` beside each
    /// known heading, an icon on its left, a date on its right, and the unknown heading `indent` points in. With `across`,
    /// the summary runs across the page, so a date at the page's right edge stands beside its heading, in its row.
    private func importedHeadings(
        _ cv: HeadingsOfACV, piece: Piece = .icon, pieceSize: Double?, indent: Double = 0, across: Bool = false,
        roomAbove: Bool = true
    ) async throws -> ImportResult {
        try await importedPDF { sketch in
            sketch.put("Anna Weber", x: 70, y: 30, size: 20, bold: true)
            sketch.put("anna.weber@example.com", x: 70, y: 56, size: 10)
            var y = 56.0
            let summary = across ? [cv.summary, cv.summary, cv.summary].joined(separator: " ") : cv.summary
            let sections = [(cv.known[0], [summary]), (cv.known[1], cv.job), (cv.unknown, cv.venture), (cv.known[2], [cv.skills])]
            for (heading, lines) in sections {
                let isKnown = heading != cv.unknown
                // The layout makes room above a heading for the piece beside it, unless told not to
                y += 22 + (isKnown && roomAbove ? max((pieceSize ?? 0) - 11, 0) : 0)
                sketch.put(heading, x: 70 + (isKnown ? 0 : indent), y: y, size: 11)
                if isKnown, let pieceSize {
                    let x = piece == .icon ? 70 - 4 - pieceSize * 0.5 : 480
                    sketch.put(piece.text, x: x, y: y + 11 * 1.2 - pieceSize * 1.2, size: pieceSize)
                }
                for line in lines {
                    y += 13
                    sketch.put(line, x: 70, y: y, size: line == summary ? 9 : 10)
                }
            }
        }
    }

    @Test("In a PDF, an icon before each known heading or a date after it tells nothing of how the headings are drawn: a heading the vocabulary does not know, drawn as them, opens a section of its own", arguments: headingsOfCVs, Piece.allCases)
    func piecesBesideTheKnownHeadings(cv: HeadingsOfACV, piece: Piece) async throws {
        let shapes = [(14.0, true, true), (24.0, true, true), (14.0, false, true), (24.0, false, true), (14.0, true, false), (14.0, false, false)]
        for (pieceSize, across, roomAbove) in shapes {
            let result = try await importedHeadings(cv, piece: piece, pieceSize: pieceSize, across: across, roomAbove: roomAbove)
            let label = "\(piece) of \(pieceSize) points, across \(across), room above \(roomAbove)"
            // The date beside the heading of the jobs may read as a part of them, as on the heading's row in the text
            let roles = result.cv.experience.map { $0.role?.value }
            let role = String(cv.job[0].prefix { $0 != "," })
            #expect(roles.contains(role), "\(label): \(roles)")
            #expect(!roles.contains { $0?.contains("Tidepool") == true }, "\(label): \(roles)")
            if !across {
                // On a sparse page the dates beside the headings stand apart, as a column of no entry's: the job keeps its own
                let period = result.cv.experience.first { $0.role?.value == role }?.period?.value
                #expect(period?.start.year == 2019, "\(label): \(String(describing: period))")
            }
            let under = result.unplaced.filter { $0.heading == cv.unknown }.map(\.text).joined(separator: "\n")
            for line in cv.venture.map({ $0.replacingOccurrences(of: "• ", with: "") }) {
                #expect(under.contains(line), "\(label): «\(line)» not under \(cv.unknown): \(result.unplaced.map { ($0.heading, $0.text) })")
            }
            #expect(Coverage.lost(result).isEmpty, "\(label): \(Coverage.describe(Coverage.lost(result)))")
        }
    }

    @Test("In a PDF, a heading the vocabulary does not know that starts elsewhere than the known ones is not drawn as them, icons or not", arguments: headingsOfCVs)
    func indentedHeadingIsNotDrawnAsTheKnownOnes(cv: HeadingsOfACV) async throws {
        for pieceSize in [nil, 14.0] as [Double?] {
            let result = try await importedHeadings(cv, pieceSize: pieceSize, indent: 20)
            let label = "icons \(pieceSize.map { "of \($0) points" } ?? "none")"
            #expect(result.unplaced.allSatisfy { $0.heading != cv.unknown }, "\(label): \(result.unplaced.map { ($0.heading, $0.text) })")
            #expect(Coverage.lost(result).isEmpty, "\(label): \(Coverage.describe(Coverage.lost(result)))")
        }
    }

    @Test("In a PDF, an icon before every heading, at one edge, the icons of different widths: a heading the vocabulary does not know is drawn as the known ones by their rows, as before", arguments: headingsOfCVs)
    func iconsOfDifferentWidthsBeforeEveryHeading(cv: HeadingsOfACV) async throws {
        // Headings in capitals in the body's size, each after an icon a point larger, which marks no heading by its size:
        // the text of the third heading, the unknown one, starts a few points further than the others'
        let result = try await importedPDF { sketch in
            sketch.put("Anna Weber", x: 56, y: 30, size: 20, bold: true)
            sketch.put("anna.weber@example.com", x: 56, y: 56, size: 10)
            var y = 56.0
            let sections = [(cv.known[0], [cv.summary]), (cv.known[1], cv.job), (cv.unknown, cv.venture), (cv.known[2], [cv.skills])]
            for (heading, lines) in sections {
                y += 22
                let icons = heading == cv.unknown ? 3 : 2
                sketch.put(String(repeating: Piece.icon.text, count: icons), x: 56, y: y + 10 * 1.2 - 11 * 1.2, size: 11)
                sketch.put(heading, x: 56 + Double(icons) * 5.5 + 4, y: y, size: 10)
                for line in lines {
                    y += 13
                    sketch.put(line, x: 56, y: y, size: 10)
                }
            }
        }
        let under = result.unplaced.filter { $0.heading == cv.unknown }.map(\.text).joined(separator: "\n")
        for line in cv.venture.map({ $0.replacingOccurrences(of: "• ", with: "") }) {
            #expect(under.contains(line), "«\(line)» not under \(cv.unknown): \(result.unplaced.map { ($0.heading, $0.text) })")
        }
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    @Test("In a PDF, a page number before the heading of the jobs makes that line no known heading; drawn as the heading the vocabulary does not know by its words, it is still no line of an entry", arguments: headingsOfCVs)
    func pageNumberBeforeTheJobsHeading(cv: HeadingsOfACV) async throws {
        let result = try await importedPDF { sketch in
            sketch.put("Anna Weber", x: 70, y: 30, size: 20, bold: true)
            sketch.put("anna.weber@example.com", x: 70, y: 56, size: 10)
            var y = 56.0
            let sections = [(cv.known[0], [cv.summary]), (cv.known[1], cv.job), (cv.unknown, cv.venture), (cv.known[2], [cv.skills])]
            for (heading, lines) in sections {
                y += 22 + (heading == cv.known[1] ? 13 : 0)
                sketch.put(heading, x: 70, y: y, size: 11)
                if heading == cv.known[1] {
                    sketch.put("1", x: 70 - 4 - 12, y: y + 11 * 1.2 - 24 * 1.2, size: 24)
                }
                for line in lines {
                    y += 13
                    sketch.put(line, x: 70, y: y, size: 10)
                }
            }
        }
        let under = result.unplaced.filter { $0.heading == cv.unknown }.map(\.text).joined(separator: "\n")
        for line in cv.venture.map({ $0.replacingOccurrences(of: "• ", with: "") }) {
            #expect(under.contains(line), "«\(line)» not under \(cv.unknown): \(result.unplaced.map { ($0.heading, $0.text) })")
        }
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    @Test("In a PDF, a date larger than a known heading beside it leaves the heading a heading, and the job under it a job", arguments: headingsOfCVs)
    func dateBesideAKnownHeading(cv: HeadingsOfACV) async throws {
        let result = try await importedPDF { sketch in
            sketch.put("Anna Weber", x: 46, y: 30, size: 20, bold: true)
            sketch.put("anna.weber@example.com", x: 46, y: 56, size: 10)
            sketch.put(cv.known[0], x: 46, y: 80, size: 11, bold: true)
            // As wide as the page: the date at its right edge then stands in the main column, beside its heading
            sketch.put(cv.summary + " " + cv.summary + " " + cv.summary, x: 46, y: 96, size: 9)
            sketch.put(cv.known[1], x: 46, y: 126, size: 11, bold: true)
            sketch.put("2019", x: 500, y: 126 + 11 * 1.2 - 24 * 1.2, size: 24)
            sketch.put(cv.job[0] + ", " + cv.job[1], x: 46, y: 142, size: 10)
            sketch.put(cv.job[2], x: 46, y: 156, size: 10)
        }
        // The date is a value of the section too, as on the heading's row in the text
        let role = String(cv.job[0].prefix { $0 != "," })
        #expect(result.cv.experience.contains { $0.role?.value == role && $0.heading == cv.known[1] }, "\(result.cv.experience.map { ($0.role?.value, $0.heading) })")
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    // MARK: A date column on the right of a sparse page

    static let certifications = [
        ("Certifications", ["Advanced Life Support", "Wound Care Specialist", "Infection Control"]),
        ("Zertifikate", ["Erweiterte Lebensrettung", "Wundexperte", "Hygienebeauftragte"]),
        ("Certificazioni", ["Supporto vitale avanzato", "Esperta in lesioni cutanee", "Controllo delle infezioni"]),
    ]

    @Test("In a PDF, on a sparse page whose dates stand in a column on the right, each year stays with the certification on its row", arguments: certifications)
    func dateColumnOnASparsePage(heading: String, titles: [String]) async throws {
        let result = try await importedPDF { sketch in
            sketch.put("Anna Weber", x: 70, y: 30, size: 20, bold: true)
            sketch.put("anna.weber@example.com", x: 70, y: 56, size: 10)
            sketch.put(heading, x: 70, y: 86, size: 12, bold: true)
            for (index, title) in titles.enumerated() {
                sketch.put(title, x: 70, y: 106 + 16 * Double(index), size: 10)
                sketch.put("\(2019 + index)", x: 480, y: 106 + 16 * Double(index), size: 10)
            }
        }
        #expect(result.cv.certifications.map(\.name.value) == titles)
        #expect(result.cv.certifications.map { $0.year?.value } == [2019, 2020, 2021])
        #expect(result.unplaced.isEmpty, "\(result.unplaced.map(\.text))")
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    @Test("In a PDF, on a sparse page, a column of dates one of which stands on a row of its own is a column of its own: no year is given to a certification by its place", arguments: certifications)
    func dateOnARowOfItsOwnInTheColumn(heading: String, titles: [String]) async throws {
        let result = try await importedPDF { sketch in
            sketch.put("Anna Weber", x: 70, y: 30, size: 20, bold: true)
            sketch.put("anna.weber@example.com", x: 70, y: 56, size: 10)
            sketch.put(heading, x: 70, y: 86, size: 12, bold: true)
            for (index, title) in titles.enumerated() {
                sketch.put(title, x: 70, y: 106 + 32 * Double(index), size: 10)
                // The second year stands between two rows, beside no title
                sketch.put("\(2019 + index)", x: 480, y: 106 + 32 * Double(index) + (index == 1 ? 16 : 0), size: 10)
            }
        }
        #expect(result.cv.certifications.map(\.name.value) == titles)
        #expect(result.cv.certifications.allSatisfy { $0.year == nil }, "\(result.cv.certifications.map { $0.year?.value })")
        #expect(Set(result.unplaced.map(\.text)) == ["2019", "2020", "2021"], "\(result.unplaced.map(\.text))")
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    @Test("In a PDF, on a sparse page, a column on the right that holds words and not only dates is still a column of its own", arguments: certifications)
    func sidebarWithWordsOnASparsePage(heading: String, titles: [String]) async throws {
        let result = try await importedPDF { sketch in
            sketch.put("Anna Weber", x: 70, y: 30, size: 20, bold: true)
            sketch.put(heading, x: 70, y: 86, size: 12, bold: true)
            let side = ["anna.weber@example.com", "2019 – 2023", "Leipzig"]
            for (index, title) in titles.enumerated() {
                sketch.put(title, x: 70, y: 106 + 16 * Double(index), size: 10)
                sketch.put(side[index], x: 420, y: 106 + 16 * Double(index), size: 10)
            }
        }
        #expect(result.cv.certifications.map(\.name.value) == titles, "the column's words stay out of the certifications")
        #expect(result.cv.person.email?.value.value == "anna.weber@example.com")
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    // MARK: What a date column holds

    static let datesAlone = [
        "2019", "(2019)", "2019,", "2019.", "– 2019", "— 2019", "- 2019", "2019 /", "2019 –", "(2015 – 2017)",
        "12.03.2019", "03/2019 – 05/2021", "2019 – present", "2019 – heute", "2019 – oggi", "2019 – aujourd'hui",
        "2019 – actualidad", "2019 – atual", "since 2019", "seit 2019", "dal 2019", "depuis 2019", "desde 2019",
        "March 2019", "März 2019", "marzo 2019 – giugno 2020", "mars 2019", "março 2019",
    ]

    @Test(
        "A date column's cell is one date or period alone, with only spaces, dashes, slashes, commas, dots, brackets",
        arguments: datesAlone, [false, true]
    )
    func dateAlone(text: String, capitals: Bool) {
        #expect(DateReader.isOneDateAlone(capitals ? text.uppercased() : text))
    }

    static let datesWithMore = [
        "First Aid 2020", "2020 Erste Hilfe", "Primo soccorso (2020)", "Swift seit 2019", "Nurse 2020 – 2022",
        "Leipzig 2019", "2019 – heute Leipzig", "2019 (Leipzig)", "2019 2021", "2019, 2022", "2019 – 2021, 2023",
        "2019 *", "#2019", "2019 · Leipzig", "English C1", "German 4/5", "3 years", "C1", "",
    ]

    @Test(
        "A cell with a word, a number or a mark besides its date, or with two dates, is no date column's cell",
        arguments: datesWithMore, [false, true]
    )
    func dateWithMore(text: String, capitals: Bool) {
        #expect(!DateReader.isOneDateAlone(capitals ? text.uppercased() : text))
    }

    /// A section of a sparse page with a column beside its rows, 300 pt right of where the rows start.
    struct BesideTheRows: Sendable, CustomTestStringConvertible {
        let heading: String
        let rows: [String]
        let right: [String]
        var testDescription: String { "\(heading): \(right[0])" }

        func cased(capitals: Bool) -> BesideTheRows {
            guard capitals else { return self }
            return BesideTheRows(heading: heading.uppercased(), rows: rows.map { $0.uppercased() },
                                 right: right.map { $0.uppercased() })
        }
    }

    private func imported(_ section: BesideTheRows) async throws -> ImportResult {
        try await importedPDF { sketch in
            sketch.put("Anna Weber", x: 70, y: 30, size: 20, bold: true)
            sketch.put("anna.weber@example.com", x: 70, y: 56, size: 10)
            sketch.put(section.heading, x: 70, y: 86, size: 12, bold: true)
            for (index, (row, right)) in zip(section.rows, section.right).enumerated() {
                sketch.put(row, x: 70, y: 106 + 16 * Double(index), size: 10)
                sketch.put(right, x: 370, y: 106 + 16 * Double(index), size: 10)
            }
        }
    }

    static let certificationsWithWords = [
        BesideTheRows(heading: "Certifications",
                      rows: ["Advanced Life Support", "Wound Care Specialist", "Infection Control"],
                      right: ["First Aid 2020", "Cloud Fundamentals 2021", "Food Safety 2022"]),
        BesideTheRows(heading: "Zertifikate",
                      rows: ["Erweiterte Lebensrettung", "Wundexperte", "Hygienebeauftragte"],
                      right: ["2020 Erste Hilfe", "2021 Cloud Grundlagen", "2022 Lebensmittelhygiene"]),
        BesideTheRows(heading: "Certificazioni",
                      rows: ["Supporto vitale avanzato", "Esperta in lesioni cutanee", "Controllo delle infezioni"],
                      right: ["Primo soccorso 2020", "Fondamenti cloud 2021", "Sicurezza alimentare 2022"]),
        BesideTheRows(heading: "Certifications",
                      rows: ["Réanimation avancée", "Soins des plaies", "Contrôle des infections"],
                      right: ["Premiers secours (2020)", "Bases du cloud (2021)", "Hygiène alimentaire (2022)"]),
        BesideTheRows(heading: "Certificaciones",
                      rows: ["Soporte vital avanzado", "Cuidado de heridas", "Control de infecciones"],
                      right: ["Primeros auxilios 03/2020", "Fundamentos de la nube 05/2021",
                              "Seguridad alimentaria 09/2022"]),
        BesideTheRows(heading: "Certificações",
                      rows: ["Suporte avançado de vida", "Tratamento de feridas", "Controlo de infeções"],
                      right: ["Primeiros socorros 2020 – 2023", "Fundamentos da nuvem 2021 – 2024",
                              "Segurança alimentar 2022 – 2025"]),
    ]

    @Test(
        "On a sparse PDF, certifications with years right of certifications stay apart: none on the left takes them",
        arguments: certificationsWithWords, [false, true]
    )
    func certificationsWithYearsBesideCertifications(section: BesideTheRows, capitals: Bool) async throws {
        let section = section.cased(capitals: capitals)
        let result = try await imported(section)
        let left = result.cv.certifications.filter { section.rows.contains($0.name.value) }
        #expect(left.map(\.name.value) == section.rows, "\(result.cv.certifications.map(\.name.value))")
        let taken = left.map { [$0.issuer?.value, $0.year.map { String($0.value) }, $0.description?.value] }
        #expect(left.allSatisfy { $0.issuer == nil && $0.year == nil && $0.description == nil }, "\(taken)")
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    @Test(
        "On a sparse PDF, years beside a column of issuers are no date column: no certification takes issuer or year",
        arguments: certificationsWithWords
    )
    func yearsBesideIssuers(section: BesideTheRows) async throws {
        let issuers = ["Red Cross", "Northgate Academy", "City Council"]
        let result = try await importedPDF { sketch in
            sketch.put("Anna Weber", x: 70, y: 30, size: 20, bold: true)
            sketch.put("anna.weber@example.com", x: 70, y: 56, size: 10)
            sketch.put(section.heading, x: 70, y: 86, size: 12, bold: true)
            for (index, (row, issuer)) in zip(section.rows, issuers).enumerated() {
                sketch.put(row, x: 70, y: 106 + 16 * Double(index), size: 10)
                sketch.put("\(2019 + index)", x: 370, y: 106 + 16 * Double(index), size: 10)
                sketch.put(issuer, x: 430, y: 106 + 16 * Double(index), size: 10)
            }
        }
        let left = result.cv.certifications.filter { section.rows.contains($0.name.value) }
        #expect(left.map(\.name.value) == section.rows, "\(result.cv.certifications.map(\.name.value))")
        let taken = left.map { [$0.issuer?.value, $0.year.map { String($0.value) }] }
        #expect(left.allSatisfy { $0.issuer == nil && $0.year == nil }, "\(taken)")
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    static let skillsWithYears = [
        BesideTheRows(heading: "Skills",
                      rows: ["Project Management", "Data Analysis", "Team Leadership"],
                      right: ["Swift 2019", "Kotlin 2020", "Python 2021"]),
        BesideTheRows(heading: "Kenntnisse",
                      rows: ["Projektleitung", "Datenanalyse", "Teamführung"],
                      right: ["Swift seit 2019", "Kotlin seit 2020", "Python seit 2021"]),
        BesideTheRows(heading: "Competenze",
                      rows: ["Gestione progetti", "Analisi dei dati", "Guida del gruppo"],
                      right: ["Swift dal 2019", "Kotlin dal 2020", "Python dal 2021"]),
        BesideTheRows(heading: "Compétences",
                      rows: ["Gestion de projet", "Analyse des données", "Animation d'équipe"],
                      right: ["Swift depuis 2019", "Kotlin depuis 2020", "Python depuis 2021"]),
        BesideTheRows(heading: "Habilidades",
                      rows: ["Gestión de proyectos", "Análisis de datos", "Liderazgo de equipos"],
                      right: ["Swift desde 2019", "Kotlin desde 2020", "Python desde 2021"]),
        BesideTheRows(heading: "Competências",
                      rows: ["Gestão de projetos", "Análise de dados", "Liderança de equipas"],
                      right: ["Swift (2019)", "Kotlin (2020)", "Python (2021)"]),
    ]

    @Test(
        "On a sparse PDF, skills with their years right of skills stay apart: the left skills are not read row by row",
        arguments: skillsWithYears, [false, true]
    )
    func skillsWithYearsBesideSkills(section: BesideTheRows, capitals: Bool) async throws {
        let section = section.cased(capitals: capitals)
        let result = try await imported(section)
        #expect(result.cv.skills.map(\.value) == section.rows)
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    static let jobsWithPeriods = [
        BesideTheRows(heading: "Experience",
                      rows: ["Nurse, Northgate Hospital", "Ward Assistant, Lakeside Clinic", "Carer, Hillview Home"],
                      right: ["Volunteer 2020 – 2022", "Trainer 2018 – 2020", "Mentor 2016 – 2018"]),
        BesideTheRows(heading: "Berufserfahrung",
                      rows: ["Pflegefachkraft, Klinikum Nord", "Stationshilfe, Seeklinik", "Betreuerin, Haus am Hang"],
                      right: ["Ehrenamt 2020 – heute", "Ausbilderin 2018 – 2020", "Mentorin 2016 – 2018"]),
        BesideTheRows(heading: "Esperienza",
                      rows: ["Infermiera, Ospedale Nord", "Assistente di reparto, Clinica del Lago",
                             "Badante, Casa Collina"],
                      right: ["Volontaria 2020 – oggi", "Formatrice 2018 – 2020", "Tutor 2016 – 2018"]),
        BesideTheRows(heading: "Expérience",
                      rows: ["Infirmière, Hôpital Nord", "Aide-soignante, Clinique du Lac",
                             "Auxiliaire, Maison Colline"],
                      right: ["Bénévole 2020 – aujourd'hui", "Formatrice 2018 – 2020", "Tutrice 2016 – 2018"]),
        BesideTheRows(heading: "Experiencia",
                      rows: ["Enfermera, Hospital Norte", "Auxiliar de planta, Clínica del Lago",
                             "Cuidadora, Casa Colina"],
                      right: ["Voluntaria 2020 – actualidad", "Formadora 2018 – 2020", "Tutora 2016 – 2018"]),
        BesideTheRows(heading: "Experiência",
                      rows: ["Enfermeira, Hospital Norte", "Auxiliar de enfermaria, Clínica do Lago",
                             "Cuidadora, Casa Colina"],
                      right: ["Voluntária 2020 – atual", "Formadora 2018 – 2020", "Tutora 2016 – 2018"]),
    ]

    @Test(
        "On a sparse PDF, roles with periods right of jobs stay apart: no job takes their period or their words",
        arguments: jobsWithPeriods, [false, true]
    )
    func rolesWithPeriodsBesideJobs(section: BesideTheRows, capitals: Bool) async throws {
        let section = section.cased(capitals: capitals)
        let result = try await imported(section)
        let roles = Set(section.right.compactMap { $0.split(separator: " ").first.map(String.init) })
        #expect(!result.cv.experience.isEmpty)
        for job in result.cv.experience {
            let words = [job.role?.value, job.employer?.value, job.location?.value].compactMap { $0 }
                + job.details.map(\.value)
            #expect(job.period == nil, "\(job.role?.value ?? "-") took \(job.period.map { "\($0.value)" } ?? "-")")
            #expect(!words.contains { value in roles.contains { value.contains($0) } }, "\(words)")
        }
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    static let yearsBesideSkills = [
        BesideTheRows(heading: "Skills",
                      rows: ["Project Management", "Data Analysis", "Team Leadership"],
                      right: ["2019", "2020", "2021"]),
        BesideTheRows(heading: "Kenntnisse",
                      rows: ["Projektleitung", "Datenanalyse", "Teamführung"],
                      right: ["seit 2019", "seit 2020", "seit 2021"]),
        BesideTheRows(heading: "Competenze",
                      rows: ["Gestione progetti", "Analisi dei dati", "Guida del gruppo"],
                      right: ["(2019)", "(2020)", "(2021)"]),
        BesideTheRows(heading: "Compétences",
                      rows: ["Gestion de projet", "Analyse des données", "Animation d'équipe"],
                      right: ["mars 2019", "mars 2020", "mars 2021"]),
        BesideTheRows(heading: "Habilidades",
                      rows: ["Gestión de proyectos", "Análisis de datos", "Liderazgo de equipos"],
                      right: ["2019 – actualidad", "2020 – actualidad", "2021 – actualidad"]),
        BesideTheRows(heading: "Competências",
                      rows: ["Gestão de projetos", "Análise de dados", "Liderança de equipas"],
                      right: ["03/2019", "03/2020", "03/2021"]),
    ]

    @Test(
        "On a sparse PDF, dates right of skills are no date column: a skill takes no date, so no date is a skill",
        arguments: yearsBesideSkills, [false, true]
    )
    func datesBesideSkills(section: BesideTheRows, capitals: Bool) async throws {
        let section = section.cased(capitals: capitals)
        let result = try await imported(section)
        #expect(result.cv.skills.map(\.value) == section.rows)
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    static let languagesWithLevels = [
        BesideTheRows(heading: "Languages",
                      rows: ["Italian, mother tongue", "French, very good", "Spanish, good"],
                      right: ["English C1", "German 4/5", "Portuguese A2"]),
        BesideTheRows(heading: "Sprachen",
                      rows: ["Italienisch, Muttersprache", "Französisch, sehr gut", "Spanisch, gut"],
                      right: ["Englisch C1", "Deutsch 4/5", "Portugiesisch A2"]),
        BesideTheRows(heading: "Lingue",
                      rows: ["Italiano, madrelingua", "Francese, ottimo", "Spagnolo, buono"],
                      right: ["Inglese C1", "Tedesco 4/5", "Portoghese A2"]),
        BesideTheRows(heading: "Langues",
                      rows: ["Italien, langue maternelle", "Anglais, très bien", "Espagnol, bien"],
                      right: ["Allemand C1", "Portugais 4/5", "Russe A2"]),
        BesideTheRows(heading: "Idiomas",
                      rows: ["Italiano, lengua materna", "Francés, muy bien", "Inglés, bien"],
                      right: ["Alemán C1", "Portugués 4/5", "Ruso A2"]),
        BesideTheRows(heading: "Idiomas",
                      rows: ["Italiano, língua materna", "Francês, muito bom", "Espanhol, bom"],
                      right: ["Inglês C1", "Alemão 4/5", "Russo A2"]),
    ]

    @Test(
        "On a sparse PDF, languages with levels in letters and numbers on the right leave the left languages whole",
        arguments: languagesWithLevels, [false, true]
    )
    func languagesWithLevelsInTheRightColumn(section: BesideTheRows, capitals: Bool) async throws {
        let section = section.cased(capitals: capitals)
        let result = try await imported(section)
        let names = result.cv.languages.map(\.name.value)
        #expect(section.rows.allSatisfy { row in names.contains { row.hasPrefix($0) } }, "\(names)")
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    static let datesBesideCertifications = [
        BesideTheRows(heading: "Certifications",
                      rows: ["Advanced Life Support", "Wound Care Specialist", "Infection Control"],
                      right: ["March 2019", "March 2020", "March 2021"]),
        BesideTheRows(heading: "Zertifikate",
                      rows: ["Erweiterte Lebensrettung", "Wundexperte", "Hygienebeauftragte"],
                      right: ["seit 2019", "seit 2020", "seit 2021"]),
        BesideTheRows(heading: "Certificazioni",
                      rows: ["Supporto vitale avanzato", "Esperta in lesioni cutanee", "Controllo delle infezioni"],
                      right: ["2019 – oggi", "2020 – oggi", "2021 – oggi"]),
        BesideTheRows(heading: "Certifications",
                      rows: ["Réanimation avancée", "Soins des plaies", "Contrôle des infections"],
                      right: ["(2019)", "(2020)", "(2021)"]),
        BesideTheRows(heading: "Certificaciones",
                      rows: ["Soporte vital avanzado", "Cuidado de heridas", "Control de infecciones"],
                      right: ["03/2019", "05/2020", "09/2021"]),
        BesideTheRows(heading: "Certificações",
                      rows: ["Suporte avançado de vida", "Tratamento de feridas", "Controlo de infeções"],
                      right: ["março 2019", "abril 2020", "maio 2021"]),
    ]

    @Test(
        "On a sparse PDF, dates alone right of certifications, in any form, are their date column: each takes its year",
        arguments: datesBesideCertifications, [false, true]
    )
    func datesAloneBesideCertifications(section: BesideTheRows, capitals: Bool) async throws {
        let section = section.cased(capitals: capitals)
        let result = try await imported(section)
        #expect(result.cv.certifications.map(\.name.value) == section.rows)
        #expect(result.cv.certifications.map { $0.year?.value } == [2019, 2020, 2021])
        #expect(result.unplaced.isEmpty, "\(result.unplaced.map(\.text))")
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    static let periodsBesideJobs = [
        BesideTheRows(heading: "Experience",
                      rows: ["Nurse, Northgate Hospital", "Ward Assistant, Lakeside Clinic", "Carer, Hillview Home"],
                      right: ["2019 – present", "2017 – 2019", "2015 – 2017"]),
        BesideTheRows(heading: "Berufserfahrung",
                      rows: ["Pflegefachkraft, Klinikum Nord", "Stationshilfe, Seeklinik", "Betreuerin, Haus am Hang"],
                      right: ["2019 – heute", "03/2017 – 05/2019", "2015 – 2017"]),
        BesideTheRows(heading: "Esperienza",
                      rows: ["Infermiera, Ospedale Nord", "Assistente di reparto, Clinica del Lago",
                             "Badante, Casa Collina"],
                      right: ["2019 – oggi", "marzo 2017 – maggio 2019", "2015 – 2017"]),
        BesideTheRows(heading: "Expérience",
                      rows: ["Infirmière, Hôpital Nord", "Aide-soignante, Clinique du Lac",
                             "Auxiliaire, Maison Colline"],
                      right: ["2019 – aujourd'hui", "2017 – 2019", "(2015 – 2017)"]),
        BesideTheRows(heading: "Experiencia",
                      rows: ["Enfermera, Hospital Norte", "Auxiliar de planta, Clínica del Lago",
                             "Cuidadora, Casa Colina"],
                      right: ["desde 2019", "2017 – 2019", "2015 – 2017"]),
        BesideTheRows(heading: "Experiência",
                      rows: ["Enfermeira, Hospital Norte", "Auxiliar de enfermaria, Clínica do Lago",
                             "Cuidadora, Casa Colina"],
                      right: ["2019 – atual", "2017 – 2019", "2015 – 2017"]),
    ]

    @Test(
        "On a sparse PDF, periods alone right of jobs are their date column: each job takes its own, an open one too",
        arguments: periodsBesideJobs, [false, true]
    )
    func periodsAloneBesideJobs(section: BesideTheRows, capitals: Bool) async throws {
        let section = section.cased(capitals: capitals)
        let result = try await imported(section)
        #expect(result.cv.experience.map { $0.period?.value.start.year } == [2019, 2017, 2015])
        #expect(result.cv.experience.first?.period?.value.end == .current)
        #expect(result.unplaced.isEmpty, "\(result.unplaced.map(\.text))")
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    @Test("In a PDF, two rows of contacts beside a name in large letters stay two rows (#1052)")
    func contactsBesideALargeName() async throws {
        let result = try await importedPDF { sketch in
            sketch.put("Anna Weber", x: 70, y: 30, size: 30, bold: true)
            sketch.put("anna.weber@example.com", x: 420.2, y: 33, size: 10)
            // Starts left of the address over it, by the ink of its first letter
            sketch.put("+44 7700 900123", x: 420, y: 48, size: 10)
            sketch.put("Nurse", x: 70, y: 70, size: 13, bold: true)
            sketch.put("12 Mill Lane, Leeds", x: 420, y: 66, size: 10)
            sketch.put("Profile", x: 70, y: 100, size: 12, bold: true)
            sketch.put("Eleven years of nursing in wards and homes, from the first visit to the last report of the day.", x: 70, y: 120, size: 10)
        }
        #expect(result.cv.person.name?.value == "Anna Weber")
        #expect(result.cv.person.title?.value == "Nurse")
        #expect(result.cv.person.email?.value.value == "anna.weber@example.com")
        #expect(result.cv.person.phone?.value.value == "+44 7700 900123")
        #expect(result.cv.person.location?.value == "12 Mill Lane, Leeds")
        #expect(result.unplaced.isEmpty, "\(result.unplaced.map(\.text))")
    }

    @Test(
        "On a sparse PDF, contacts right of the name leave the periods under them a date column: each job takes its own (#1052)",
        arguments: periodsBesideJobs
    )
    func contactsOverTheDateColumn(section: BesideTheRows) async throws {
        let result = try await importedPDF { sketch in
            sketch.put("Anna Weber", x: 70, y: 30, size: 20, bold: true)
            sketch.put("anna.weber@example.com", x: 420, y: 34, size: 10)
            sketch.put("+44 7700 900123", x: 420, y: 50, size: 10)
            sketch.put("12 Mill Lane, Leeds", x: 420, y: 66, size: 10)
            sketch.put(section.heading, x: 70, y: 96, size: 12, bold: true)
            for (index, row) in section.rows.enumerated() {
                sketch.put(row, x: 70, y: 116 + 32 * Double(index), size: 10)
                sketch.put(section.right[index], x: 460, y: 116 + 32 * Double(index), size: 10)
            }
        }
        #expect(result.cv.person.name?.value == "Anna Weber")
        #expect(result.cv.person.email?.value.value == "anna.weber@example.com")
        #expect(result.cv.person.phone?.value.value == "+44 7700 900123")
        #expect(result.cv.person.location?.value == "12 Mill Lane, Leeds")
        #expect(result.cv.experience.map { $0.period?.value.start.year } == [2019, 2017, 2015])
        #expect(result.cv.experience.first?.period?.value.end == .current)
        #expect(result.unplaced.isEmpty, "\(result.unplaced.map(\.text))")
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    static let periodsBesideStudies = [
        BesideTheRows(heading: "Education",
                      rows: ["BSc Nursing, Leipzig University", "Diploma in Care, Northgate College",
                             "High School Diploma, Lakeside School"],
                      right: ["2019 – 2021", "2016 – 2019", "2013 – 2016"]),
        BesideTheRows(heading: "Ausbildung",
                      rows: ["Bachelor Pflege, Universität Leipzig", "Diplom Pflege, Fachschule Nord",
                             "Abitur, Gymnasium am See"],
                      right: ["09/2019 – 07/2021", "2016 – 2019", "2013 – 2016"]),
        BesideTheRows(heading: "Istruzione",
                      rows: ["Laurea in Infermieristica, Università di Bologna",
                             "Diploma di Operatore Sanitario, Istituto Nord", "Diploma di Maturità, Liceo del Lago"],
                      right: ["2019 – 2021", "settembre 2016 – luglio 2019", "2013 – 2016"]),
        BesideTheRows(heading: "Formation",
                      rows: ["Licence en soins infirmiers, Université de Lyon",
                             "Diplôme d'aide-soignante, Institut du Nord", "Baccalauréat, Lycée du Lac"],
                      right: ["2019 – 2021", "2016 – 2019", "(2013 – 2016)"]),
        BesideTheRows(heading: "Formación",
                      rows: ["Grado en Enfermería, Universidad de Sevilla", "Técnico en Cuidados, Instituto Norte",
                             "Bachillerato, Colegio del Lago"],
                      right: ["2019 – 2021", "2016 – 2019", "2013 – 2016"]),
        BesideTheRows(heading: "Formação",
                      rows: ["Licenciatura em Enfermagem, Universidade do Porto",
                             "Curso de Auxiliar de Saúde, Escola Norte", "Ensino Secundário, Escola do Lago"],
                      right: ["2019 – 2021", "2016 – 2019", "2013 – 2016"]),
    ]

    @Test(
        "On a sparse PDF, periods alone right of studies are their date column: each study takes the one on its row",
        arguments: periodsBesideStudies, [false, true]
    )
    func periodsAloneBesideStudies(section: BesideTheRows, capitals: Bool) async throws {
        let section = section.cased(capitals: capitals)
        let result = try await imported(section)
        #expect(result.cv.education.map { $0.period?.value.start.year } == [2019, 2016, 2013])
        #expect(result.unplaced.isEmpty, "\(result.unplaced.map(\.text))")
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    /// A sparse page with three headings of dated sections, a date right of each, and their entries under them.
    struct DatedHeadings: Sendable, CustomTestStringConvertible {
        let jobs: (heading: String, line: String)
        let studies: (heading: String, line: String)
        let certifications: (heading: String, lines: [String])
        var testDescription: String { jobs.heading }
    }

    static let datedHeadings = [
        DatedHeadings(jobs: ("Experience", "2019 – 2023 Nurse, Northgate Hospital"),
                      studies: ("Education", "2012 – 2015 BSc Nursing, Leipzig University"),
                      certifications: ("Certifications", ["Advanced Life Support", "Infection Control"])),
        DatedHeadings(jobs: ("Berufserfahrung", "2019 – 2023 Pflegefachkraft, Klinikum Nord"),
                      studies: ("Ausbildung", "2012 – 2015 Bachelor Pflege, Universität Leipzig"),
                      certifications: ("Zertifikate", ["Erweiterte Lebensrettung", "Hygienebeauftragte"])),
        DatedHeadings(jobs: ("Esperienza", "2019 – 2023 Infermiera, Ospedale Nord"),
                      studies: ("Istruzione", "2012 – 2015 Laurea in Infermieristica, Università di Bologna"),
                      certifications: ("Certificazioni", ["Supporto vitale avanzato", "Controllo delle infezioni"])),
        DatedHeadings(jobs: ("Expérience", "2019 – 2023 Infirmière, Hôpital Nord"),
                      studies: ("Formation", "2012 – 2015 Licence en soins infirmiers, Université de Lyon"),
                      certifications: ("Certifications", ["Réanimation avancée", "Contrôle des infections"])),
        DatedHeadings(jobs: ("Experiencia", "2019 – 2023 Enfermera, Hospital Norte"),
                      studies: ("Formación", "2012 – 2015 Grado en Enfermería, Universidad de Sevilla"),
                      certifications: ("Certificaciones", ["Soporte vital avanzado", "Control de infecciones"])),
        DatedHeadings(jobs: ("Experiência", "2019 – 2023 Enfermeira, Hospital Norte"),
                      studies: ("Formação", "2012 – 2015 Licenciatura em Enfermagem, Universidade do Porto"),
                      certifications: ("Certificações", ["Suporte avançado de vida", "Controlo de infeções"])),
    ]

    @Test(
        "On a sparse PDF, a date beside each dated section's heading is no date column: it dates no entry under it",
        arguments: datedHeadings
    )
    func datesBesideDatedHeadings(page: DatedHeadings) async throws {
        let result = try await importedPDF { sketch in
            sketch.put("Anna Weber", x: 70, y: 30, size: 20, bold: true)
            sketch.put("anna.weber@example.com", x: 70, y: 56, size: 10)
            let sections = [(page.jobs.heading, [page.jobs.line]), (page.studies.heading, [page.studies.line]),
                            (page.certifications.heading, page.certifications.lines)]
            var y = 86.0
            for (index, (heading, lines)) in sections.enumerated() {
                sketch.put(heading, x: 70, y: y, size: 12, bold: true)
                sketch.put("\(2024 - index)", x: 480, y: y, size: 12)
                for line in lines {
                    y += 18
                    sketch.put(line, x: 70, y: y, size: 10)
                }
                y += 26
            }
        }
        #expect(result.cv.experience.map { $0.period?.value.start.year } == [2019])
        #expect(result.cv.education.map { $0.period?.value.start.year } == [2012])
        #expect(result.cv.certifications.map(\.name.value) == page.certifications.lines)
        let years = result.cv.certifications.map { $0.year?.value }
        #expect(result.cv.certifications.allSatisfy { $0.year == nil }, "\(years)")
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    // MARK: A sentence with no certification above it

    static let sentencesFirst = [
        ("Certifications", "Renewed every two years with a practical exam.", ["Advanced Life Support", "Wound Care Specialist"]),
        ("Zertifikate", "Alle zwei Jahre mit einer praktischen Prüfung erneuert.", ["Erweiterte Lebensrettung", "Wundexperte"]),
        ("Certificazioni", "Rinnovata ogni due anni con un esame pratico.", ["Supporto vitale avanzato", "Esperta in lesioni cutanee"]),
    ]

    @Test("A sentence with no certification above it is a certification of its own, to be checked: it may be a description", arguments: sentencesFirst)
    func sentenceWithNoCertificationAbove(heading: String, sentence: String, titles: [String]) throws {
        let result = try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard)
            .importText("Anna Weber\nanna.weber@example.com\n\n\(heading)\n\(sentence)\n" + titles.joined(separator: "\n"))
        #expect(result.cv.certifications.map(\.name.value) == [sentence] + titles)
        #expect(result.cv.certifications.map(\.check) == [.descriptionOrEntryUnsure, nil, nil])
        #expect(checkedCertifications(result) == [.certification(0)])
        #expect(Coverage.lost(result).isEmpty)
    }

    @Test("A sentence with no certification above it that names its issuer after a comma is a certification with its issuer, with nothing to check", arguments: [
        ("Certifications", "Completed the first aid course, Red Cross Academy."),
        ("Zertifikate", "Den Kurs für Erste Hilfe abgeschlossen, Rotkreuz Akademie."),
        ("Certificazioni", "Completato il corso di primo soccorso, Accademia della Croce Rossa."),
    ])
    func sentenceWithItsIssuerFirst(heading: String, sentence: String) throws {
        let result = try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard)
            .importText("Anna Weber\nanna.weber@example.com\n\n\(heading)\n\(sentence)")
        #expect(result.cv.certifications.count == 1)
        #expect(result.cv.certifications.first?.issuer != nil, "\(result.cv.certifications)")
        #expect(checkedCertifications(result).isEmpty)
        #expect(Coverage.lost(result).isEmpty)
    }

    @Test("A title with no certification above it is a certification of its own, with nothing to check", arguments: sentencesFirst)
    func titleWithNoCertificationAbove(heading: String, sentence: String, titles: [String]) throws {
        let result = try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard)
            .importText("Anna Weber\nanna.weber@example.com\n\n\(heading)\n" + titles.joined(separator: "\n"))
        #expect(result.cv.certifications.map(\.name.value) == titles)
        #expect(result.cv.certifications.allSatisfy { $0.check == nil })
        #expect(checkedCertifications(result).isEmpty)
    }

    /// The certifications the review list asks the person to check.
    private func checkedCertifications(_ result: ImportResult) -> [ReviewItem.Field] {
        result.reviewList.map(\.field).filter { field in
            if case .certification = field { return true }
            return false
        }
    }
}
