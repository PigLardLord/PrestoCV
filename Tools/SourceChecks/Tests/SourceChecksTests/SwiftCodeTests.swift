import Testing
import Foundation

/// The checks that look for a word in code read it through `SwiftCode`: it must show no comment, and lose no code to one.
/// A plain comment and a plain string are pinned by the fixtures of the checks (`PDFReadBackTests`, `ButtonPressTests`).
@Suite("Swift code - the comments out of a source, and no code lost with them")
struct SwiftCodeTests {

    // MARK: - Comments and strings

    /// A name, a small source, and the lines (from 0) of the code that hold the word `hidden`
    static let fixtures: [(String, String, [Int])] = [
        ("code before a line comment", "let hidden = 1 // a", [0]),
        ("code after a block comment of several lines", "/*\n a\n*/ hidden()", [2]),
        ("a block comment inside a block comment", "/* a /* b */ hidden */", []),
        ("code after a block comment inside a block comment", "/* a /* b */ c */ hidden()", [0]),
        ("a line comment mark in a block comment", "/* // */ hidden()", [0]),
        ("a block comment mark in a line comment", "// /*\nhidden()", [1]),
        ("a line comment ended by a carriage return", "// hidden\rhidden()", [1]),
        ("a block comment mark in a string", #"let s = "/*"; hidden()"#, [0]),
        ("a line comment mark after an escaped quote", #"let s = "a \" // b"; hidden()"#, [0]),
        ("a word in an interpolation", #"let s = "\(hidden)""#, [0]),
        ("a string in an interpolation", #"let s = "\(a == "//" ? hidden : b)""#, [0]),
        ("a line comment after a quote in a multi-line string", "let s = \"\"\"\n a \" b\n // hidden\n \"\"\"", [2]),
        ("a line comment mark in a raw string of two hashes", ###"let s = ##"a "# // b"##; hidden()"###, [0]),
        ("a backslash in a raw string", ##"let s = #"a \"# // hidden"##, []),
    ]

    @Test("A word in a comment is not in the code, and a word after a comment or in a string is", arguments: fixtures)
    func hiddenWords(name: String, source: String, lines: [Int]) throws {
        let hidden = try NSRegularExpression(pattern: #"\bhidden\b"#)

        #expect(SwiftCode(source).lines(matching: hidden) == lines, "\(name)")
    }

    // MARK: - The two views and the members

    private static let declarations = """
        struct S {
            let stored = 1
            private let braced = "}"
            var one: Int { stored }
            private func block(a: Int) -> Int {
                let text = "{ \\(a) }"
                return a // }
            }
            /* } */
            init(a: Int) {
                if a > 0 { stored = a }
            }
        }
        """

    @Test("The skeleton blanks the text of a string and the marks of its interpolation, and keeps the code and the columns")
    func skeletonKeepsTheCode() {
        #expect(SwiftCode(#"let s = "a(\(f(b)))""#).skeleton == [#"let s = "    f(b)  ""#])
    }

    @Test("A member runs from its header to the line that closes its braces, whatever a string or a comment holds", arguments: [
        ("let braced", 2..<3), ("func block", 4..<8), ("init(a: ", 9..<12),
    ] as [(String, Range<Int>)])
    func memberRange(header: String, lines: Range<Int>) {
        #expect(SwiftCode(Self.declarations).member(startingWith: header) == lines)
    }

    @Test("A member can be looked for within the lines of another, where a name of the same kind is not the first")
    func memberWithin() throws {
        let code = SwiftCode("struct A {\n    var value = 1\n    struct B {\n        var value: Int {\n            1\n        }\n    }\n}")
        let inner = try #require(code.member(startingWith: "struct B"))

        #expect(code.member(startingWith: "var value") == 1..<2)
        #expect(code.member(startingWith: "var value", within: inner) == 3..<6)
        #expect(code.member(startingWith: "var value", within: 4..<5) == nil)
    }

    @Test("A pattern that runs over a line break is found on the line where it starts, a comment inside it blanked", arguments: [
        ("a\nb\ncall(\n    of: 1)", [2]),
        ("call(of: 1)\ncall(\n of: 2)\ncall(1)", [0, 1]),
        ("call( // of\n of: 1)", [0]),
    ] as [(String, [Int])])
    func patternOverLines(source: String, lines: [Int]) throws {
        let call = try NSRegularExpression(pattern: #"\bcall\s*\(\s*of\b"#)

        #expect(SwiftCode(source).lines(matching: call) == lines)
    }

    @Test("A pattern looked for in the skeleton is not found in the text of a string, and is in an interpolation")
    func patternInTheSkeleton() throws {
        let call = try NSRegularExpression(pattern: #"\bcall\s*\(\s*of\b"#)
        let code = SwiftCode(#"""
        let s = "call(of: 1)"
        call(of: 2)
        let t = "\(call(of: 3))"
        """#)

        #expect(code.lines(matching: call) == [0, 1, 2])
        #expect(code.skeletonLines(matching: call) == [1, 2])
    }
}

/// The readers several checks share: a call's arguments, the lines outside Debug code, a bracket's match,
/// the parameters of a declaration, the blocks of a preview, and the tables of a Markdown document.
@Suite("Swift code - the readers the checks share")
struct SwiftCodeReadersTests {

    @Test("The arguments of a call run from its bracket to the one that closes it, over the brackets inside")
    func argumentsOfACall() throws {
        let text = "Text(a).font(.system(size: 4)).bold()"
        let open = try #require(text.range(of: "font(")).upperBound

        #expect(SwiftCode.arguments(of: text, from: open) == ".system(size: 4)")
    }

    @Test("A Debug block, its #else part and another condition give the lines outside Debug code")
    func linesOutsideDebug() {
        let one = SwiftCode("let a = 1\n#if DEBUG\nlet b = 2\n#endif\nlet c = 3")
        let elsePart = SwiftCode("#if DEBUG\nlet b = 2\n#else\nlet c = 3\n#endif")
        let nested = SwiftCode("#if DEBUG\n#if os(iOS)\nlet b = 2\n#endif\nlet c = 3\n#endif\nlet d = 4")
        let other = SwiftCode("#if os(iOS)\nlet a = 1\n#endif")

        #expect(one.linesOutsideDebug == [0, 4])
        #expect(elsePart.linesOutsideDebug == [3])
        #expect(nested.linesOutsideDebug == [6])
        #expect(other.linesOutsideDebug == [1])
    }

    @Test("The brace or the bracket that closes the one at an index is found over the ones inside it")
    func matchingBracket() throws {
        let text = "f { a { b } c } d"
        let brace = try #require(text.firstIndex(of: "{"))
        let call = "g(a(b), c) e"
        let bracket = try #require(call.firstIndex(of: "("))

        #expect(SwiftCode.matching(brace, in: text).map { text.distance(from: text.startIndex, to: $0) } == 14)
        #expect(SwiftCode.matching(bracket, in: call).map { call.distance(from: call.startIndex, to: $0) } == 9)
        #expect(SwiftCode.matching(text.startIndex, in: text) == nil)
        #expect(SwiftCode.matching(brace, in: "f { a") == nil)
    }

    @Test("The parameters of a declaration are split at the commas of depth zero, with their labels and types")
    func parametersOfADeclaration() {
        let glyph = SwiftCode.parameters(of: "init(_ symbol: Symbol, size: Glyph.Size = .state) {")
        let action = SwiftCode.parameters(of: "init(_ title: LocalizedStringKey, action: @escaping () -> Void, emphasis: ButtonEmphasis)")
        let generic = SwiftCode.parameters(of: "func card<S: ShapeStyle>(fill: S, sizes: [Int: Double] = [:], @ViewBuilder content: () -> V)")

        #expect(glyph.map(\.label) == [nil, "size"])
        #expect(glyph.map(\.name) == ["symbol", "size"])
        #expect(glyph.map(\.type) == ["Symbol", "Glyph.Size"])
        #expect(action.map(\.label) == [nil, "action", "emphasis"])
        #expect(action.map(\.type) == ["LocalizedStringKey", "@escaping () -> Void", "ButtonEmphasis"])
        #expect(generic.map(\.label) == ["fill", "sizes", "content"])
        #expect(generic.map(\.type) == ["S", "[Int: Double]", "() -> V"])
    }

    @Test("The blocks of a preview are found, whether it is a #Preview or a PreviewProvider")
    func previewBlocks() {
        let source = "struct A: View {\n    var body: some View { Text(\"a\") }\n}\n#Preview {\n    A()\n}\nstruct A_Previews: PreviewProvider {\n    static var previews: some View { A() }\n}\nlet b = 1"
        let skeleton = SwiftCode(source).skeleton.joined(separator: "\n")

        let blocks = SwiftCode.previewBlocks(in: skeleton).map { String(skeleton[$0]) }

        #expect(blocks == ["#Preview {\n    A()\n}", "struct A_Previews: PreviewProvider {\n    static var previews: some View { A() }\n}"])
    }

    @Test("The tables under a heading are read as rows of cells, without their header; other parts are not read")
    func markdownTables() {
        let document = """
            ## Tokens

            | Token | Value |
            |---|---|
            | `Spacing.small` | 8 |
            | `a \\| b` | `x` |

            ## Other

            | Token | Value |
            |---|---|
            | `Spacing.large` | 24 |
            """

        let tables = MarkdownTable.tables(under: "Tokens", in: document)

        #expect(tables == [[["`Spacing.small`", "8"], ["`a | b`", "`x`"]]])
        #expect(MarkdownTable.tables(under: "Missing", in: document).isEmpty)
    }

    @Test("Only the line under the header row is the separator: a row of dashes or of empty cells is a row")
    func markdownTableRowsOfDashes() {
        let document = """
            ## Tokens

            | Token | Value |
            |:---|---:|
            | - | - |
            | | |
            | `Spacing.small` | 8 |
            """

        let tables = MarkdownTable.tables(under: "Tokens", in: document)

        #expect(tables == [[["-", "-"], ["", ""], ["`Spacing.small`", "8"]]])
    }

    @Test("The strict reader takes the rows of one table under one heading, and fails on every other line there",
          arguments: PlantedTable.samples)
    func strictTables(sample: PlantedTable) {
        let read = MarkdownTable.strictTable(PlantedTable.form, in: sample.document)

        #expect(read.problems == sample.problems, "\(sample.what)")
        #expect(read.rows.map(\.cells.first) == sample.rows, "\(sample.what)")
    }
}

/// A small document and what the strict reader of tables gives for it in the form of the table of pairs
/// (`Contrast.form`): the first cells of the rows it reads, and its problems.
struct PlantedTable: Sendable, CustomStringConvertible {
    let what: String
    let document: String
    let rows: [String?]
    let problems: [String]

    var description: String { what }

    /// The one form a check reads today: the samples hold the reader, and the form that `ContrastPairsTests` gives it.
    static let form = Contrast.form

    private static let header =
        "| Pair | Where | Floor | Light | Dark | Light with more contrast | Dark with more contrast | State |"
    private static let separator = "|---|---|---|---|---|---|---|---|"
    private static let first = "| `first` | A. | 3 | 4.00 | 4.00 | — | — | passes |"
    private static let second = "| `second` | B. | 3 | 4.00 | 4.00 | — | — | passes |"
    private static let third = "| `third` | C. | 3 | 4.00 | 4.00 | — | — | passes |"
    private static let names: [String?] = ["`first`", "`second`"]
    private static let wanted =
        "docs/design/design-system.md needs one heading `## Contrast` with the table of pairs under it"

    /// The document: a part with a table before, the heading, `before`, the table of two rows (lines 15 and 16 when
    /// `before` is a line and a blank line), `after` from line 17, and a part with a table after.
    private static func part(_ after: String = "\n", before: String = "A pair is a colour and its ground.\n\n",
                             heading: String = "## Contrast") -> String {
        "# The design system\n\n## Symbols\n\n| a | b |\n|---|---|\n| c | d |\n\n\(heading)\n\n\(before)\(header)\n"
            + "\(separator)\n\(first)\n\(second)\n\(after)Text after the table.\n\n## Tokens\n\n| e | f |\n|---|---|\n"
    }

    /// The base document with `old` replaced by `new`.
    private static func changed(_ old: String, _ new: String) -> String {
        part().replacingOccurrences(of: old, with: new)
    }

    private static func refused(_ line: Int, _ text: String) -> String {
        "docs/design/design-system.md:\(line): the table of pairs under `## Contrast` does not take this line: \(text)"
    }

    private static func sample(_ what: String, _ document: String, rows: [String?] = names,
                               _ problems: [String]) -> PlantedTable {
        PlantedTable(what: what, document: document, rows: rows, problems: problems)
    }

    static let samples: [PlantedTable] = linesAfter + rowsAndHeader + headings

    /// Lines right under the last row, and lines of the part after the table.
    private static let linesAfter: [PlantedTable] = [
        sample("the table, the text around it, and the tables of other parts", part(), []),
        sample("a list item marked - right under the last row", part("- an item\n\n"), [refused(17, "- an item")]),
        sample("a list item marked * right under the last row", part("* an item\n\n"), [refused(17, "* an item")]),
        sample("a list item marked + right under the last row", part("+ an item\n\n"), [refused(17, "+ an item")]),
        sample("a list item marked 1. right under the last row", part("1. an item\n\n"), [refused(17, "1. an item")]),
        sample("a list item marked 1) right under the last row", part("1) an item\n\n"), [refused(17, "1) an item")]),
        sample("a line of words right under the last row", part("words\n\n"), [refused(17, "words")]),
        sample("a row after a blank line: a second table", part("\n\(third)\n\n"), [refused(18, third)]),
        sample("a second table after words, with its header", part("\nWords.\n\n\(header)\n\(separator)\n\n"),
               [refused(20, header), refused(21, separator)]),
        sample("an indented row after the table", part("\n   | `third` | x |\n\n"),
               [refused(18, "   | `third` | x |")]),
        sample("the separator of a table with no outer bars after the table", part("\nx | y\n--|--\n\n"),
               [refused(19, "--|--")]),
        sample("a fence right under the last row", part("```\n| `third` | x |\n```\n\n"), [refused(17, "```")]),
        sample("a table in a fence after the table is code", part("\n```\n| `third` | x |\n```\n\n"), []),
        sample("a table in a tilde fence that holds backticks is code",
               part("\n~~~\n```\n| `third` | x |\n~~~\n\n"), []),
        sample("a table in a tilde fence after the table is code", part("\n~~~\n| `third` | x |\n~~~\n\n"), []),
        sample("a fence indented by four spaces is no fence", part("\n    ```\n| `third` | x |\n    ```\n\n"),
               [refused(19, "| `third` | x |")]),
        sample("a line of two backticks is no fence", part("\n``\n| `third` | x |\n``\n\n"),
               [refused(19, "| `third` | x |")]),
        sample("a heading of level three right under the last row", part("### Notes\n\n| x | y |\n\n"),
               [refused(17, "### Notes"), refused(19, "| x | y |")]),
        sample("a table under a heading of level three after the table", part("\n### Notes\n\n| x | y |\n\n"),
               [refused(20, "| x | y |")]),
        sample("a heading of level two in a fence after the table does not end the part",
               part("\n```\n## Notes\n```\n\n| x | y |\n\n"), [refused(22, "| x | y |")]),
        sample("a heading of level two after four spaces does not end the part",
               part("\n    ## Notes\n\n| x | y |\n\n"), [refused(20, "| x | y |")]),
        sample("marks with no space after them are no heading and do not end the part",
               part("\n##Notes\n\n| x | y |\n\n"), [refused(20, "| x | y |")]),
        sample("a heading of level two right under the last row ends the part", part("## Notes\n\n| x | y |\n\n"), []),
        sample("a heading of level one after the table ends the part", part("\n# Notes\n\n| x | y |\n\n"), []),
        sample("a line with a bar inside its words after the table", part("\nUse a | b here.\n\n"), []),
    ]

    /// The header, the separator and the rows.
    private static let rowsAndHeader: [PlantedTable] = [
        sample("a row with seven cells", changed(first, "| `first` | A. | 3 | 4.00 | 4.00 | — | passes |"),
               rows: ["`second`"], [refused(15, "| `first` | A. | 3 | 4.00 | 4.00 | — | passes |")]),
        sample("a row with no bar at its end", changed(first, String(first.dropLast())), rows: ["`second`"],
               [refused(15, String(first.dropLast()))]),
        sample("a row with a space before its first bar", changed(first, " " + first), rows: ["`second`"],
               [refused(15, " " + first)]),
        sample("a first cell with two names", changed("| `first` |", "| `first`, `one` |"), rows: ["`second`"],
               [refused(15, "| `first`, `one` | A. | 3 | 4.00 | 4.00 | — | — | passes |")]),
        sample("a first cell with a name and words", changed("| `first` |", "| `first` pair |"), rows: ["`second`"],
               [refused(15, "| `first` pair | A. | 3 | 4.00 | 4.00 | — | — | passes |")]),
        sample("a first cell with no backticks", changed("| `first` |", "| first |"), rows: ["`second`"],
               [refused(15, "| first | A. | 3 | 4.00 | 4.00 | — | — | passes |")]),
        sample("a first cell whose name starts with a digit", changed("| `first` |", "| `1st` |"),
               rows: ["`second`"], [refused(15, "| `1st` | A. | 3 | 4.00 | 4.00 | — | — | passes |")]),
        sample("a first cell whose name has a digit after its first letter", changed("| `first` |", "| `first2` |"),
               rows: ["`first2`", "`second`"], []),
        sample("a blank line between two rows", changed(first + "\n", first + "\n\n"), rows: ["`first`"],
               [refused(17, second)]),
        sample("another header", changed("| State |", "| Status |"),
               [refused(13, header.replacingOccurrences(of: "| State |", with: "| Status |"))]),
        sample("a header with no bar at its end", changed(header, String(header.dropLast())),
               [refused(13, String(header.dropLast()))]),
        sample("a separator with seven cells", changed(separator, "|---|---|---|---|---|---|---|"),
               [refused(14, "|---|---|---|---|---|---|---|")]),
        sample("a separator with a cell that is no dash", changed(separator, "|---|---|---|---|---|---|---|x|"),
               [refused(14, "|---|---|---|---|---|---|---|x|")]),
        sample("a separator with no outer bars", changed(separator, "---|---|---|---|---|---|---|---"),
               [refused(14, "---|---|---|---|---|---|---|---")]),
        sample("a separator with aligned cells", changed(separator, "|:---|---:|:-:|---|---|---|---|---|"), []),
        sample("a header right under the heading", part(before: ""), []),
    ]

    /// The heading of the part.
    private static let headings: [PlantedTable] = [
        sample("no heading Contrast", part(heading: "## Contrasts"), rows: [], ["\(wanted): it has none."]),
        sample("a heading Contrast of level three", part(heading: "### Contrast"), rows: [],
               ["\(wanted): it has none."]),
        sample("a heading Contrast in a fence is no heading",
               "```\n## Contrast\n\n\(header)\n\(separator)\n\(first)\n```\n", rows: [], ["\(wanted): it has none."]),
        sample("two headings Contrast", part() + "\n## Contrast\n", ["\(wanted): it has 2."]),
        sample("a part with no table", "## Contrast\n\nWords.\n\n## Tokens\n\n\(header)\n\(separator)\n", rows: [],
               ["\(wanted): the part has no table."]),
        sample("a table in a fence of the part is no table",
               "## Contrast\n\n```\n\(header)\n\(separator)\n\(first)\n```\n", rows: [],
               ["\(wanted): the part has no table."]),
        sample("a table in a fence of four backticks that holds a line of three is code",
               "## Contrast\n\n````\n```\n\(header)\n\(separator)\n\(first)\n````\n", rows: [],
               ["\(wanted): the part has no table."]),
        sample("a line of marks with words after them closes no fence",
               "## Contrast\n\n```\n```swift\n\(header)\n\(separator)\n\(first)\n```\n", rows: [],
               ["\(wanted): the part has no table."]),
        sample("a fence closed by a longer run of its mark ends there",
               "## Contrast\n\n`````\nx\n``````\n\n\(header)\n\(separator)\n\(first)\n", rows: ["`first`"], []),
        sample("a fence closed by its marks and spaces ends there",
               "## Contrast\n\n```\nx\n```  \n\n\(header)\n\(separator)\n\(first)\n", rows: ["`first`"], []),
        sample("a fence opened with a language after its marks is a fence",
               "## Contrast\n\n```swift\n\(header)\n\(separator)\n\(first)\n```\n", rows: [],
               ["\(wanted): the part has no table."]),
    ]
}
