import PrestoCVImportingTestSupport
import Testing
@testable import PrestoCVImporting

/// The strict check of a scan's reading (`ScanCorpus.problems`, #686) on a value the CV wraps onto two lines: it passes
/// when the parts stand whole in consecutive recognized lines, and fails when they do not. The CV is the French scan, read
/// as recorded; each case moves or changes the recognizer's words of its name, "Camille Laurent", and asks the check about
/// the name only.
@Suite("The strict check of a scan's reading - a value wrapped onto two lines")
struct ScanCorpusCheckTests {
    private static let id = "scans/fr-camille-linkedin"

    /// The problems with the name when the recognizer read `pages` instead of the recorded words.
    private static func nameProblems(_ change: (inout [ExtractedWord]) -> Void) async throws -> [String] {
        let scan = try #require(try Corpus.scans().first { $0.id == id })
        let result = try await Corpus.importResult(of: scan)
        var pages = try Corpus.pages(at: scan.layout)
        var words = pages[0].words
        change(&words)
        pages[0] = ExtractedPage(width: pages[0].width, height: pages[0].height, words: words)
        return ScanCorpus.problems(ofReading: result, recognized: pages).filter { $0.hasPrefix("person.name") }
    }

    /// The word moved to the end of the recognizer's words, as the recorded order of lines is not the reading order, and
    /// laid at `y` and under or over the first name.
    private static func moveLast(_ text: String, toY y: Double, in words: inout [ExtractedWord], line: Int = 99) {
        guard let index = words.firstIndex(where: { $0.text == text }) else { return }
        let word = words.remove(at: index)
        words.append(ExtractedWord(
            text: word.text, frame: Rect(x: word.frame.x, y: y, width: word.frame.width, height: word.frame.height),
            fontSize: word.fontSize, isBold: word.isBold, confidence: word.confidence, recognizedLine: line
        ))
    }

    private static func renamed(_ text: String, to new: String, in words: inout [ExtractedWord]) {
        guard let index = words.firstIndex(where: { $0.text == text }) else { return }
        let word = words[index]
        words[index] = ExtractedWord(
            text: new, frame: word.frame, fontSize: word.fontSize, isBold: word.isBold, confidence: word.confidence,
            recognizedLine: word.recognizedLine
        )
    }

    @Test("A value read as recorded has no problem")
    func asRecorded() async throws {
        let found = try await Self.nameProblems { _ in }
        #expect(found.isEmpty, "\(found)")
    }

    @Test("A value joined by a space across two consecutive lines passes, whatever the order of the recognizer's words")
    func spaceJoin() async throws {
        // "Laurent" last in the recognizer's order, on its own line right under "Camille": only the lines in place read it
        let found = try await Self.nameProblems { Self.moveLast("Laurent", toY: 41, in: &$0) }
        #expect(found.isEmpty, "\(found)")
    }

    @Test("A value whose parts are on lines that are not consecutive fails")
    func notConsecutive() async throws {
        // Under the last line of the page: lines of the other column lie between the two parts
        let found = try await Self.nameProblems { Self.moveLast("Laurent", toY: 5000, in: &$0) }
        #expect(found.count == 1, "\(found)")
    }

    @Test("A value whose parts are in the wrong order fails")
    func wrongOrder() async throws {
        let found = try await Self.nameProblems { Self.moveLast("Laurent", toY: 39, in: &$0) }
        #expect(found.count == 1, "\(found)")
    }

    @Test("A part that is only the start of a recognized word fails")
    func prefixOfAWord() async throws {
        let found = try await Self.nameProblems { Self.renamed("Laurent", to: "Laurentin", in: &$0) }
        #expect(found.count == 1, "\(found)")
    }

    @Test("A value that adds a character no line has fails")
    func extraCharacter() async throws {
        let found = try await Self.nameProblems { Self.renamed("Laurent", to: "Laure", in: &$0) }
        #expect(found.count == 1, "\(found)")
    }
}
