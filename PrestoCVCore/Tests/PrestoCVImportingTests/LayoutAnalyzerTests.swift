import Testing
@testable import PrestoCVImporting

/// Lays out words as a PDF would: each line of text at a height, its words from an x, in Helvetica-like widths.
struct PageSketch {
    var words: [ExtractedWord] = []
    let width: Double = 595
    let height: Double = 842

    /// Puts a run of words on a line; `size` is the font size.
    mutating func put(_ text: String, x: Double, y: Double, size: Double = 10, bold: Bool = false) {
        var cursor = x
        for word in text.split(separator: " ") {
            let width = Double(word.count) * size * 0.5
            words.append(ExtractedWord(text: String(word), frame: Rect(x: cursor, y: y, width: width, height: size * 1.2), fontSize: size, isBold: bold))
            cursor += width + size * 0.28
        }
    }

    var page: ExtractedPage { ExtractedPage(width: width, height: height, words: words) }
}

@Suite("Analysing the pages of a PDF")
struct LayoutAnalyzerTests {

    private func analyze(_ pages: [ExtractedPage]) throws -> LayoutAnalyzer.Analysis {
        var work = AnalysisWork(budget: ImportLimits.standard.maximumAnalysisSteps)
        return try LayoutAnalyzer.analyze(pages, limits: .standard, work: &work)
    }

    private func texts(_ pages: [ExtractedPage]) throws -> [String] {
        try analyze(pages).lines.map(\.text)
    }

    @Test("Words become lines in the order of the page, whatever order the reader gave them in")
    func lines() throws {
        var sketch = PageSketch()
        sketch.put("Second line", x: 50, y: 120)
        sketch.put("Giulia Bianchi", x: 50, y: 80, size: 20, bold: true)
        var shuffled = sketch.page
        shuffled = ExtractedPage(width: shuffled.width, height: shuffled.height, words: shuffled.words.reversed())
        let analysis = try analyze([shuffled])
        #expect(analysis.lines.map(\.text) == ["Giulia Bianchi", "Second line"])
        #expect(analysis.lines[0].isEmphasized)
        #expect(analysis.lines[0].fontSize == 20)
    }

    @Test("A wide gap inside a line separates cells")
    func cells() throws {
        var sketch = PageSketch()
        sketch.put("Senior iOS Developer", x: 50, y: 100, bold: true)
        sketch.put("Milan, Italy", x: 450, y: 100)
        #expect(try texts([sketch.page]) == ["Senior iOS Developer\tMilan, Italy"])
    }

    /// As Vision read a Europass row (#167): the label and its value are two lines to it, 15.7 points apart, and each
    /// line's height, the only size a scan has, is unsure by a third. One and a half of the larger size would join them.
    @Test("Two lines a text recognizer read side by side are two cells, though their sizes are unsure")
    func recognizedCells() throws {
        func word(_ text: String, _ x: Double, _ width: Double, size: Double, line: Int) -> ExtractedWord {
            ExtractedWord(text: text, frame: Rect(x: x, y: 416, width: width, height: size), fontSize: size, isBold: false,
                          confidence: 0.7, recognizedLine: line)
        }
        func row(label: Int, value: Int) -> ExtractedPage {
            ExtractedPage(width: 595, height: 842, words: [
                word("Date", 140, 22.3, size: 10.53, line: label), word("(da", 163.7, 17.1, size: 10.53, line: label),
                word("-", 182.1, 6.6, size: 10.53, line: label), word("a)", 190, 11.8, size: 10.53, line: label),
                word("2013", 217.5, 24.8, size: 14.89, line: value), word("-", 243.9, 5.4, size: 14.89, line: value),
                word("2016", 250.9, 26.5, size: 14.89, line: value),
            ])
        }
        #expect(try texts([row(label: 3, value: 4)]) == ["Date (da - a)\t2013 - 2016"])
        // Read as one line, the gap is a gap inside a line, as in a PDF's text
        #expect(try texts([row(label: 3, value: 3)]) == ["Date (da - a) 2013 - 2016"])
    }

    /// Two words side by side, `gap` apart, in two sizes, whether or not a recognizer read them as two lines.
    private func pair(gap: Double, lines: (Int, Int)?) -> ExtractedPage {
        func word(_ text: String, _ x: Double, size: Double, line: Int?) -> ExtractedWord {
            ExtractedWord(text: text, frame: Rect(x: x, y: 100, width: 40, height: size), fontSize: size, isBold: false,
                          confidence: lines == nil ? nil : 0.7, recognizedLine: line)
        }
        return ExtractedPage(width: 595, height: 842, words: [
            word("Datum", 100, size: 12, line: lines?.0), word("Beispiel", 140 + gap, size: 14, line: lines?.1),
        ])
    }

