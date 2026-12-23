import Foundation
import Testing

// MARK: - The stops of the screen walk in the documents

/// The documents name stops of the screen walk where a picture of the walk proves a change: the section "The screen
/// walk" of `docs/ci.md`, and the recipes of `docs/design/design-system.md` that end with a look at the screens. A name
/// that is no stop points at a picture no walk takes, so every word of the documents that has the shape of a stop's
/// name (two digits, a letter, then words joined by hyphens, as `03b-editor-scroll-06`) is a stop of the walk file: a
/// name it writes in `shot("…")` or after `as:`, or one of its numbered stops, a start and two digits
/// (`String(format: "03b-editor-scroll-%02d", page)`). A name may carry `-ax`, the accessibility size, whose stop is
/// then the name without it, and a picture's device and appearance after that (`05c-look-sheet-ax-iphone-dark`).
@Suite("The stops of the screen walk that the documents cite")
struct ScreenWalkDocsTests {

    // MARK: - The rule

    private static let walkFile = "PrestoCVNextUITests/ScreenWalkUITests.swift"
    private static let walkSection = "docs/ci.md"
    private static let walkHeading = "The screen walk"

    /// The documents read: every Markdown file under docs/ and the guide for contributors
    private static let knownDocuments = ["docs/ci.md", "docs/design/design-system.md", "CONTRIBUTING.md"]

    /// The documents that cite stops once the walk is described: at least one of them does
    private static let knownCiting: Set<String> = ["docs/ci.md", "docs/design/design-system.md"]

    /// The stops the walk file writes: the names it shoots, and the starts of its numbered stops
    struct Stops: Equatable {
        var names: Set<String>
        var numbered: Set<String>
    }

    /// The words of `text` that have the shape of a stop's name, in their order: a letter, a digit or a hyphen right
    /// before or after one makes it part of another word.
    static func citations(in text: String) -> [String] {
        text.matches(of: /[0-9]{2}[a-z]-[a-z0-9]+(?:-[a-z0-9]+)*/).compactMap { match in
            let range = match.range
            let before = range.lowerBound == text.startIndex ? nil : text[text.index(before: range.lowerBound)]
            let after = range.upperBound == text.endIndex ? nil : text[range.upperBound]
            let joins = [before, after].contains { $0.map(Self.isWordPart) ?? false }
            return joins ? nil : String(match.output)
        }
    }

    private static func isWordPart(_ character: Character) -> Bool {
        character == "-" || (character.isASCII && (character.isLetter || character.isNumber))
    }

    /// Whether `name`, the whole of it, has the shape of a stop's name
    static func hasStopShape(_ name: String) -> Bool {
        name.wholeMatch(of: /[0-9]{2}[a-z]-[a-z0-9]+(?:-[a-z0-9]+)*/) != nil
    }

