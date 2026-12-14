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
