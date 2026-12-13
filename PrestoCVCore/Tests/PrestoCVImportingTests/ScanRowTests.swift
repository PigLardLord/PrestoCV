import DiagnosticLogging
import DiagnosticTrace
import Foundation
import Testing
@testable import PrestoCVImporting

extension ScanSketch {
    /// Puts a line of 9.3-point text whose box the recognizer gave from `top`, `height` high: the figures of a recorded
    /// layout, as Vision gives them.
    mutating func put(_ text: String, x: Double, top: Double, height: Double) {
        put(text, x: x, y: top - 9.3 * 0.6 + height / 2, height: height)
    }
}

/// The rows of a scan (#687). A text recognizer reads whole lines, and the height it gives a line, a scan's only size,
/// runs up to twice its text's: a tall box reaches into the line above or below it. Two lines join one row only when
/// they stand side by side, never when one lies over the other in x: a wrong split shows as two lines, a wrong join
/// mixes the words of both from left to right and loses them unseen. The boxes here are those Vision gave in the scans
/// of the corpus that showed each case; every CV here is invented.
@Suite("Grouping the lines of a scan into rows")
struct ScanRowTests {

    private func texts(_ sketch: ScanSketch) throws -> [String] {
        try texts(of: sketch.words)
    }

    private func texts(of words: [ExtractedWord]) throws -> [String] {
        try texts(ofPages: [words])
    }

    private func texts(ofPages pages: [[ExtractedWord]]) throws -> [String] {
        var work = AnalysisWork(budget: ImportLimits.standard.maximumAnalysisSteps)
        let pages = pages.map { ExtractedPage(width: 595, height: 842, words: $0) }
        return try LayoutAnalyzer.analyze(pages, limits: .standard, work: &work).lines.map(\.text)
    }

    /// A line the recognizer read as one word, in the box it gave the line.
    private func line(
        _ text: String, x: Double, y: Double, width: Double, height: Double, number: Int
    ) -> ExtractedWord {
        ExtractedWord(text: text, frame: Rect(x: x, y: y, width: width, height: height), fontSize: height,
                      isBold: false, confidence: 0.9, recognizedLine: number)
    }

    // MARK: Lines over each other stay apart