    /// The stops of the walk file `source`, read from its code without its comments. A word boundary is one between a
    /// word's character and another, as in most engines: Unicode's own puts none in `app.shot`.
    static func stops(in source: String) -> Stops {
        let code = SwiftCode(source).code.joined(separator: "\n")
        let numbered = code.matches(of: /\bshot\(\s*String\(format:\s*"([^"\\%]*)%02d"/.wordBoundaryKind(.simple))
            .map { String($0.output.1) }
        return Stops(
            names: Set(shotNames(in: source).filter(hasStopShape)),
            numbered: Set(numbered.filter { $0.hasSuffix("-") && hasStopShape(String($0.dropLast())) }))
    }

    /// Every name the walk file `source` shoots under, in its order and whatever its shape, for the check on the shape
    static func shotNames(in source: String) -> [String] {
        let code = SwiftCode(source).code.joined(separator: "\n")
        return code.matches(of: /\b(?:shot\(\s*|as:\s*)"([^"\\]*)"/.wordBoundaryKind(.simple))
            .map { String($0.output.1) }
    }

    /// What is wrong with `cited`, a word of a document with the shape of a stop's name, or nil when it names a stop of
    /// `stops` or a picture of one
    static func problem(with cited: String, stops: Stops) -> String? {
        func isStop(_ name: Substring) -> Bool {
            stops.names.contains(String(name)) || stops.numbered.contains { start in
                name.hasPrefix(start) && name.dropFirst(start.count).wholeMatch(of: /[0-9]{2}/) != nil
            }
        }
        var name = Substring(cited)
        if isStop(name) { return nil }
        for ending in ["-light", "-dark"] where name.hasSuffix(ending) { name = name.dropLast(ending.count) }
        for ending in ["-iphone", "-ipad"] where name.hasSuffix(ending) { name = name.dropLast(ending.count) }
        guard name.hasSuffix("-ax") else {
            return isStop(name) ? nil : "`\(cited)` is no stop of the walk"
        }
        let base = name.dropLast("-ax".count)
        return isStop(base) ? nil : "`\(cited)` is the accessibility size of `\(base)`, which is no stop of the walk"
    }

    /// Whether `markdown` has the heading "The screen walk", of any level, outside fenced code
    static func hasWalkSection(_ markdown: String) -> Bool {
        let lines = MarkdownText.lines(of: markdown)
        let fenced = MarkdownText.fencedLines(in: lines)
        return lines.indices.contains { index in
            !fenced[index] && MarkdownText.headingLevel(of: lines[index]) != nil
                && headingText(lines[index]) == walkHeading
        }
    }

    /// The text of a heading's line, without its hashes and the spaces around it
    static func headingText(_ line: Substring) -> String {
        var text: Substring = line.drop(while: { $0 == " " })
        text = text.drop(while: { $0 == "#" })
        text = text.drop(while: { $0 == " " || $0 == "\t" })
        while let last = text.last, last == "#" || last == " " || last == "\t" { text = text.dropLast() }
        return String(text)
    }

    private static func documents() throws -> [String] {
        try Repository.presentFiles().filter {
            ($0.hasPrefix("docs/") && MarkdownText.isMarkdown($0)) || $0 == "CONTRIBUTING.md"
        }
    }

    /// Each document with the words in it that have the shape of a stop's name
    private static func cited() throws -> [(path: String, words: [String])] {
        try documents().compactMap { path in
            let words = citations(in: try Repository.text(path))
            return words.isEmpty ? nil : (path, words)
        }
    }

    // MARK: - Tests

    @Test("the check reads every document under docs/ and the guide for contributors")
    func checkReadsTheDocuments() throws {
        let documents = try Self.documents()

        #expect(Set(Self.knownDocuments).isSubset(of: Set(documents)), "The documents found: \(documents)")
    }

    @Test("the check reads the stops of the walk file: the names it shoots and its numbered stops")
    func checkReadsTheStops() throws {
        let stops = Self.stops(in: try Repository.text(Self.walkFile))

        #expect(stops.names.count >= 70, "Only \(stops.names.count) stops read from \(Self.walkFile)")
        #expect(stops.names.isSuperset(of: [
            "01a-firstrun", "03e-editor-skill-level-menu", "05d-export-all-designs", "08a-launch-failed",
        ]))
        #expect(stops.numbered == ["03b-editor-scroll-", "05b-export-lower-"])
    }

    @Test("every name the walk shoots under has the shape the documents are read for")
    func everyStopHasTheShape() throws {
        let names = Self.shotNames(in: try Repository.text(Self.walkFile))
        let unshaped = names.filter { !Self.hasStopShape($0) }

        #expect(names.count >= 70, "Only \(names.count) names read from \(Self.walkFile)")
        #expect(unshaped.isEmpty, "Stops whose names the documents would not be read for: \(unshaped)")
    }

    @Test("every stop name the documents cite is a stop of the walk")
    func citedStopsAreStops() throws {
        let stops = Self.stops(in: try Repository.text(Self.walkFile))
        let problems = try Self.cited().flatMap { document in
            document.words.compactMap { Self.problem(with: $0, stops: stops) }.map { "\(document.path): \($0)" }
        }

        #expect(problems.isEmpty, "\(problems)")
    }

    /// The section "The screen walk" of docs/ci.md describes the walk, and the stops are found where they are known to
    /// be cited, in docs/ci.md or docs/design/design-system.md: a reading that picks no citation, or a section that lost
    /// its heading, would let `citedStopsAreStops` pass with nothing to check.
    @Test("docs/ci.md describes the walk, and the stops are read where the documents are known to cite them")
    func theCitationsAreFound() throws {
        let described = Self.hasWalkSection(try Repository.text(Self.walkSection))
        let citing = Set(try Self.cited().map(\.path))

        #expect(described, "\(Self.walkSection) has no section \"\(Self.walkHeading)\"")
        #expect(
            !citing.isDisjoint(with: Self.knownCiting), "No stop is read from \(Self.knownCiting.sorted()): \(citing)")
    }

    // MARK: - The readers on text made up for them

    @Test("the words with the shape of a stop's name are read wherever they stand, and no other word")
    func citationsAreRead() {
        let text = """
            See `03b-editor-scroll-06` and 05c-look-sheet-ax, the picture 02a-list-ipad-dark.png, (07a-settings).
            Not 2026-12-18, ADR 0031-let-the-ai-draft, x01a-firstrun, 1a-firstrun, 01A-firstrun or 03b-editor-scroll-NN.
            """

        #expect(Self.citations(in: text) == [
            "03b-editor-scroll-06", "05c-look-sheet-ax", "02a-list-ipad-dark", "07a-settings",
        ])
    }

    @Test("the stops are the names shot, the names after `as:` and the starts of the numbered stops, outside comments")
    func stopsAreRead() {
        let source = #"""
            shot("01a-firstrun")
            shootMenu(level, identifier: "editor.field.skillLevel", as: "03e-editor-skill-level-menu", in: app)
            shot(String(format: "03b-editor-scroll-%02d", page))
            let text = String(decoding: data, as: UTF8.self)
            // shot("09z-commented-out")
            shot("Not a stop")
            """#

        #expect(Self.stops(in: source) == Stops(
            names: ["01a-firstrun", "03e-editor-skill-level-menu"], numbered: ["03b-editor-scroll-"]))
        #expect(Self.shotNames(in: source) == ["01a-firstrun", "03e-editor-skill-level-menu", "Not a stop"])
    }

    @Test("a cited name is a stop, a numbered stop, or the picture of one, at the accessibility size or not")
    func citedNamesAreJudged() {
        let stops = Stops(names: ["05c-look-sheet", "07a-settings"], numbered: ["03b-editor-scroll-"])
        let good = [
            "05c-look-sheet", "05c-look-sheet-ax", "07a-settings-iphone", "07a-settings-ipad-dark",
            "05c-look-sheet-ax-iphone-light",
            "03b-editor-scroll-06", "03b-editor-scroll-16-ax",
        ]
        let bad = [
            "05c-look", "07a-settings-lower", "07a-settings-ax-ax", "03b-editor-scroll-6", "03b-editor-scroll-123",
            "07a-settings-dark-ipad", "09z-gone-ax",
        ]

        #expect(good.filter { Self.problem(with: $0, stops: stops) != nil } == [])
        #expect(bad.filter { Self.problem(with: $0, stops: stops) == nil } == [])
    }

    @Test("the walk's section is a heading outside fenced code, at any level, and not a line that only names it")
    func sectionIsAHeading() {
        #expect(Self.hasWalkSection("# CI\n\n## The screen walk\n\nText.\n"))
        #expect(Self.hasWalkSection("### The screen walk"))
        #expect(!Self.hasWalkSection("See The screen walk below.\n"))
        #expect(!Self.hasWalkSection("```\n## The screen walk\n```\n"))
        #expect(!Self.hasWalkSection("## The screen walks\n"))
    }
}