    @Test("Two lines a recognizer read with a gap at or below the smaller size stay one cell; wider, they are two")
    func recognizedLinesCloseTogether() throws {
        #expect(try texts([pair(gap: 12, lines: (1, 2))]) == ["Datum Beispiel"])
        #expect(try texts([pair(gap: 13, lines: (1, 2))]) == ["Datum\tBeispiel"])
    }

    @Test("Words with no recognized line keep a cell's gap of one and a half of the larger size")
    func gapOfWordsWithoutALine() throws {
        // 20 is above the smaller size, which would split recognized lines, and below 1.5 x 14
        #expect(try texts([pair(gap: 20, lines: nil)]) == ["Datum Beispiel"])
        #expect(try texts([pair(gap: 22, lines: nil)]) == ["Datum\tBeispiel"])
    }

    @Test("A sidebar is read after the main column, the column with the name first")
    func sidebar() throws {
        var sketch = PageSketch()
        // Sidebar on the left, with lines that do not line up with the main column
        sketch.put("Contact", x: 30, y: 60, size: 12, bold: true)
        sketch.put("giulia@example.com", x: 30, y: 78)
        sketch.put("Top Skills", x: 30, y: 110, size: 12, bold: true)
        sketch.put("Swift", x: 30, y: 128)
        sketch.put("Languages", x: 30, y: 160, size: 12, bold: true)
        sketch.put("Italian (Native)", x: 30, y: 178)
        // Main column on the right
        sketch.put("Giulia Bianchi", x: 220, y: 55, size: 22)
        sketch.put("iOS Developer", x: 220, y: 84)
        sketch.put("Experience", x: 220, y: 120, size: 14, bold: true)
        sketch.put("Acme S.p.A.", x: 220, y: 140, bold: true)
        sketch.put("Senior iOS Developer", x: 220, y: 156)
        let analysis = try analyze([sketch.page])
        #expect(analysis.lines.map(\.text) == [
            "Giulia Bianchi", "iOS Developer", "Experience", "Acme S.p.A.", "Senior iOS Developer",
            "Contact", "giulia@example.com", "Top Skills", "Swift", "Languages", "Italian (Native)",
        ])
        #expect(analysis.lines.map(\.column) == [0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1])
    }

    @Test("A left column of dates is a table: its rows stay rows")
    func lebenslaufTable() throws {
        var sketch = PageSketch()
        sketch.put("Berufserfahrung", x: 50, y: 60, size: 13, bold: true)
        sketch.put("03/2019 – heute", x: 50, y: 90)
        sketch.put("Projektleiterin", x: 180, y: 90, bold: true)
        sketch.put("Beispiel GmbH, Leipzig", x: 180, y: 104)
        sketch.put("09/2015 – 02/2019", x: 50, y: 130)
        sketch.put("Elektrikerin", x: 180, y: 130, bold: true)
        sketch.put("Muster Elektro AG, Dresden", x: 180, y: 144)
        #expect(try texts([sketch.page]) == [
            "Berufserfahrung", "03/2019 – heute\tProjektleiterin", "Beispiel GmbH, Leipzig",
            "09/2015 – 02/2019\tElektrikerin", "Muster Elektro AG, Dresden",
        ])
    }

    @Test("Headers and footers repeated on every page, and page numbers, are left out")
    func repeatedLines() throws {
        var first = PageSketch()
        first.put("Lena Hartmann – Lebenslauf", x: 50, y: 20, size: 8)
        first.put("Berufserfahrung", x: 50, y: 100)
        first.put("Seite 1 von 2", x: 260, y: 810, size: 8)
        var second = PageSketch()
        second.put("Lena Hartmann – Lebenslauf", x: 50, y: 20, size: 8)
        second.put("Ausbildung", x: 50, y: 100)
        second.put("Seite 2 von 2", x: 260, y: 810, size: 8)
        let analysis = try analyze([first.page, second.page])
        #expect(analysis.lines.map(\.text) == ["Berufserfahrung", "Ausbildung"])
        #expect(analysis.leftOut.map(\.reason) == [.repeatedOnPages, .pageNumber, .repeatedOnPages, .pageNumber])
    }

    @Test("A wider gap than between lines is marked, and a list item's text start is kept for its wrapped lines")
    func gapsAndIndents() throws {
        var sketch = PageSketch()
        sketch.put("• Planung von Elektroinstallationen in", x: 50, y: 100)
        sketch.put("Bürogebäuden", x: 50 + 5 + 2.8, y: 113)
        sketch.put("Ausbildung", x: 50, y: 150)
        let analysis = try analyze([sketch.page])
        #expect(analysis.lines.map(\.followsGap) == [false, false, true])
        #expect(analysis.lines[0].textStart == 50 + 5 + 2.8)
    }
}