    /// The German nurse's CV, scanned on grey paper: the box of the job's first bullet reaches half into its dates
    /// above.
    @Test("A tall line under another stays a line of its own: a job's dates over its first bullet")
    func datesOverTheFirstBullet() throws {
        var sketch = ScanSketch()
        sketch.put("Pflegehelfer", x: 54.4, top: 333.4, height: 12.3)
        sketch.put("Pflegedienst Beispiel, Kiel", x: 54.4, top: 347.5, height: 12.3)
        sketch.put("Januar 2012 - Juli 2014", x: 54.4, top: 361.5, height: 10.5)
        sketch.put("• Unterstützung bei der Grundpflege älterer Menschen", x: 59.5, top: 366.5, height: 18.1)
        sketch.put("• Begleitung zu Arztterminen", x: 59.5, top: 383.2, height: 15.9)
        let lines = try texts(sketch)
        #expect(lines == [
            "Pflegehelfer", "Pflegedienst Beispiel, Kiel", "Januar 2012 - Juli 2014",
            "• Unterstützung bei der Grundpflege älterer Menschen", "• Begleitung zu Arztterminen",
        ])
    }

    /// A French CV scanned at 200 dots per inch: the summary's first line is tall, and its last word, wrapped, sits in
    /// it.
    @Test("A wrapped line under a tall line stays a line of its own")
    func wrappedLine() throws {
        var sketch = ScanSketch()
        let first = "Comptable expérimenté dans les PME, rigoureux, habitué aux clôtures mensuelles et"
        sketch.put(first, x: 59.3, top: 147, height: 21.4)
        sketch.put("annuelles.", x: 59.5, top: 163.1, height: 8.8)
        let lines = try texts(sketch)
        #expect(lines == [first, "annuelles."])
    }

    /// The French LinkedIn CV, scanned on grey paper: a line of the summary is so tall that two skills of the sidebar,
    /// one under the other, each share half their height with it.
    @Test("Two lines of the sidebar beside one tall line of the main column stay two lines")
    func sidebarBesideATallLine() throws {
        var sketch = ScanSketch()
        sketch.put("Camille Laurent", x: 224.4, top: 40, height: 26)
        sketch.put("Top Skills", x: 42.1, top: 126.2, height: 12.6)
        sketch.put("JavaScript", x: 40.4, top: 145.7, height: 10.5)
        sketch.put("React", x: 42.1, top: 157.9, height: 10.5)
        sketch.put("PHP", x: 40.4, top: 172, height: 8.8)
        sketch.put("Summary", x: 225.8, top: 124.1, height: 18.7)
        let tall = "Développeuse web depuis six ans, à l'aise sur le front comme sur le back,"
        sketch.put(tall, x: 224.4, top: 147.2, height: 19.5)
        sketch.put("attachée à l'accessibilité des interfaces.", x: 224.5, top: 162.2, height: 14.3)
        let lines = try texts(sketch)
        #expect(lines == [
            "Camille Laurent", "Summary", tall, "attachée à l'accessibilité des interfaces.",
            "Top Skills", "JavaScript", "React", "PHP",
        ])
    }

    /// The first word of a line places the whole line: it may stand clear of a line that the rest of its words run
    /// under.
    @Test("A line whose words run under another line stays apart, though its first word stands clear of it")
    func wholeLinePlacesIt() throws {
        var sketch = ScanSketch()
        sketch.put("2012 - 2014", x: 300, top: 100, height: 10)
        // The dates run from 300 to 344.45; the line's first word ends at 235.8, its last at 336.05
        sketch.put("Pflegedienst Beispiel, Kiel-Gaarden", x: 180, top: 102, height: 18)
        let lines = try texts(sketch)
        #expect(lines == ["2012 - 2014", "Pflegedienst Beispiel, Kiel-Gaarden"])
    }

    /// A mark the recognizer read as a line of its own, where it overlaps a taller line by less than the reach allowed
    /// beside a line: over its start, or inside its end, it lies over that line, not beside it.
    @Test("A mark read as a line of its own over the start or inside the end of a taller line stays apart")
    func markOverATallLine() throws {
        var start = ScanSketch()
        start.put("Comptable expérimenté", x: 59.5, top: 147, height: 21.4)
        start.put("•", x: 59.5, top: 150, height: 12)
        let overStart = try texts(start)
        #expect(overStart == ["Comptable expérimenté", "•"])

        var end = ScanSketch()
        end.put("Comptable expérimenté", x: 59.5, top: 147, height: 21.4)
        // The line ends at 153.8: the mark ends 0.35 points inside it, and reaches 5 points into it, within the 6
        // allowed
        end.put("•", x: 148.8, top: 150, height: 12)
        let insideEnd = try texts(end)
        #expect(insideEnd == ["Comptable expérimenté", "•"])
    }

    // MARK: Lines side by side join

    @Test("A line of the sidebar and a tall line of the main column beside it are one row")
    func twoColumns() throws {
        var sketch = ScanSketch()
        sketch.put("JavaScript", x: 40.4, top: 145.7, height: 10.5)
        sketch.put("Développeuse web depuis six ans", x: 224.4, top: 147.2, height: 19.5)
        let lines = try texts(sketch)
        #expect(lines == ["JavaScript\tDéveloppeuse web depuis six ans"])
    }

    /// The middle cell's line, the tallest, comes last from the top: it goes between the two lines beside it.
    @Test("The cells of a table's row are one row, a cell between two others included")
    func tableRow() throws {
        var sketch = ScanSketch()
        sketch.put("2012 - 2014", x: 54, top: 200, height: 10.5)
        sketch.put("Pflegehelfer, Pflegedienst Beispiel", x: 150, top: 202, height: 16)
        sketch.put("Kiel", x: 450, top: 199, height: 9)
        let lines = try texts(sketch)
        #expect(lines == ["2012 - 2014\tPflegehelfer, Pflegedienst Beispiel\tKiel"])
    }

    /// As Vision read an English rail CV: the heading's own line ends 1.8 points inside the text's.
    @Test("A heading read as a line of its own, its box reaching into the text beside it, is in that text's row")
    func headingBesideItsText() throws {
        var sketch = ScanSketch()
        sketch.put("Languages", x: 146.15, top: 361.5, height: 8.8)
        sketch.put("English - native", x: 186.2, top: 359.8, height: 10.5)
        let lines = try texts(sketch)
        #expect(lines == ["Languages English - native"])
    }

    /// Lines 10 and 12 points high may reach 5 points into each other: Vision's box of a line takes in a point or two
    /// of the gap beside it.
    @Test("Lines side by side join when one reaches at most half the smaller height into the other; not further")
    func reachIntoTheNextLine() throws {
        func page(reach: Double) -> ScanSketch {
            var sketch = ScanSketch()
            sketch.put("Experience", x: 130, top: 168, height: 10)
            // "Experience" ends at 176.5
            sketch.put("Data Analyst", x: 176.5 - reach, top: 168, height: 12)
            return sketch
        }
        let within = try texts(page(reach: 4.9))
        #expect(within == ["Experience Data Analyst"])
        let beyond = try texts(page(reach: 5.1))
        #expect(beyond == ["Experience", "Data Analyst"])
    }

    // MARK: Lines a recognizer read whole, and words of a text layer

    /// Vision spreads the boxes of a line's words evenly, and a box may reach into the next word's.
    @Test("The words of a line the recognizer read stay one line, however their boxes overlap")
    func wordsOfOneLine() throws {
        let words = [("Interests", 186.0, 44.0), ("Hiking,", 228.5, 34.0), ("Chess", 261, 27.0)].map { text, x, width in
            ExtractedWord(text: text, frame: Rect(x: x, y: 300, width: width, height: 16), fontSize: 16, isBold: false,
                          confidence: 0.6, recognizedLine: 7)
        }
        var work = AnalysisWork(budget: ImportLimits.standard.maximumAnalysisSteps)
        let page = ExtractedPage(width: 595, height: 842, words: words)
        let lines = try LayoutAnalyzer.analyze([page], limits: .standard, work: &work).lines.map(\.text)
        #expect(lines == ["Interests Hiking, Chess"])
    }

    /// A text layer's boxes are the font's, never taller than its text: its words are grouped by their height alone.
    @Test("A text layer's words join by height alone: a word drawn twice, as some PDFs draw bold, stays one line")
    func textLayerByHeight() throws {
        var sketch = PageSketch()
        sketch.put("Experience", x: 50, y: 100, size: 12, bold: true)
        sketch.put("Experience", x: 50.4, y: 100.2, size: 12, bold: true)
        var work = AnalysisWork(budget: ImportLimits.standard.maximumAnalysisSteps)
        let lines = try LayoutAnalyzer.analyze([sketch.page], limits: .standard, work: &work).lines.map(\.text)
        #expect(lines == ["Experience Experience"])
    }

    /// A page is read by the recognizer or holds its text, never both today; were a page to hold both, a word the
    /// recognizer read would still not join a line of a text layer, nor one of a text layer a line it read.
    @Test("Words a recognizer read and words of a text layer never join one line")
    func recognizedAndTextLayerStayApart() throws {
        func word(_ text: String, x: Double, line: Int?) -> ExtractedWord {
            ExtractedWord(text: text, frame: Rect(x: x, y: 100, width: 40, height: 10), fontSize: 10, isBold: false,
                          confidence: line.map { _ in 0.9 }, recognizedLine: line)
        }
        func lines(_ words: [ExtractedWord]) throws -> [String] {
            var work = AnalysisWork(budget: ImportLimits.standard.maximumAnalysisSteps)
            let page = ExtractedPage(width: 595, height: 842, words: words)
            return try LayoutAnalyzer.analyze([page], limits: .standard, work: &work).lines.map(\.text)
        }
        let textLayerThenRecognized = try lines([word("Layer", x: 50, line: nil), word("Read", x: 200, line: 0)])
        #expect(textLayerThenRecognized == ["Layer", "Read"])
        let recognizedThenTextLayer = try lines([word("Read", x: 50, line: 0), word("Layer", x: 200, line: nil)])
        #expect(recognizedThenTextLayer == ["Read", "Layer"])
    }

    /// Two skills, the second indented less, their tall boxes sharing 12 points of height and 15 of width: they are not
    /// side by side, so they keep the order of the page, top down.
    @Test("Stacked lines whose boxes overlap in both directions keep their order, however far one reaches into the other")
    func stackedIndentedLines() throws {
        let lines = try texts(of: [
            line("JavaScript", x: 60, y: 100, width: 100, height: 20, number: 0),
            line("SQL", x: 54, y: 108, width: 21, height: 20, number: 1),
        ])
        #expect(lines == ["JavaScript", "SQL"])
    }

    // MARK: Reading order

    /// The recognizer grows a line's box around its text, so the box keeps the text's middle: a short heading, its box
    /// ending 6 points into the taller text beside it, has the text's middle, and the text's box starts above it.
    @Test("A short rail heading centred on the taller text beside it, its box reaching into it, is read first",
          arguments: [("Skills", 28.0, "Swift, Python, SQL"), ("Hobby", 23.25, "Vela, scacchi")])
    func shortRailHeading(heading: String, width: Double, text: String) throws {
        let lines = try texts(of: [
            line(heading, x: 156 - width, y: 200, width: width, height: 9.3, number: 0),
            line(text, x: 150, y: 198.65, width: 100, height: 12, number: 1),
        ])
        #expect(lines == [heading, text])
    }

    /// The text's box, more than twice as tall as its text, starts above the heading's, and its middle lies 2.55 points
    /// lower than the heading's: the heading stands in the text's row.
    @Test("A heading beside a text whose taller box starts above it, the text's middle a little lower, is read first")
    func headingAboveATallerTextBox() throws {
        let lines = try texts(of: [
            line("Berufserfahrung", x: 86.25, y: 200, width: 69.75, height: 9.3, number: 0),
            line("Pflegehelfer Kiel 2012", x: 150, y: 196.5, width: 100, height: 21.4, number: 1),
        ])
        #expect(lines == ["Berufserfahrung", "Pflegehelfer Kiel 2012"])
    }

    /// The two stacked skills with a taller text box beside them, centred between them.
    @Test("Stacked indented lines keep their order beside a tall box that reaches both")
    func stackedLinesBesideATallBox() throws {
        let lines = try texts(of: [
            line("JavaScript", x: 60, y: 90, width: 100, height: 20, number: 0),
            line("SQL", x: 54, y: 98, width: 21, height: 20, number: 1),
            line("Tableau de compétences", x: 150, y: 84, width: 100, height: 40, number: 2),
        ])
        let javaScript = lines.firstIndex { $0.contains("JavaScript") }
        let sql = lines.firstIndex { $0.contains("SQL") }
        #expect(javaScript != nil && sql != nil)
        #expect(javaScript.flatMap { first in sql.map { first <= $0 } } == true)
    }

    /// Three one-word skills under each other, their boxes twice as tall as the text and overlapping half the next,
    /// each indented differently: their middles stand a line apart, so they are three rows, top down.
    @Test("A list of short lines one under another, their boxes overlapping, keeps its order whatever their indents")
    func shortLinesUnderEachOther() throws {
        let lines = try texts(of: [
            line("C", x: 58, y: 100, width: 4.7, height: 19, number: 0),
            line("Go", x: 54, y: 112.5, width: 9.3, height: 19, number: 1),
            line("R", x: 56, y: 125, width: 4.7, height: 19, number: 2),
        ])
        #expect(lines == ["C", "Go", "R"])
    }

    /// The dates of a job, under its role and starting left of it, in a box that reaches 6 points up into the role's.
    @Test("A date line under a role, its box reaching into the role's, stays under it")
    func datesUnderTheRole() throws {
        let lines = try texts(of: [
            line("Pflegehelfer", x: 54.4, y: 333.4, width: 56, height: 12.3, number: 0),
            line("Januar 2012 - Juli 2014", x: 50, y: 339.7, width: 104, height: 18, number: 1),
        ])
        #expect(lines == ["Pflegehelfer", "Januar 2012 - Juli 2014"])
    }

    /// Three lines over each other, each starting further left, and a rail heading beside its taller text: the three
    /// keep the order of their tops, and the heading goes before its text, however the recognizer returns the words.
    @Test("The reading order does not depend on the order the words arrive in")
    func orderOfArrival() throws {
        let words = [
            line("Alpha", x: 70, y: 96, width: 200, height: 8, number: 0),
            line("Beta", x: 60, y: 97.5, width: 200, height: 8, number: 1),
            line("Gamma", x: 50, y: 99, width: 200, height: 8, number: 2),
            line("Skills", x: 128, y: 300, width: 28, height: 9.3, number: 3),
            line("Swift, Python, SQL", x: 150, y: 298.65, width: 100, height: 12, number: 4),
        ]
        var orders: Set<[String]> = []
        for order in Self.permutations(of: Array(words.indices)) {
            orders.insert(try texts(of: order.map { words[$0] }))
        }
        #expect(orders == [["Alpha", "Beta", "Gamma", "Skills", "Swift, Python, SQL"]], "one reading")
    }

    // MARK: A heading and the line beside it

    /// The geometry of a short rail heading beside its taller text, with a word that is no heading in its place.
    @Test("A line that is no heading, in a rail heading's place beside a taller text, keeps the order of their tops")
    func noHeadingBesideATallerText() throws {
        let lines = try texts(of: [
            line("Nimbus", x: 128, y: 200, width: 28, height: 9.3, number: 0),
            line("Swift, Python, SQL", x: 150, y: 198.65, width: 100, height: 12, number: 1),
        ])
        #expect(lines == ["Swift, Python, SQL", "Nimbus"])
    }

    /// A heading stands beside a line when its middle lies left of where the line starts: a point either side of the
    /// text's start at 150, the box reaching 13 or 15 points into it; and a heading's word under a skill indented
    /// further, reaching 22 of its 28 points under it.
    @Test("A heading goes before the line beside it only when its middle lies left of where that line starts")
    func headingMiddleLeftOfTheLine() throws {
        let text = line("Swift, Python, SQL", x: 150, y: 198.65, width: 100, height: 12, number: 1)
        let pointLeft = try texts(of: [line("Skills", x: 135, y: 200, width: 28, height: 9.3, number: 0), text])
        #expect(pointLeft == ["Skills", "Swift, Python, SQL"])
        let pointRight = try texts(of: [line("Skills", x: 137, y: 200, width: 28, height: 9.3, number: 0), text])
        #expect(pointRight == ["Swift, Python, SQL", "Skills"])
        let under = try texts(of: [
            line("JavaScript", x: 60, y: 100, width: 100, height: 20, number: 0),
            line("Skills", x: 54, y: 108, width: 28, height: 9.3, number: 1),
        ])
        #expect(under == ["JavaScript", "Skills"])
    }

    /// The heading 4.5 or 4.8 points lower than the text beside it, either side of half the heading's height of 9.3;
    /// and a heading at the top of a text box 40 points high, its middle 5.35 points above the text's.
    @Test("A heading goes before the line beside it only when its middle lies at most half the smaller height lower")
    func headingLowerThanTheLine() throws {
        let text = line("Swift, Python, SQL", x: 150, y: 198.65, width: 100, height: 12, number: 1)
        let within = try texts(of: [line("Skills", x: 128, y: 204.5, width: 28, height: 9.3, number: 0), text])
        #expect(within == ["Skills", "Swift, Python, SQL"])
        let beyond = try texts(of: [line("Skills", x: 128, y: 204.8, width: 28, height: 9.3, number: 0), text])
        #expect(beyond == ["Swift, Python, SQL", "Skills"])
        let higher = try texts(of: [
            line("Skills", x: 128, y: 200, width: 28, height: 9.3, number: 0),
            line("Swift, Python, SQL", x: 150, y: 190, width: 100, height: 40, number: 1),
        ])
        #expect(higher == ["Skills", "Swift, Python, SQL"])
    }

    /// As Vision read a German CV photographed with a camera: each heading on a line of its own at the left margin,
    /// above its section, its middle left of where the lines of the section before start and 28 points under the last.
    @Test("A heading above its section stays under the last line of the section before, in the column beside it")
    func headingsAboveTheirSections() throws {
        let lines = try texts(of: [
            line("09/2015-02/2019", x: 54.25, y: 306.91, width: 87.5, height: 10.52, number: 0),
            line("Elektrikerin", x: 199.48, y: 306.81, width: 56.03, height: 10.71, number: 1),
            line("Beispiel Elektro AG, Dresden", x: 197.75, y: 320.94, width: 127.75, height: 8.77, number: 2),
            line("Wartung von Schaltanlagen", x: 204.75, y: 333.21, width: 201.25, height: 12.28, number: 3),
            line("Ausbildung", x: 55.98, y: 361.15, width: 71.79, height: 12.53, number: 4),
            line("09/2012-07/2015", x: 54.25, y: 389.33, width: 87.5, height: 10.52, number: 5),
            line("Ausbildung zur Elektronikerin", x: 197.75, y: 389.33, width: 306.25, height: 10.52, number: 6),
            line("Berufsschule Leipzig, Leipzig", x: 197.62, y: 401.51, width: 133.26, height: 13.19, number: 7),
            line("Kenntnisse", x: 56, y: 427.92, width: 71.75, height: 12.28, number: 8),
        ])
        #expect(lines == [
            "09/2015-02/2019\tElektrikerin", "Beispiel Elektro AG, Dresden", "Wartung von Schaltanlagen", "Ausbildung",
            "09/2012-07/2015\tAusbildung zur Elektronikerin", "Berufsschule Leipzig, Leipzig", "Kenntnisse",
        ])
    }

    /// The heading at the top of the second page, its box above the text beside it, follows the last line of the first
    /// page, whose middle lies far below it.
    @Test("A heading at the top of a page stays after the last line of the page before")
    func headingAtTheTopOfAPage() throws {
        let lines = try texts(ofPages: [
            [line("Grundpflege und Dokumentation der Pflege.", x: 150, y: 700, width: 200, height: 12, number: 0)],
            [
                line("Ausbildung", x: 96.25, y: 80, width: 60, height: 12, number: 0),
                line("Pflegeschule Beispiel, Kiel", x: 150, y: 81.35, width: 120, height: 9.3, number: 1),
            ],
        ])
        #expect(lines == ["Grundpflege und Dokumentation der Pflege.", "Ausbildung", "Pflegeschule Beispiel, Kiel"])
    }

    private static func permutations(of values: [Int]) -> [[Int]] {
        guard let first = values.first else { return [[]] }
        return permutations(of: Array(values.dropFirst())).flatMap { rest in
            (0...rest.count).map { place in
                var order = rest
                order.insert(first, at: place)
                return order
            }
        }
    }

    // MARK: Through the import

    /// A rail heading whose box reaches 6 points into the text beside it, more than half its own height of 9.3: the two
    /// are now two lines, and the section must still be read as the experience it heads.
    @Test("A rail heading whose box reaches more than half into its text line still heads its section",
          arguments: [("tops aligned", 200.0), ("centres aligned", 198.65), ("bottoms aligned", 197.3)])
    func tallHeadingBoxStillHeadsItsSection(boxes: String, textTop: Double) async throws {
        var sketch = ScanSketch()
        sketch.put("Lena Hartmann", x: 54, top: 60, height: 20)
        sketch.put("lena.hartmann@example.com", x: 54, top: 90, height: 10.5)
        // 15 letters at 9.3 points are 69.75 wide: the box ends 6 points into the text that starts at 150
        sketch.put("Berufserfahrung", x: 86.25, top: 200, height: 9.3)
        sketch.put("Pflegehelfer Kiel 2012", x: 150, top: textTop, height: 12)
        let lines = try texts(sketch).suffix(2)
        #expect(lines == ["Berufserfahrung", "Pflegehelfer Kiel 2012"], "two lines, the heading first")
        let blank = [ExtractedPage(width: 595, height: 842, words: [])]
        let result = try await ImportCV(
            pdfReader: ScriptedPDFReader(layout: .pages(blank)),
            textRecognizer: ScriptedRecognizer(layout: .pages([sketch.page])),
            limits: .standard, archiveLimits: .standard, logger: SilentLogger(), clock: ContinuousClock(),
            tracer: NoTracer()
        ).importPDF(Data([1]))
        let roles = result.cv.experience.map { $0.role?.value }
        #expect(roles == ["Pflegehelfer Kiel"], "\(boxes): \(result.cv.experience) \(result.unplaced)")
    }

    // MARK: Bounds

    /// A row's lines are kept in order across the page: a line takes its place by a binary search, and one that goes in
    /// before others is charged a step for each line it moves.
    @Test("A row of many lines side by side takes the steps of a sort; lines that each go in first pay for it")
    func manyLinesInOneRow() throws {
        func row(_ count: Int, leftward: Bool) -> ExtractedPage {
            let words = (0..<count).map { index in
                let x = 10 + Double(leftward ? count - index : index) / 10
                return ExtractedWord(
                    text: "a", frame: Rect(x: x, y: 100 + Double(index) / 1_000, width: 0.05, height: 10),
                    fontSize: 10, isBold: false, confidence: 0.9, recognizedLine: index
                )
            }
            return ExtractedPage(width: 595, height: 842, words: words)
        }
        let count = 5_000
        let budget = 16 * AnalysisWork.sortSteps(count)
        let limits = ImportLimits(
            maximumPDFBytes: 1_000_000, maximumPages: 10, maximumCharacters: 100_000,
            maximumWords: 20_000, maximumLines: 2_000, maximumCells: 4_000, maximumAnalysisSteps: budget
        )
        var work = AnalysisWork(budget: budget)
        let analysis = try LayoutAnalyzer.analyze([row(count, leftward: false)], limits: limits, work: &work)
        #expect(analysis.lines.count == 1)
        // Each goes in before all the others: the square of the lines, past the budget
        var leftward = AnalysisWork(budget: budget)
        #expect(throws: LimitReached(.steps)) {
            try LayoutAnalyzer.analyze([row(count, leftward: true)], limits: limits, work: &leftward)
        }
    }
}
