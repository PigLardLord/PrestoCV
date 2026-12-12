import Testing
import Foundation

// MARK: - Every colour pair reaches its floor

/// Every pair of colours that the app chooses reaches its floor in every appearance: 4.5:1 for text, 3:1 for a symbol
/// or large text (WCAG 1.4.3 and 1.4.11). The pairs are in `docs/design/contrast-pairs.json`. A colour of a pair is a
/// colour set of the catalogue, read in each appearance it has, or a colour of the system, with the values measured on
/// pictures of the screens. A pair known to fail is pending, with the issue that fixes it, and the check fails the day
/// it passes while it is still listed. Every colour role of `Colours.swift` and `FilledControl.swift` is in a pair, and
/// the table "Contrast" of `docs/design/design-system.md` gives the ratios the colours give.
///
/// Limits: the values of the system's colours come from the data file, so neither the check nor its tests see the
/// colour the system draws today. A role that takes a colour of the system (`.red`) is matched to its pair by the name
/// the pair gives, and neither sees whether the pair's colour is the role's.
@Suite("The look - every colour pair reaches its floor in every appearance")
struct ContrastPairsTests {

    // MARK: - The repository

    /// It holds relations, not counts: a pair that moves from `pending` to `pairs`, a new pair, a new role and a new
    /// row keep it green, as the design document asks a contributor to make them.
    @Test("The check reads the pairs, the roles with the colour sets they read, and the table of the document")
    func checkReadsItsInputs() throws {
        let contrast = try Self.repository()
        let roles = Dictionary(uniqueKeysWithValues: contrast.roles.map { ($0.name, $0.sets) })
        let declared = try Self.declaredColourRoles()
        let pairs = (contrast.file.pairs + contrast.file.pending).map { "`\($0.name)`" }
        let rows = Contrast.table(in: contrast.document).rows.map { $0.cells[0] }

        #expect(contrast.read == [], "the data file is read in its form")
        #expect(!contrast.file.pairs.isEmpty && !contrast.file.system.isEmpty, "the data file has pairs and colours")
        #expect(!declared.isEmpty && Set(roles.keys) == declared, "\(roles.keys.sorted()) against \(declared.sorted())")
        #expect(roles["filledControl"] == ["FilledControlFill"] && roles["pasteButton"] == ["PasteButtonFill"],
                "\(roles)")
        #expect(roles["statusProblem"] == [], "a role that takes a colour of the system reads no set: \(roles)")
        #expect(rows.sorted() == pairs.sorted(), "\(rows) against \(pairs)")
    }

    /// The names of `static var <name>: Color` in the code of `Colours.swift` and `FilledControl.swift`, read apart
    /// from `FolderNames`, so that a role the reader of roles drops shows.
    private static func declaredColourRoles() throws -> Set<String> {
        let declaration = try NSRegularExpression(pattern: #"\bstatic\s+var\s+(\w+)\s*:\s*Color\b"#)
        var names: Set<String> = []
        for path in [LookRules.colours, LookRules.filledControl] {
            let code = SwiftCode(try Repository.text(path)).code.joined(separator: "\n")
            for match in declaration.matches(in: code, range: NSRange(code.startIndex..., in: code)) {
                names.insert((code as NSString).substring(with: match.range(at: 1)))
            }
        }
        return names
    }

    @Test("The data file is in its one form, and names colours, roles and colour sets that exist")
    func theDataFileIsInItsForm() throws {
        try Self.record(.data)
    }

    @Test("Every pair reaches its floor in every appearance that both of its colours have")
    func everyPairReachesItsFloor() throws {
        try Self.record(.floor)
    }

    @Test("A pending pair stays under its floor; the day it passes, it must leave the list")
    func aPendingPairWaitsForItsIssue() throws {
        Self.recordPending(try Self.repository())
    }

    @Test("Every colour role is in a pair, and a colour set a role reads has a dark value or a reason")
    func everyRoleIsInAPair() throws {
        try Self.record(.roles)
    }

    @Test("The table of Contrast has one row per pair, with the floor, the state and the computed ratios")
    func theTableGivesTheComputedRatios() throws {
        try Self.record(.table)
    }

    /// The inputs of the check from the repository, with `planted` laid over its files: the data file, the design
    /// document, or a Swift file of the app.
    static func repository(planting planted: [String: String] = [:]) throws -> Contrast {
        let sources = try LookSources.repository().planting(planted.filter { $0.key.hasPrefix(LookSources.app) })
        func text(_ path: String) throws -> String { try planted[path] ?? Repository.text(path) }
        return Contrast(data: try text(Contrast.path), document: try text(Ledger.document),
                        roles: Contrast.roles(in: sources), sets: sources.colourSets.map(LookSources.setName),
                        variants: FilledControlColourTests.variants(ofAsset:))
    }

    private static func record(_ rule: Contrast.Rule) throws {
        for problem in try repository().problems() where problem.rule == rule {
            Issue.record(Comment(rawValue: problem.message))
        }
    }

    /// The failures of each pending pair that can be computed are recorded as known issues, under the issue that
    /// fixes them. A pending pair with none fails the test with the message that asks to remove it.
    static func recordPending(_ contrast: Contrast) {
        for (pair, failures) in contrast.pendingFailures() {
            guard !failures.isEmpty else {
                Issue.record(Comment(rawValue: Contrast.nowPasses(pair)))
                continue
            }
            withKnownIssue(Comment(rawValue: "`\(pair.name)` stays under its floor until issue #\(pair.issue ?? 0)")) {
                for failure in failures { Issue.record(Comment(rawValue: failure)) }
            }
        }
    }

    // MARK: - Through the reading of the repository

    @Test("A floor raised above the ratio of its pair fails, through the reading of the repository")
    func aRaisedFloorFails() throws {
        let data = try Repository.text(Contrast.path)
        let range = try Self.pairRange("problemMark", in: data)
        let raised = data[range].replacingOccurrences(of: #""floor"\s*:\s*3\b"#, with: #""floor": 4.5"#,
                                                      options: .regularExpression)
        try #require(raised != String(data[range]), "the pair problemMark has the floor 3")
        let contrast = try Self.repository(planting: [Contrast.path: data.replacingCharacters(in: range, with: raised)])
        let pair = try #require(contrast.file.pairs.first { $0.name == "problemMark" })
        let found = contrast.problems().filter { $0.rule == .floor }.map(\.message)

        #expect(!found.isEmpty && found.allSatisfy {
            $0.hasPrefix("`problemMark`: `\(pair.foreground)` on `\(pair.background)` reaches `")
                && $0.hasSuffix("; the floor is `4.5`:1.")
        }, "\(found)")
    }

    @Test("A passing pair listed as pending fails and asks to leave the list, through the repository")
    func aPassingPendingPairFails() throws {
        let (rest, pair) = try Self.takingOut("pasteLabel", of: Repository.text(Contrast.path))
        let data = try Self.puttingFirstInPending(#"{ "issue": 730,"# + pair.dropFirst(), into: rest)
        let contrast = try Self.repository(planting: [Contrast.path: data])

        #expect(contrast.read == [] && contrast.file.pending.first?.name == "pasteLabel", "\(contrast.read)")
        withKnownIssue("the pending pair pasteLabel passes in every appearance") {
            Self.recordPending(contrast)
        } matching: { issue in
            issue.comments.contains { $0.rawValue == "`pasteLabel` now reaches its floor in every appearance: "
                + "remove it from `pending` (issue #730)." }
        }
    }

    @Test("A role whose pair is deleted from the data file is in no pair, through the repository")
    func aRoleWithNoPairFails() throws {
        let data = try Self.takingOut("pasteLabel", of: Repository.text(Contrast.path)).data
        let contrast = try Self.repository(planting: [Contrast.path: data])
        let roles = contrast.problems().filter { $0.rule == .roles }.map(\.message)

        #expect(contrast.read == [], "\(contrast.read)")
        #expect(roles == ["The colour role `pasteButton` is in no pair of docs/design/contrast-pairs.json."],
                "\(roles)")
    }

    @Test("A role added to Colours.swift is read with the colour set it reads, and is in no pair")
    func aNewRoleIsRead() throws {
        let colours = try Repository.text("PrestoCVNext/DesignSystem/Colours.swift").replacingOccurrences(
            of: "    static var destructiveFill: Color { .red }\n",
            with: "    static var destructiveFill: Color { .red }\n    static var plantedFill: Color {\n"
                + "        Color(ColorResource(name: \"OnAccentColor\", bundle: .main))\n    }\n")
        let contrast = try Self.repository(planting: ["PrestoCVNext/DesignSystem/Colours.swift": colours])
        let roles = contrast.problems().filter { $0.rule == .roles }.map(\.message)

        #expect(contrast.roles.first { $0.name == "plantedFill" }?.sets == ["OnAccentColor"], "\(contrast.roles)")
        #expect(roles == ["The colour role `plantedFill` is in no pair of docs/design/contrast-pairs.json."],
                "\(roles)")
    }

    @Test("A role of FilledControl.swift that reads another set than its pair's fails, through the repository")
    func aRoleOfAnotherSetFails() throws {
        let filled = try Repository.text("PrestoCVNext/DesignSystem/FilledControl.swift").replacingOccurrences(
            of: #"static var pasteButton: Color { Color(ColorResource(name: "PasteButtonFill", bundle: .main)) }"#,
            with: #"static var pasteButton: Color { Color(ColorResource(name: "SwipeActionColor", bundle: .main)) }"#)
        let contrast = try Self.repository(planting: ["PrestoCVNext/DesignSystem/FilledControl.swift": filled])
        let problems = contrast.problems()
        let line = try #require(contrast.file.pairs.first { $0.name == "pasteLabel" }).line

        #expect(problems.filter { $0.rule == .data }.map(\.message) == [
            "docs/design/contrast-pairs.json:\(line): `pasteLabel` names the role `pasteButton`, which reads the "
                + "colour set `SwipeActionColor`; neither colour of the pair is that set.",
        ], "\(problems)")
        #expect(problems.filter { $0.rule == .roles }.map(\.message) == [
            "The colour set `SwipeActionColor` has no dark value and no reason in `oneValue`.",
        ], "\(problems)")
    }

    @Test("A key the data file does not know fails, through the reading of the repository")
    func anUnknownKeyFails() throws {
        let data = try Repository.text(Contrast.path).replacingOccurrences(
            of: #""oneValue"(\s*:)"#, with: #""oneValues"$1"#, options: .regularExpression)
        let line = try #require(data.components(separatedBy: "\n").firstIndex { $0.contains(#""oneValues""#) }) + 1
        let found = try Self.repository(planting: [Contrast.path: data]).problems()
            .filter { $0.rule == .data }.map(\.message)

        #expect(found.contains("docs/design/contrast-pairs.json:\(line): `oneValues` is not a part the check knows: "
                               + "the file holds `system`, `oneValue`, `pairs` and `pending`."), "\(found)")
    }

    @Test("A cell of the table that differs from the colours fails, through the reading of the repository")
    func aCellOfTheDocumentFails() throws {
        let document = try Repository.text(Ledger.document)
        let rows = document.components(separatedBy: "\n").filter { $0.hasPrefix("| `pasteLabel` |") }
        let row = try #require(rows.count == 1 ? rows.first : nil, "one row of pasteLabel: \(rows)")
        var cells = MarkdownTable.cells(of: row)
        try #require(cells.count == Contrast.header.count, "\(cells)")
        let dark = cells[4]
        cells[4] = "0.00"
        let planted = document.replacingOccurrences(of: row, with: "| " + cells.joined(separator: " | ") + " |")
        let found = try Self.repository(planting: [Ledger.document: planted]).problems()
            .filter { $0.rule == .table }.map(\.message)

        #expect(found == ["docs/design/design-system.md says `0.00`:1 for `pasteLabel` in `dark`; the colours give "
                          + "`\(dark)`:1."], "\(found)")
    }

    @Test("A pair is taken out of its list with the comma beside it, and put first in pending, in any layout")
    func pairsAreMoved() throws {
        let data = "{\n  \"pairs\": [\n    { \"name\": \"a\", \"where\": \"{ a }\" },\n    {\n      \"name\": \"b\"\n"
            + "    }\n  ],\n  \"pending\": [ ]\n}\n"
        let (rest, last) = try Self.takingOut("b", of: data)
        let (none, first) = try Self.takingOut("a", of: rest)
        let moved = try Self.puttingFirstInPending(last, into: Self.puttingFirstInPending(first, into: none))

        #expect(last == "{\n      \"name\": \"b\"\n    }" && first == #"{ "name": "a", "where": "{ a }" }"#)
        #expect(Self.names(in: "pairs", of: rest) == ["a"] && Self.names(in: "pairs", of: moved) == [])
        #expect(Self.names(in: "pending", of: moved) == ["b", "a"], "\(moved)")
    }

    // MARK: - Edits of the data file of the repository

    /// The range of the object of the pair `name` in the data file `data`: from the `{` that holds
    /// `"name": "<name>"` to the `}` that closes it. Braces inside strings do not count.
    private static func pairRange(_ name: String, in data: String) throws -> Range<String.Index> {
        let key = try #require(data.range(of: #""name"\s*:\s*""# + NumberedText.escaped(name) + #"""#,
                                          options: .regularExpression), "the data file has the pair `\(name)`")
        var opens: [String.Index] = []
        var holder: String.Index?
        var quoted = false
        var escaped = false
        for index in data.indices {
            if index == key.lowerBound { holder = opens.last }
            switch data[index] {
            case _ where escaped: escaped = false
            case "\\" where quoted: escaped = true
            case "\"": quoted.toggle()
            case "{" where !quoted: opens.append(index)
            case "}" where !quoted:
                if let open = opens.popLast(), open == holder { return open..<data.index(after: index) }
            default: break
            }
        }
        throw Unplaced(name: name)
    }

    private struct Unplaced: Error {
        let name: String
    }

    /// The data file with the pair `name` taken out of its list, with the comma that parts it from the next pair, or
    /// from the one before when it is the last; and the text of the pair.
    private static func takingOut(_ name: String, of data: String) throws -> (data: String, pair: String) {
        let range = try pairRange(name, in: data)
        let pair = String(data[range])
        var data = data
        if let after = data[range.upperBound...].firstIndex(where: { !$0.isWhitespace }), data[after] == "," {
            data.removeSubrange(range.lowerBound...after)
        } else if let before = data[..<range.lowerBound].lastIndex(where: { !$0.isWhitespace }), data[before] == "," {
            data.removeSubrange(before..<range.upperBound)
        } else {
            data.removeSubrange(range)
        }
        return (data, pair)
    }

    /// The data file with the text of a pair put first in `pending`.
    private static func puttingFirstInPending(_ pair: String, into data: String) throws -> String {
        let list = try #require(data.range(of: #""pending"\s*:\s*\["#, options: .regularExpression))
        let empty = data[list.upperBound...].first { !$0.isWhitespace } == "]"
        var data = data
        data.insert(contentsOf: "\n    " + pair + (empty ? "" : ","), at: list.upperBound)
        return data
    }

    /// The names of the pairs of the list `part`, as the JSON reader reads them; nil when the text is no such file.
    private static func names(in part: String, of data: String) -> [String]? {
        guard case .success(let root) = StrictJSON.read(data), case .object(let members) = root.value,
              case .array(let pairs) = members.first(where: { $0.key == part })?.value else { return nil }
        return pairs.compactMap { pair in
            guard case .object(let keys) = pair.value,
                  case .string(let name) = keys.first(where: { $0.key == "name" })?.value else { return nil }
            return name
        }
    }

    // MARK: - The computation

    @Test("The contrast is the one of WCAG: 21:1 for black and white, 4.55:1 for white and #008575, either way")
    func contrastIsWCAG() {
        let black = Contrast.variant(hex: "#000000")
        let white = Contrast.variant(hex: "#FFFFFF")
        let deep = Contrast.variant(hex: "#008575")
        let red = Contrast.variant(hex: "#FF383C")

        #expect(abs(FilledControlColourTests.contrast(black, white) - 21) < 0.0001)
        #expect(abs(FilledControlColourTests.contrast(white, black) - 21) < 0.0001)
        #expect(abs(FilledControlColourTests.contrast(white, deep) - 4.5535) < 0.0001)
        #expect(abs(FilledControlColourTests.contrast(deep, white) - 4.5535) < 0.0001)
        #expect(abs(FilledControlColourTests.contrast(red, white) - 3.5697) < 0.0001)
        #expect(abs(FilledControlColourTests.contrast(white, white) - 1) < 0.0001)
    }

    @Test("A value of the data file is read as #RRGGBB: red, green and blue from 0 to 1")
    func hexIsRead() {
        let colour = Contrast.variant(hex: "#FF8D28")

        #expect(colour == FilledControlColourTests.Variant(red: 1, green: 141.0 / 255, blue: 40.0 / 255,
                                                           appearances: []))
    }

    @Test("A colour set is placed in the four appearances: one value counts in all four, two in light and dark")
    func setsArePlaced() throws {
        let deep = PlantedContrast.variant("#008575")
        let one = try #require(Contrast.place([deep]))
        let two = try #require(Contrast.place([PlantedContrast.variant("#6C6C74"),
                                               PlantedContrast.variant("#3A3A3C", "dark")]))
        let four = try #require(Contrast.place([
            PlantedContrast.variant("#000001"), PlantedContrast.variant("#000002", "dark"),
            PlantedContrast.variant("#000003", "high"), PlantedContrast.variant("#000004", "high", "dark"),
        ]))

        #expect(one.keys.sorted() == ContrastAppearance.allCases && one.values.allSatisfy { $0 == deep })
        #expect(two.keys.sorted() == [.light, .dark] && two[.dark] == PlantedContrast.variant("#3A3A3C", "dark"))
        #expect(four[.light]?.blue == 1.0 / 255 && four[.dark]?.blue == 2.0 / 255)
        #expect(four[.lightMore]?.blue == 3.0 / 255 && four[.darkMore]?.blue == 4.0 / 255)
    }

    @Test("A colour set with no value for light, two for one appearance, or an unknown appearance is not placed")
    func setsThatCannotBePlaced() {
        #expect(Contrast.place([PlantedContrast.variant("#000001", "dark")]) == nil, "no value for light")
        #expect(Contrast.place([PlantedContrast.variant("#000001"), PlantedContrast.variant("#000002")]) == nil,
                "two values for light")
        #expect(Contrast.place([PlantedContrast.variant("#000001"), PlantedContrast.variant("#000002", "dark"),
                                PlantedContrast.variant("#000003", "dark")]) == nil, "two values for dark")
        #expect(Contrast.place([PlantedContrast.variant("#000001"), PlantedContrast.variant("#000002", "light")])
                == nil, "an appearance the check does not know")
        #expect(Contrast.place([]) == nil, "no value")
    }

    @Test("A colour set that cannot be read fails with its error")
    func anUnreadableSetFails() {
        struct Unreadable: Error {}
        let contrast = Contrast(data: PlantedContrast.data, document: PlantedContrast.document,
                                roles: PlantedContrast.roles, sets: PlantedContrast.sets.keys.sorted()) { name in
            if name == "PaleFill" { throw Unreadable() }
            return PlantedContrast.sets[name] ?? []
        }
        let problems = contrast.problems().map(\.message)

        #expect(problems == ["The colour set `PaleFill` cannot be read: Unreadable()."], "\(problems)")
    }

    @Test("A gray colour set, read from its Contents.json, cannot be read: the check says why, and nothing else fails")
    func aGraySetFails() {
        let gray = FilledControlColourTests.contents(#""color-space" : "gray-gamma-22", "#
                                                     + #""components" : { "alpha" : "1.000", "white" : "0.500" }"#)
        let contrast = Contrast(data: PlantedContrast.data, document: PlantedContrast.document,
                                roles: PlantedContrast.roles, sets: PlantedContrast.sets.keys.sorted()) { name in
            if name == "PaleFill" { return try FilledControlColourTests.variants(inContents: gray) }
            return PlantedContrast.sets[name] ?? []
        }
        let problems = contrast.problems().map(\.message)

        #expect(problems == ["The colour set `PaleFill` cannot be read: a value has no component `red`."],
                "\(problems)")
    }

    // MARK: - Planted samples

    @Test("The small data file passes: white on #008575 reaches 4.55 over 4.5; two pending pairs stay under")
    func theSmallFilePasses() {
        let problems = PlantedContrast.base.problems().map(\.message)
        let pending = PlantedContrast.base.pendingFailures()

        #expect(problems == [])
        #expect(pending.map(\.pair.name) == ["paleMark", "inkOnGround"], "\(pending)")
        #expect(pending.map(\.failures.count) == [2, 2], "\(pending)")
    }

    @Test("Each broken rule fails with its message, and each form that keeps the rules passes",
          arguments: PlantedContrast.samples)
    func plantedSamples(sample: PlantedContrast) {
        let problems = sample.contrast.problems().map(\.message)

        #expect(!(sample.data + sample.document).contains(PlantedContrast.unapplied), "\(sample.what)")
        if let message = sample.message {
            #expect(problems.contains { $0.contains(message) }, "\(sample.what): \(problems)")
        } else {
            #expect(problems == [], "\(sample.what)")
        }
    }

    @Test("The reader takes the rows of one table under one heading, and fails on every other line there",
          arguments: PlantedTable.samples)
    func plantedTables(sample: PlantedTable) {
        let read = Contrast.table(in: sample.document)

        #expect(read.problems == sample.problems, "\(sample.what)")
        #expect(read.rows.map(\.cells.first) == sample.rows, "\(sample.what)")
    }

    // MARK: - The JSON reader

    @Test("The JSON reader reads every kind of value, with the line where each starts")
    func jsonIsRead() throws {
        let text = "{\n  \"a\": [1, -2.5e1, 0.25],\n  \"b\": {\"c\": true, \"d\": false, \"e\": null},\n"
            + "  \"f\": \"x\\\"\\\\\\/\\b\\f\\n\\r\\t\\u00e9\\ud83d\\ude00\",\n  \"g\": {}, \"h\": []\n}\n"
        let read = try StrictJSON.read(text).get()

        #expect(read.line == 1)
        guard case .object(let members) = read.value else {
            Issue.record("the text is one object")
            return
        }
        #expect(members.map(\.key) == ["a", "b", "f", "g", "h"] && members.map(\.line) == [2, 3, 4, 5, 5])
        try #require(members.count == 5)
        #expect(members[0].value == .array([StrictJSON.Element(line: 2, value: .number(1)),
                                            StrictJSON.Element(line: 2, value: .number(-25)),
                                            StrictJSON.Element(line: 2, value: .number(0.25))]))
        #expect(members[1].value == .object([StrictJSON.Member(key: "c", line: 3, value: .bool(true)),
                                             StrictJSON.Member(key: "d", line: 3, value: .bool(false)),
                                             StrictJSON.Member(key: "e", line: 3, value: .null)]))
        #expect(members[2].value == .string("x\"\\/\u{8}\u{C}\n\r\t\u{E9}\u{1F600}"))
        #expect(members[3].value == .object([]) && members[4].value == .array([]))
    }

    static let jsonFailures: [(String, Int, String)] = [
        ("{\"a\": 1, \"a\": 2}", 1, "the key `a` is written twice in one object"),
        ("{\n\"a\": 1,\n}", 3, "a key in quotes is expected"),
        ("[1,\n]", 2, "a value is expected"),
        ("{\"a\": 1}\n{}", 2, "text after the value"),
        ("{\"a\": 1 \"b\": 2}", 1, "`,` or `}` is expected"),
        ("[1 2]", 1, "`,` or `]` is expected"),
        ("{\"a\" 1}", 1, "`:` is expected after a key"),
        ("{1: 2}", 1, "a key in quotes is expected"),
        ("{\"a\": \"b}", 1, "a string has no end"),
        ("{\"a\": \"b\nc\"}", 1, "a string holds a control character"),
        ("{\"a\": \"\\x\"}", 1, "`\\x` is no escape of JSON"),
        ("{\"a\": \"\\u00g0\"}", 1, "`\\u` takes four hexadecimal digits"),
        ("{\"a\": \"\\u+0a1\"}", 1, "`\\u` takes four hexadecimal digits"),
        ("{\"a\": \"\\ud83d\"}", 1, "a lone surrogate"),
        ("{\"a\": \"\\ude00\"}", 1, "a lone surrogate"),
        ("{\"a\": \"\\ud83d\\u0041\"}", 1, "a lone surrogate"),
        ("{\"a\": 01}", 1, "`,` or `}` is expected"),
        ("{\"a\": 1.}", 1, "a digit is expected"),
        ("{\"a\": 1e}", 1, "a digit is expected"),
        ("{\"a\": -}", 1, "a digit is expected"),
        ("{\"a\": .5}", 1, "a value is expected"),
        ("{\"a\": tru}", 1, "a value is expected"),
        ("{\"a\": True}", 1, "a value is expected"),
        ("", 1, "a value is expected"),
    ]

    @Test("The JSON reader fails on what is not JSON, and on a key written twice, with the line",
          arguments: jsonFailures)
    func jsonFails(text: String, line: Int, reason: String) {
        #expect(StrictJSON.read(text).map(\.line) == .failure(StrictJSON.Failure(line: line, reason: reason)))
    }
}

// MARK: - The check

/// The four appearances of a colour, in the order of the table.
enum ContrastAppearance: String, CaseIterable, Comparable, Sendable {
    case light
    case dark
    case lightMore = "light with more contrast"
    case darkMore = "dark with more contrast"

    /// The place of the appearance among the ratio cells of a row of the table, from the cell Light on.
    var column: Int {
        switch self {
        case .light: 0
        case .dark: 1
        case .lightMore: 2
        case .darkMore: 3
        }
    }

    static func < (a: ContrastAppearance, b: ContrastAppearance) -> Bool {
        a.column < b.column
    }
}

/// The rules of `ContrastPairsTests` on the data file, the design document, the colour roles of the folder and the
/// colours of the sets.
struct Contrast {
    typealias Variant = FilledControlColourTests.Variant

    enum Rule: String, Sendable {
        case data, floor, pending, roles, table
    }

    /// A colour role of `Colours.swift` or `FilledControl.swift`, with the colour sets its declaration reads.
    struct Role: Sendable {
        let name: String
        let sets: [String]
    }

    static let path = "docs/design/contrast-pairs.json"
    /// The heading of the part of the design document that holds the table of pairs, and the header of that table
    static let heading = "## Contrast"
    static let header = ["Pair", "Where", "Floor", "Light", "Dark", "Light with more contrast",
                         "Dark with more contrast", "State"]

    let file: ContrastFile
    /// The problems of reading the data file
    let read: [String]
    let document: String
    let roles: [Role]
    /// The names of the colour sets of the catalogue
    let sets: [String]
    /// Each colour set that a pair or a role names, placed in the appearances it has
    private let placed: [String: [ContrastAppearance: Variant]]
    /// The colour sets that a pair or a role names and that have a value for dark
    private let darkSets: Set<String>
    private let setProblems: [String]

    init(data: String, document: String, roles: [Role], sets: [String], variants: (String) throws -> [Variant]) {
        let reading = ContrastFile.read(data)
        file = reading.file
        read = reading.problems
        self.document = document
        self.roles = roles
        self.sets = sets
        let named = (file.pairs + file.pending).flatMap { [$0.foreground, $0.background] } + roles.flatMap(\.sets)
        var placed: [String: [ContrastAppearance: Variant]] = [:]
        var darkSets: Set<String> = []
        var problems: [String] = []
        for set in Set(named).intersection(sets).sorted() {
            do {
                let found = try variants(set)
                if found.contains(where: { $0.appearances.contains("dark") }) { darkSets.insert(set) }
                if let other = found.first(where: { $0.colourSpace != "srgb" || $0.alpha != 1 }) {
                    problems.append("The colour set `\(set)` cannot be placed in the four appearances: a value is in "
                                    + "`\(other.colourSpace)` with the alpha `\(Self.text(floor: other.alpha))`; the "
                                    + "check computes values in `srgb` with the alpha `1`.")
                } else if let values = Self.place(found) {
                    placed[set] = values
                } else {
                    let given = found.map { $0.appearances.isEmpty ? "any" : $0.appearances.joined(separator: "+") }
                    let has = given.isEmpty ? "it has no value" : "it has values for \(given.joined(separator: ", "))"
                    problems.append("The colour set `\(set)` cannot be placed in the four appearances: \(has); the "
                                    + "check reads one value for any appearance, and at most one each for dark, high "
                                    + "and dark+high.")
                }
            } catch {
                problems.append("The colour set `\(set)` cannot be read: \(error).")
            }
        }
        self.placed = placed
        self.darkSets = darkSets
        setProblems = problems
    }

    // MARK: Colours

    /// A colour written `#RRGGBB`, as a variant for no appearance in particular.
    static func variant(hex: String) -> Variant {
        let digits = Array(hex.dropFirst())
        func channel(_ at: Int) -> Double { Double(Int(String(digits[at..<at + 2]), radix: 16) ?? 0) / 255 }
        return Variant(red: channel(0), green: channel(2), blue: channel(4), appearances: [])
    }

    /// The values of a colour set in the appearances it has: the value with no appearance is light, and the others
    /// are dark, more contrast (`high`), or dark with more contrast. A set with one value has it in all four. Nil when
    /// the set has no value for light, two values for one appearance, or a value for an appearance the check does not
    /// know.
    static func place(_ variants: [Variant]) -> [ContrastAppearance: Variant]? {
        var placed: [ContrastAppearance: Variant] = [:]
        for variant in variants {
            let appearance: ContrastAppearance
            switch variant.appearances.sorted() {
            case []: appearance = .light
            case ["dark"]: appearance = .dark
            case ["high"]: appearance = .lightMore
            case ["dark", "high"]: appearance = .darkMore
            default: return nil
            }
            guard placed[appearance] == nil else { return nil }
            placed[appearance] = variant
        }
        guard let light = placed[.light] else { return nil }
        if placed.count == 1 {
            for appearance in ContrastAppearance.allCases { placed[appearance] = light }
        }
        return placed
    }

    /// The values of a colour of a pair, by appearance: a colour set as `place(_:)` gives it, a colour of the system
    /// as the data file gives it. Nil when the name is neither, or the set cannot be placed.
    func colour(_ name: String) -> [ContrastAppearance: Variant]? {
        if sets.contains(name) { return placed[name] }
        return file.system[name]?.values.mapValues(Self.variant(hex:))
    }

    /// The ratio of a pair in each appearance that both of its colours have, in the order of the table; nil when a
    /// colour cannot be read.
    func ratios(_ pair: ContrastFile.Pair) -> [(appearance: ContrastAppearance, ratio: Double)]? {
        guard let foreground = colour(pair.foreground), let background = colour(pair.background) else { return nil }
        return ContrastAppearance.allCases.compactMap { appearance in
            guard let front = foreground[appearance], let back = background[appearance] else { return nil }
            return (appearance, FilledControlColourTests.contrast(front, back))
        }
    }

    /// The appearances where a pair is under its floor, as messages; nil when the pair cannot be computed.
    func belowFloor(_ pair: ContrastFile.Pair) -> [String]? {
        ratios(pair)?.filter { $0.ratio < pair.floor }.map { found in
            "`\(pair.name)`: `\(pair.foreground)` on `\(pair.background)` reaches `\(Self.text(found.ratio))`:1 in "
                + "`\(found.appearance.rawValue)`; the floor is `\(Self.text(floor: pair.floor))`:1."
        }
    }

    /// Each pending pair that can be computed, with the appearances where it stays under its floor.
    func pendingFailures() -> [(pair: ContrastFile.Pair, failures: [String])] {
        file.pending.compactMap { pair in belowFloor(pair).map { (pair, $0) } }
    }

    static func nowPasses(_ pair: ContrastFile.Pair) -> String {
        "`\(pair.name)` now reaches its floor in every appearance: remove it from `pending` "
            + "(issue #\(pair.issue ?? 0))."
    }

    /// A ratio as the table writes it: two decimals.
    static func text(_ ratio: Double) -> String {
        String(format: "%.2f", ratio)
    }

    /// A floor as the data file writes it: `4.5` or `3`.
    static func text(floor: Double) -> String {
        floor == floor.rounded() ? String(Int(floor)) : String(floor)
    }

    // MARK: Rules

    func problems() -> [(rule: Rule, message: String)] {
        var problems: [(rule: Rule, message: String)] = []
        problems += (read + setProblems + references()).map { (.data, $0) }
        problems += file.pairs.flatMap { belowFloor($0) ?? [] }.map { (.floor, $0) }
        problems += pendingFailures().filter(\.failures.isEmpty).map { (.pending, Self.nowPasses($0.pair)) }
        problems += completeness().map { (.roles, $0) }
        problems += tableProblems().map { (.table, $0) }
        return problems
    }

    /// The names of the data file against the catalogue, the roles and one another.
    private func references() -> [String] {
        let at = ContrastFile.at
        let all = file.pairs + file.pending
        var problems: [String] = []
        for (name, colour) in file.system.sorted(by: { $0.key < $1.key }) {
            if sets.contains(name) {
                problems.append("\(at(colour.line)) `system.\(name)` has the name of a colour set: give it another "
                                + "name.")
            }
            if !all.contains(where: { $0.foreground == name || $0.background == name }) {
                problems.append("\(at(colour.line)) `system.\(name)` is the colour of no pair: remove it.")
            }
        }
        let readSets = Set(roles.flatMap(\.sets))
        for (set, line) in file.oneValue.sorted(by: { $0.key < $1.key }) {
            if !readSets.contains(set) {
                problems.append("\(at(line)) `oneValue` names `\(set)`, which no colour role reads: remove it.")
            } else if darkSets.contains(set) {
                problems.append("\(at(line)) `oneValue` names `\(set)`, which has a dark value: remove it.")
            }
        }
        for pair in all {
            for name in [pair.foreground, pair.background] where !sets.contains(name) && file.system[name] == nil {
                problems.append("\(at(pair.line)) `\(pair.name)` takes the colour `\(name)`, which is neither a "
                                + "colour set of \(LookSources.catalogue.dropLast()) nor a key of `system`.")
            }
            guard let name = pair.role else { continue }
            guard let role = roles.first(where: { $0.name == name }) else {
                problems.append("\(at(pair.line)) `\(pair.name)` names the role `\(name)`, which neither "
                                + "Colours.swift nor FilledControl.swift declares.")
                continue
            }
            for set in role.sets where pair.foreground != set && pair.background != set {
                problems.append("\(at(pair.line)) `\(pair.name)` names the role `\(name)`, which reads the colour "
                                + "set `\(set)`; neither colour of the pair is that set.")
            }
        }
        return problems
    }

    /// Every role is named by a pair, and each colour set a role reads has a dark value or a reason in `oneValue`.
    private func completeness() -> [String] {
        let named = Set((file.pairs + file.pending).compactMap(\.role))
        var problems = roles.filter { !named.contains($0.name) }.map { role in
            "The colour role `\(role.name)` is in no pair of \(Self.path)."
        }
        for set in Set(roles.flatMap(\.sets)).sorted() where placed[set] != nil && !darkSets.contains(set) {
            if file.oneValue[set] == nil {
                problems.append("The colour set `\(set)` has no dark value and no reason in `oneValue`.")
            }
        }
        return problems
    }

    // MARK: The table of the document

    struct TableRow: Sendable {
        let line: Int
        let cells: [String]
    }

    /// The rows of the table of pairs. The part is the lines under the one heading `## Contrast` outside fenced code,
    /// up to the next heading of level one or two. Its first line that starts with `|` is the header of the table, and
    /// the next line its separator. Every line after them up to the first blank line is a row: it starts and ends with
    /// `|`, has eight cells, and its first cell is a name alone in backticks. Any other line of the table, and any line
    /// of a table after it in the part, is a problem.
    static func table(in document: String) -> (rows: [TableRow], problems: [String]) {
        let lines = document.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        var outside: [Bool] = []
        var fence: Character?
        for line in lines {
            if let mark = fenceMark(line), fence == nil || fence == mark {
                fence = fence == nil ? mark : nil
                outside.append(false)
            } else {
                outside.append(fence == nil)
            }
        }
        let headings = lines.indices.filter { outside[$0] && lines[$0] == heading }
        let wanted = "\(Ledger.document) needs one heading `\(heading)` with the table of pairs under it"
        guard let start = headings.first else { return ([], ["\(wanted): it has none."]) }
        var problems = headings.count > 1 ? ["\(wanted): it has \(headings.count)."] : []
        let end = lines.indices.first { $0 > start && outside[$0] && endsThePart(lines[$0]) } ?? lines.endIndex
        var rows: [TableRow] = []
        var read = 0
        var after = false
        func refuse(_ index: Int) {
            problems.append("\(Ledger.document):\(index + 1): the table of pairs under `\(heading)` does "
                            + "not take this line: \(lines[index])")
        }
        for index in (start + 1)..<end {
            let line = lines[index]
            if read > 0 && !after {
                if line.trimmingCharacters(in: .whitespaces).isEmpty {
                    after = true
                } else if !outside[index] {
                    refuse(index)
                    after = true
                } else if read == 1 {
                    let cells = MarkdownTable.cells(of: line)
                    if !isBordered(line) || cells.count != header.count
                        || !cells.allSatisfy({ NumberedText.whole($0, matches: ":?-+:?") }) {
                        refuse(index)
                    }
                    read = 2
                } else if isRow(line) {
                    rows.append(TableRow(line: index + 1, cells: MarkdownTable.cells(of: line)))
                } else {
                    refuse(index)
                }
            } else if outside[index] && isTableLine(line) {
                if read == 0 {
                    if !isBordered(line) || MarkdownTable.cells(of: line) != header { refuse(index) }
                    read = 1
                } else {
                    refuse(index)
                }
            }
        }
        if read == 0 { problems.append("\(wanted): the part has no table.") }
        return (rows, problems)
    }

    /// The mark of a line that opens or closes fenced code: three backticks or three tildes, after at most three
    /// spaces.
    private static func fenceMark(_ line: String) -> Character? {
        let text = line.drop { $0 == " " }
        guard line.count - text.count <= 3 else { return nil }
        if text.hasPrefix("```") { return "`" }
        if text.hasPrefix("~~~") { return "~" }
        return nil
    }

    /// A heading of level one or two, after at most three spaces: it ends the part.
    private static func endsThePart(_ line: String) -> Bool {
        NumberedText.whole(line, matches: #" {0,3}#{1,2}(?:[ \t].*)?"#)
    }

    /// A line of a table: one that starts with `|` after white space, or a separator line, which may have no outer
    /// bars.
    private static func isTableLine(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespaces).hasPrefix("|")
            || (line.contains("|") && line.contains("-") && line.allSatisfy { "|-: \t".contains($0) })
    }

    private static func isBordered(_ line: String) -> Bool {
        line.hasPrefix("|") && line.hasSuffix("|")
    }

    private static func isRow(_ line: String) -> Bool {
        let cells = MarkdownTable.cells(of: line)
        return isBordered(line) && cells.count == header.count
            && NumberedText.whole(cells[0], matches: "`[A-Za-z][A-Za-z0-9]*`")
    }

    /// One row for each pair, sorted by name as `LedgerTests` sorts its tables, and the cells of each row: the floor
    /// and the state as the data file gives them, and the ratio of each appearance with two decimals, or a dash where
    /// the pair is not computed.
    private func tableProblems() -> [String] {
        let (rows, problems) = Self.table(in: document)
        let names = rows.map { $0.cells[0].trimmingCharacters(in: CharacterSet(charactersIn: "`")) }
        var found = problems + Ledger.order(of: names, under: "Contrast")
        let byName = Dictionary(grouping: rows) { $0.cells[0].trimmingCharacters(in: CharacterSet(charactersIn: "`")) }
        let all = file.pairs + file.pending
        for name in Set(byName.keys).union(all.map(\.name)).sorted() {
            let count = byName[name]?.count ?? 0
            let pairs = all.filter { $0.name == name }
            guard count == 1, pairs.count == 1, let row = byName[name]?.first, let pair = pairs.first else {
                found.append("`\(name)` has \(Self.counted(count, "row")) in the table of \"Contrast\" and "
                             + "\(Self.counted(pairs.count, "pair")) in \(Self.path): each pair has one row.")
                continue
            }
            let floor = Self.text(floor: pair.floor)
            if row.cells[2] != floor {
                found.append("\(Ledger.document) says `\(row.cells[2])` for the floor of `\(name)`; "
                             + "\(Self.path) gives `\(floor)`.")
            }
            let state = pair.issue.map { "pending, #\($0)" } ?? "passes"
            if row.cells[7] != state {
                found.append("\(Ledger.document) says `\(row.cells[7])` for the state of `\(name)`; "
                             + "\(Self.path) gives `\(state)`.")
            }
            guard let ratios = ratios(pair) else { continue }
            for appearance in ContrastAppearance.allCases {
                let given = ratios.first { $0.appearance == appearance }.map { Self.text($0.ratio) } ?? "—"
                let said = row.cells[3 + appearance.column]
                if said != given {
                    found.append("\(Ledger.document) says \(Self.shown(said)) for `\(name)` in "
                                 + "`\(appearance.rawValue)`; the colours give \(Self.shown(given)).")
                }
            }
        }
        return found
    }

    /// A cell in a message: a ratio as `4.55`:1, a dash or any other text in backticks alone.
    private static func shown(_ cell: String) -> String {
        NumberedText.whole(cell, matches: #"[0-9]+\.[0-9]{2}"#) ? "`\(cell)`:1" : "`\(cell)`"
    }

    private static func counted(_ count: Int, _ noun: String) -> String {
        switch count {
        case 0: "no \(noun)"
        case 1: "one \(noun)"
        default: "\(count) \(noun)s"
        }
    }
}

extension Contrast {
    /// The colour roles of `Colours.swift` and `FilledControl.swift`, as `FolderNames` reads them, each with the
    /// colour sets that the code of its declaration reads (`LookRules.reads(colourSet:in:)`).
    static func roles(in sources: LookSources) -> [Role] {
        let sets = sources.colourSets.map(LookSources.setName)
        return FolderNames(sources).names.filter { name in
            name.kind == .colourRole && [LookRules.colours, LookRules.filledControl].contains(name.path)
        }.map { name in
            let lines = (sources.file(name.path)?.code ?? "")
                .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            let count = name.body.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).count
            let own = lines.dropFirst(name.line - 1).prefix(count).joined(separator: "\n")
            return Role(name: name.name, sets: sets.filter { LookRules.reads(colourSet: $0, in: own) })
        }
    }
}

// MARK: - The data file

/// `docs/design/contrast-pairs.json`, read in its one form: `system` (each colour with `light`, `dark` and `from`, or
/// `every` and `from`), `oneValue` (a colour set and its reason), `pairs` and `pending` (each pair with `name`,
/// `foreground`, `background`, `floor` and `where`, maybe `role`, and in `pending` the `issue`). A key it does not
/// know, a key that is missing, a colour that is not `#RRGGBB` and a floor that is not 3 or 4.5 are problems, with
/// their line.
struct ContrastFile: Sendable {
    struct Colour: Sendable {
        let values: [ContrastAppearance: String]
        let line: Int
    }

    struct Pair: Sendable {
        let name: String
        let foreground: String
        let background: String
        let floor: Double
        let role: String?
        let issue: Int?
        let line: Int
    }

    var system: [String: Colour] = [:]
    /// The colour sets with one value on purpose, each with the line of its reason
    var oneValue: [String: Int] = [:]
    var pairs: [Pair] = []
    var pending: [Pair] = []

    static let parts = ["system", "oneValue", "pairs", "pending"]
    private static let colourForms: [Set<String>] = [["light", "dark", "from"], ["every", "from"]]

    static func at(_ line: Int) -> String {
        "\(Contrast.path):\(line):"
    }

    static func read(_ text: String) -> (file: ContrastFile, problems: [String]) {
        var file = ContrastFile()
        var problems: [String] = []
        let root: StrictJSON.Element
        switch StrictJSON.read(text) {
        case .success(let element): root = element
        case .failure(let failure):
            return (file, ["\(at(failure.line)) the file is not JSON the check reads: \(failure.reason)."])
        }
        guard case .object(let members) = root.value else {
            return (file, ["\(at(root.line)) the file is one object of `system`, `oneValue`, `pairs` and `pending`."])
        }
        for part in parts where !members.contains(where: { $0.key == part }) {
            problems.append("\(at(root.line)) the file has no `\(part)`.")
        }
        for member in members {
            switch member.key {
            case "system": file.system = readSystem(member, &problems)
            case "oneValue": file.oneValue = readOneValue(member, &problems)
            case "pairs": file.pairs = readPairs(member, pending: false, &problems)
            case "pending": file.pending = readPairs(member, pending: true, &problems)
            default:
                problems.append("\(at(member.line)) `\(member.key)` is not a part the check knows: the file holds "
                                + "`system`, `oneValue`, `pairs` and `pending`.")
            }
        }
        var seen: Set<String> = []
        for pair in file.pairs + file.pending where !seen.insert(pair.name).inserted {
            problems.append("\(at(pair.line)) `\(pair.name)` is the name of two pairs.")
        }
        return (file, problems)
    }

    private static func readSystem(_ part: StrictJSON.Member, _ problems: inout [String]) -> [String: Colour] {
        guard case .object(let colours) = part.value else {
            problems.append("\(at(part.line)) `system` is an object: one member for each colour of the system.")
            return [:]
        }
        let form = "a colour of the system has `light`, `dark` and `from`, or `every` and `from`"
        var read: [String: Colour] = [:]
        for colour in colours {
            let name = "system.\(colour.key)"
            guard case .object(let keys) = colour.value else {
                problems.append("\(at(colour.line)) `\(name)` is \(shown(colour.value)): \(form).")
                continue
            }
            var values: [String: String] = [:]
            var valid = true
            for key in keys {
                switch key.key {
                case "light", "dark", "every":
                    if case .string(let hex) = key.value, NumberedText.whole(hex, matches: "#[0-9A-F]{6}") {
                        values[key.key] = hex
                    } else {
                        problems.append("\(at(key.line)) `\(name).\(key.key)` is \(shown(key.value)), not a colour "
                                        + "written `#RRGGBB`.")
                        valid = false
                    }
                case "from":
                    if case .string(let words) = key.value, words.contains(where: \.isLetter) { continue }
                    problems.append("\(at(key.line)) `\(name).from` is \(shown(key.value)): say where the value "
                                    + "was measured.")
                    valid = false
                default:
                    problems.append("\(at(key.line)) `\(name)` has `\(key.key)`, a key the check does not know: "
                                    + "\(form).")
                    valid = false
                }
            }
            let known = Set(keys.map(\.key)).intersection(["light", "dark", "every", "from"])
            if !colourForms.contains(known) {
                let listed = known.sorted().map { "`\($0)`" }.joined(separator: ", ")
                problems.append("\(at(colour.line)) `\(name)` has \(listed.isEmpty ? "no key" : listed); \(form).")
                valid = false
            }
            guard valid else { continue }
            if let every = values["every"] {
                let all = Dictionary(uniqueKeysWithValues: ContrastAppearance.allCases.map { ($0, every) })
                read[colour.key] = Colour(values: all, line: colour.line)
            } else if let light = values["light"], let dark = values["dark"] {
                read[colour.key] = Colour(values: [.light: light, .dark: dark], line: colour.line)
            }
        }
        return read
    }

    private static func readOneValue(_ part: StrictJSON.Member, _ problems: inout [String]) -> [String: Int] {
        guard case .object(let sets) = part.value else {
            problems.append("\(at(part.line)) `oneValue` is an object: each colour set with one value, and its "
                            + "reason.")
            return [:]
        }
        var read: [String: Int] = [:]
        for set in sets {
            if case .string(let words) = set.value, words.contains(where: \.isLetter) {
                read[set.key] = set.line
            } else {
                problems.append("\(at(set.line)) `oneValue.\(set.key)` is \(shown(set.value)): say why the set has "
                                + "one value.")
            }
        }
        return read
    }

    private static func readPairs(_ part: StrictJSON.Member, pending: Bool, _ problems: inout [String]) -> [Pair] {
        guard case .array(let elements) = part.value else {
            problems.append("\(at(part.line)) `\(part.key)` is a list of pairs.")
            return []
        }
        var read: [Pair] = []
        for (offset, element) in elements.enumerated() {
            guard case .object(let keys) = element.value else {
                problems.append("\(at(element.line)) `\(part.key)[\(offset)]` is \(shown(element.value)): a pair is "
                                + "an object.")
                continue
            }
            let named: String? = keys.first { $0.key == "name" }.flatMap { key in
                guard case .string(let name) = key.value,
                      NumberedText.whole(name, matches: "[A-Za-z][A-Za-z0-9]*") else { return nil }
                return name
            }
            let label = named.map { "`\($0)`" } ?? "`\(part.key)[\(offset)]`"
            var strings: [String: String] = [:]
            var floor: Double?
            var issue: Int?
            var valid = true
            func refuse(_ line: Int, _ text: String) {
                problems.append("\(at(line)) \(text)")
                valid = false
            }
            for key in keys {
                switch key.key {
                case "name" where named == nil:
                    refuse(key.line, "\(label) has the name \(shown(key.value)): a name is letters and digits, a "
                                     + "letter first.")
                case "name":
                    continue
                case "foreground", "background", "role", "where":
                    if case .string(let text) = key.value, text.contains(where: \.isLetter) {
                        strings[key.key] = text
                    } else {
                        refuse(key.line, "\(label) has \(shown(key.value)) for `\(key.key)`: it takes words.")
                    }
                case "floor":
                    if case .number(let value) = key.value, value == 3 || value == 4.5 {
                        floor = value
                    } else {
                        refuse(key.line, "the floor of \(label) is \(shown(key.value)), not 3 or 4.5: 4.5 for text, "
                                         + "3 for a symbol or large text.")
                    }
                case "issue" where !pending:
                    refuse(key.line, "\(label) has `issue`, which only a pending pair has.")
                case "issue":
                    if case .number(let value) = key.value, value >= 1, value < 100_000, value == value.rounded() {
                        issue = Int(value)
                    } else {
                        refuse(key.line, "the issue of \(label) is \(shown(key.value)), not the number of an issue.")
                    }
                default:
                    refuse(key.line, "\(label) has `\(key.key)`, a key the check does not know: a pair has `name`, "
                                     + "`foreground`, `background`, `floor`, `where`, maybe `role`, and when it is "
                                     + "pending `issue`.")
                }
            }
            let needed = ["name", "foreground", "background", "floor", "where"] + (pending ? ["issue"] : [])
            for key in needed where !keys.contains(where: { $0.key == key }) {
                refuse(element.line, "\(label) has no `\(key)`.")
            }
            guard valid, let name = named, let foreground = strings["foreground"],
                  let background = strings["background"], let floor else { continue }
            read.append(Pair(name: name, foreground: foreground, background: background, floor: floor,
                             role: strings["role"], issue: issue, line: element.line))
        }
        return read
    }

    /// A value of the data file in a message.
    private static func shown(_ value: StrictJSON.Value) -> String {
        switch value {
        case .string(let text): "`\"\(text)\"`"
        case .number(let number) where number == number.rounded() && abs(number) < 1e15: "`\(Int(number))`"
        case .number(let number): "`\(number)`"
        case .bool(let flag): "`\(flag)`"
        case .null: "`null`"
        case .object: "an object"
        case .array: "a list"
        }
    }
}

// MARK: - JSON read in one closed form

/// A JSON text read strictly: each value with the line where it starts, the members of an object in their order. A
/// key written twice in one object, anything after the value, and anything that is not JSON fail, with the line.
/// `JSONDecoder` and `JSONSerialization` keep one of two members of the same key and say nothing.
enum StrictJSON {
    indirect enum Value: Equatable, Sendable {
        case object([Member])
        case array([Element])
        case string(String)
        case number(Double)
        case bool(Bool)
        case null
    }

    struct Member: Equatable, Sendable {
        let key: String
        let line: Int
        let value: Value
    }

    struct Element: Equatable, Sendable {
        let line: Int
        let value: Value
    }

    struct Failure: Error, Equatable, Sendable {
        let line: Int
        let reason: String
    }

    static func read(_ text: String) -> Result<Element, Failure> {
        var reader = Reader(scalars: Array(text.unicodeScalars))
        do throws(Failure) {
            reader.skipSpace()
            let line = reader.line
            let value = try reader.value()
            reader.skipSpace()
            guard reader.atEnd else { throw Failure(line: reader.line, reason: "text after the value") }
            return .success(Element(line: line, value: value))
        } catch {
            return .failure(error)
        }
    }

    private struct Reader {
        let scalars: [Unicode.Scalar]
        var index = 0
        var line = 1

        var atEnd: Bool { index >= scalars.count }
        var current: Unicode.Scalar? { atEnd ? nil : scalars[index] }

        mutating func skipSpace() {
            while let scalar = current, scalar == " " || scalar == "\t" || scalar == "\n" || scalar == "\r" {
                if scalar == "\n" { line += 1 }
                index += 1
            }
        }

        func failure(_ reason: String) -> Failure {
            Failure(line: line, reason: reason)
        }

        mutating func value() throws(Failure) -> Value {
            guard let scalar = current else { throw failure("a value is expected") }
            switch scalar {
            case "{": return try object()
            case "[": return try array()
            case "\"": return .string(try string())
            case "t":
                try word("true")
                return .bool(true)
            case "f":
                try word("false")
                return .bool(false)
            case "n":
                try word("null")
                return .null
            case "-", "0"..."9": return .number(try number())
            default: throw failure("a value is expected")
            }
        }

        mutating func object() throws(Failure) -> Value {
            index += 1
            var members: [Member] = []
            skipSpace()
            if current == "}" {
                index += 1
                return .object(members)
            }
            while true {
                skipSpace()
                guard current == "\"" else { throw failure("a key in quotes is expected") }
                let start = line
                let key = try string()
                if members.contains(where: { $0.key == key }) {
                    throw Failure(line: start, reason: "the key `\(key)` is written twice in one object")
                }
                skipSpace()
                guard current == ":" else { throw failure("`:` is expected after a key") }
                index += 1
                skipSpace()
                let value = try value()
                members.append(Member(key: key, line: start, value: value))
                skipSpace()
                switch current {
                case ",": index += 1
                case "}":
                    index += 1
                    return .object(members)
                default: throw failure("`,` or `}` is expected")
                }
            }
        }

        mutating func array() throws(Failure) -> Value {
            index += 1
            var elements: [Element] = []
            skipSpace()
            if current == "]" {
                index += 1
                return .array(elements)
            }
            while true {
                skipSpace()
                let start = line
                let value = try value()
                elements.append(Element(line: start, value: value))
                skipSpace()
                switch current {
                case ",": index += 1
                case "]":
                    index += 1
                    return .array(elements)
                default: throw failure("`,` or `]` is expected")
                }
            }
        }

        mutating func string() throws(Failure) -> String {
            index += 1
            var text = String.UnicodeScalarView()
            while true {
                guard let scalar = current else { throw failure("a string has no end") }
                index += 1
                switch scalar {
                case "\"":
                    return String(text)
                case "\\":
                    guard let escape = current else { throw failure("a string has no end") }
                    index += 1
                    switch escape {
                    case "\"", "\\", "/": text.append(escape)
                    case "b": text.append("\u{8}")
                    case "f": text.append("\u{C}")
                    case "n": text.append("\n")
                    case "r": text.append("\r")
                    case "t": text.append("\t")
                    case "u": text.append(try escaped())
                    default: throw failure("`\\\(escape)` is no escape of JSON")
                    }
                default:
                    guard scalar.value >= 0x20 else { throw failure("a string holds a control character") }
                    text.append(scalar)
                }
            }
        }

        /// The scalar of `\uXXXX`, after the `u`; a high surrogate takes the low one that follows it.
        mutating func escaped() throws(Failure) -> Unicode.Scalar {
            let unit = try hexUnit()
            if (0xDC00...0xDFFF).contains(unit) { throw failure("a lone surrogate") }
            guard (0xD800...0xDBFF).contains(unit) else {
                guard let scalar = Unicode.Scalar(unit) else { throw failure("a lone surrogate") }
                return scalar
            }
            guard current == "\\", index + 1 < scalars.count, scalars[index + 1] == "u" else {
                throw failure("a lone surrogate")
            }
            index += 2
            let low = try hexUnit()
            guard (0xDC00...0xDFFF).contains(low),
                  let scalar = Unicode.Scalar(0x10000 + ((unit - 0xD800) << 10) + (low - 0xDC00)) else {
                throw failure("a lone surrogate")
            }
            return scalar
        }

        mutating func hexUnit() throws(Failure) -> UInt32 {
            guard index + 4 <= scalars.count else { throw failure("`\\u` takes four hexadecimal digits") }
            let digits = scalars[index..<index + 4]
            guard digits.allSatisfy({ $0.properties.isASCIIHexDigit }),
                  let unit = UInt32(String(String.UnicodeScalarView(digits)), radix: 16) else {
                throw failure("`\\u` takes four hexadecimal digits")
            }
            index += 4
            return unit
        }

        mutating func number() throws(Failure) -> Double {
            let start = index
            if current == "-" { index += 1 }
            guard let first = current, Self.isDigit(first) else { throw failure("a digit is expected") }
            index += 1
            if first != "0" { skipDigits() }
            if current == "." {
                index += 1
                try digits()
            }
            if current == "e" || current == "E" {
                index += 1
                if current == "+" || current == "-" { index += 1 }
                try digits()
            }
            guard let value = Double(String(String.UnicodeScalarView(scalars[start..<index]))) else {
                throw failure("a number is expected")
            }
            return value
        }

        mutating func digits() throws(Failure) {
            guard let digit = current, Self.isDigit(digit) else { throw failure("a digit is expected") }
            skipDigits()
        }

        mutating func skipDigits() {
            while let digit = current, Self.isDigit(digit) { index += 1 }
        }

        mutating func word(_ wanted: String) throws(Failure) {
            let expected = Array(wanted.unicodeScalars)
            guard index + expected.count <= scalars.count,
                  Array(scalars[index..<index + expected.count]) == expected else {
                throw failure("a value is expected")
            }
            index += expected.count
        }

        static func isDigit(_ scalar: Unicode.Scalar) -> Bool {
            scalar.value >= 0x30 && scalar.value <= 0x39
        }
    }
}

// MARK: - The planted samples

/// A small data file, its colour sets, its roles and a small document (SPEC.md, slice 3): the base passes every rule,
/// and each sample changes one thing.
struct PlantedContrast: Sendable, CustomStringConvertible {
    typealias Variant = FilledControlColourTests.Variant

    let what: String
    let data: String
    let sets: [String: [Variant]]
    let roles: [Contrast.Role]
    let document: String
    /// The text a problem must hold, or nil when the sample passes every rule
    let message: String?

    var description: String { what }

    var contrast: Contrast {
        Contrast(data: data, document: document, roles: roles, sets: sets.keys.sorted()) { name in sets[name] ?? [] }
    }

    /// The text a change of a sample gives when the text it replaces does not stand once in the base.
    static let unapplied = "A CHANGE OF THE SAMPLE DID NOT APPLY"

    static func variant(_ hex: String, space: String = "srgb", alpha: Double = 1, _ appearances: String...) -> Variant {
        let colour = Contrast.variant(hex: hex)
        return Variant(red: colour.red, green: colour.green, blue: colour.blue, appearances: appearances, alpha: alpha,
                       colourSpace: space)
    }

    static let data = """
        {
          "system": {
            "white": { "every": "#FFFFFF", "from": "a stop of the walk" },
            "ground": { "light": "#FFFFFF", "dark": "#000000", "from": "another stop" }
          },
          "oneValue": {
            "DeepFill": "One deep value, so that white reads on it."
          },
          "pairs": [
            { "name": "deepLabel", "foreground": "white", "background": "DeepFill", "floor": 4.5, "role": "deepFill",
              "where": "the label of a filled button" }
          ],
          "pending": [
            { "name": "paleMark", "foreground": "white", "background": "PaleFill", "floor": 3, "issue": 702,
              "where": "a pale mark" },
            { "name": "inkOnGround", "foreground": "InkFill", "background": "ground", "floor": 4.5, "role": "ink",
              "issue": 704, "where": "ink on the ground" }
          ]
        }
        """

    static let sets: [String: [Variant]] = [
        "DeepFill": [variant("#008575")],
        "PaleFill": [variant("#ABABAB"), variant("#ABABAB", "dark")],
        "InkFill": [variant("#777777"), variant("#000000", "dark"), variant("#000000", "high"),
                    variant("#000000", "dark", "high")],
    ]

    static let roles = [Contrast.Role(name: "deepFill", sets: ["DeepFill"]), Contrast.Role(name: "ink", sets: [])]

    static let document = """
        # The design system

        ## Symbols

        Text.

        ## Contrast

        A pair is a colour and its ground.

        | Pair | Where | Floor | Light | Dark | Light with more contrast | Dark with more contrast | State |
        |---|---|---|---|---|---|---|---|
        | `deepLabel` | A label. | 4.5 | 4.55 | 4.55 | 4.55 | 4.55 | passes |
        | `inkOnGround` | Ink. | 4.5 | 4.48 | 1.00 | — | — | pending, #704 |
        | `paleMark` | A mark. | 3 | 2.30 | 2.30 | — | — | pending, #702 |

        A pending pair is known to fail.

        - A ratio has two decimals.

        ## Tokens

        """

    static var base: Contrast {
        PlantedContrast(what: "base", data: data, sets: sets, roles: roles, document: document, message: nil).contrast
    }

    private static func sample(_ what: String, data: String = PlantedContrast.data,
                               sets: [String: [Variant]] = PlantedContrast.sets,
                               roles: [Contrast.Role] = PlantedContrast.roles,
                               document: String = PlantedContrast.document, _ message: String?) -> PlantedContrast {
        PlantedContrast(what: what, data: data, sets: sets, roles: roles, document: document, message: message)
    }

    /// `text` with `old` replaced by `new`, or `unapplied` when `old` does not stand in it once.
    private static func changing(_ text: String, _ old: String, _ new: String) -> String {
        text.components(separatedBy: old).count == 2 ? text.replacingOccurrences(of: old, with: new) : unapplied
    }

    private static func changedData(_ old: String, _ new: String) -> String {
        changing(data, old, new)
    }

    private static func changedDocument(_ old: String, _ new: String) -> String {
        changing(document, old, new)
    }

    /// The sets of the base with `name` given `values`.
    private static func setting(_ name: String, _ values: [Variant]) -> [String: [Variant]] {
        sets.merging([name: values]) { $1 }
    }

    private static let deepRow = "| `deepLabel` | A label. | 4.5 | 4.55 | 4.55 | 4.55 | 4.55 | passes |"
    private static let deepRowLightAndDark = "| `deepLabel` | A label. | 4.5 | 4.55 | 4.55 | — | — | passes |"
    private static let paleRow = "| `paleMark` | A mark. | 3 | 2.30 | 2.30 | — | — | pending, #702 |"
    private static let inkRow = "| `inkOnGround` | Ink. | 4.5 | 4.48 | 1.00 | — | — | pending, #704 |"
    private static let oneValueLine = #""DeepFill": "One deep value, so that white reads on it.""#

    static let samples: [PlantedContrast] = floorSamples + roleSamples + systemSamples + pairSamples + tableSamples

    // MARK: Floors

    private static let floorSamples: [PlantedContrast] = [
        sample("a pair at 4.42 under its floor 4.5 fails in light", sets: setting("DeepFill", [variant("#787878")]),
               "`deepLabel`: `white` on `DeepFill` reaches `4.42`:1 in `light`; the floor is `4.5`:1."),
        sample("a colour set with one value is computed in dark with more contrast too",
               sets: setting("DeepFill", [variant("#787878")]),
               "`deepLabel`: `white` on `DeepFill` reaches `4.42`:1 in `dark with more contrast`; the floor is "
                   + "`4.5`:1."),
        sample("a pair that passes in light and fails in dark fails in dark",
               sets: setting("DeepFill", [variant("#008575"), variant("#ABABAB", "dark")]),
               "`deepLabel`: `white` on `DeepFill` reaches `2.30`:1 in `dark`; the floor is `4.5`:1."),
        sample("a pair that fails only in light with more contrast fails",
               sets: setting("DeepFill", [variant("#008575"), variant("#008575", "dark"), variant("#ABABAB", "high"),
                                          variant("#008575", "dark", "high")]),
               "`deepLabel`: `white` on `DeepFill` reaches `2.30`:1 in `light with more contrast`; the floor is "
                   + "`4.5`:1."),
        sample("a pair that fails only in dark with more contrast fails",
               sets: setting("DeepFill", [variant("#008575"), variant("#008575", "dark"), variant("#008575", "high"),
                                          variant("#ABABAB", "dark", "high")]),
               "`deepLabel`: `white` on `DeepFill` reaches `2.30`:1 in `dark with more contrast`; the floor is "
                   + "`4.5`:1."),
        sample("a symbol at 3.03 over the floor 3 passes",
               data: changedData(#""DeepFill", "floor": 4.5"#, #""DeepFill", "floor": 3"#),
               sets: setting("DeepFill", [variant("#949494")]),
               document: changedDocument("| 4.5 | 4.55 | 4.55 | 4.55 | 4.55 |", "| 3 | 3.03 | 3.03 | 3.03 | 3.03 |"),
               nil),
        sample("a symbol at 2.995, written 3.00, is under the floor 3",
               data: changedData(#""DeepFill", "floor": 4.5"#, #""DeepFill", "floor": 3"#),
               sets: setting("DeepFill", [variant("#959595")]),
               "`deepLabel`: `white` on `DeepFill` reaches `3.00`:1 in `light`; the floor is `3`:1."),
        sample("a pending pair at 5.02 over its floor 4.5 must leave the list",
               data: changedData(#""PaleFill", "floor": 3,"#, #""PaleFill", "floor": 4.5,"#),
               sets: setting("PaleFill", [variant("#6F6F6F"), variant("#6F6F6F", "dark")]),
               "`paleMark` now reaches its floor in every appearance: remove it from `pending` (issue #702)."),
        sample("a pending pair that passes in light and fails in dark stays pending",
               sets: setting("PaleFill", [variant("#6F6F6F"), variant("#ABABAB", "dark")]),
               document: changedDocument(paleRow, "| `paleMark` | A mark. | 3 | 5.02 | 2.30 | — | — | pending, #702 |"),
               nil),
    ]

    // MARK: Roles

    private static let roleSamples: [PlantedContrast] = [
        sample("a role in no pair fails", roles: roles + [Contrast.Role(name: "planted", sets: [])],
               "The colour role `planted` is in no pair of docs/design/contrast-pairs.json."),
        sample("a set a role reads, with no dark value and no reason, fails", data: changedData(oneValueLine, ""),
               "The colour set `DeepFill` has no dark value and no reason in `oneValue`."),
        sample("a set a role reads, with a dark value, needs no reason", data: changedData(oneValueLine, ""),
               sets: setting("DeepFill", [variant("#008575"), variant("#008575", "dark")]),
               document: changedDocument(deepRow, deepRowLightAndDark), nil),
        sample("a set no role reads needs no dark value and no reason", data: changedData(oneValueLine, ""),
               roles: [Contrast.Role(name: "deepFill", sets: []), Contrast.Role(name: "ink", sets: [])], nil),
        sample("a pair names a role that is not declared",
               data: changedData(#""role": "deepFill""#, #""role": "deepFil""#),
               "docs/design/contrast-pairs.json:10: `deepLabel` names the role `deepFil`, which neither Colours.swift "
                   + "nor FilledControl.swift declares."),
        sample("a pair names a role that reads a set that is neither of its colours",
               roles: [Contrast.Role(name: "deepFill", sets: ["DeepFill"]),
                       Contrast.Role(name: "ink", sets: ["PaleFill"])],
               "docs/design/contrast-pairs.json:16: `inkOnGround` names the role `ink`, which reads the colour set "
                   + "`PaleFill`; neither colour of the pair is that set."),
        sample("a pair names a role that reads its foreground",
               roles: [Contrast.Role(name: "deepFill", sets: ["DeepFill"]),
                       Contrast.Role(name: "ink", sets: ["InkFill"])], nil),
        sample("oneValue names a set that has a dark value",
               sets: setting("DeepFill", [variant("#008575"), variant("#008575", "dark")]),
               document: changedDocument(deepRow, deepRowLightAndDark),
               "docs/design/contrast-pairs.json:7: `oneValue` names `DeepFill`, which has a dark value: remove it."),
        sample("oneValue names a set no role reads",
               roles: [Contrast.Role(name: "deepFill", sets: []), Contrast.Role(name: "ink", sets: [])],
               "docs/design/contrast-pairs.json:7: `oneValue` names `DeepFill`, which no colour role reads: "
                   + "remove it."),
        sample("a set that has no value for light cannot be placed",
               sets: setting("PaleFill", [variant("#ABABAB", "dark")]),
               "The colour set `PaleFill` cannot be placed in the four appearances: it has values for dark;"),
        sample("a set with two values for light cannot be placed",
               sets: setting("PaleFill", [variant("#ABABAB"), variant("#ABABAB")]),
               "The colour set `PaleFill` cannot be placed in the four appearances: it has values for any, any;"),
        sample("a set with no value cannot be placed", sets: setting("PaleFill", []),
               "The colour set `PaleFill` cannot be placed in the four appearances: it has no value;"),
        sample("a set with a value in display-p3 cannot be placed",
               sets: setting("PaleFill", [variant("#ABABAB"), variant("#ABABAB", space: "display-p3", "dark")]),
               "The colour set `PaleFill` cannot be placed in the four appearances: a value is in `display-p3` with "
                   + "the alpha `1`; the check computes values in `srgb` with the alpha `1`."),
        sample("a set with a value in extended-srgb cannot be placed",
               sets: setting("PaleFill", [variant("#ABABAB", space: "extended-srgb"), variant("#ABABAB", "dark")]),
               "a value is in `extended-srgb` with the alpha `1`;"),
        sample("a set with a translucent value cannot be placed",
               sets: setting("PaleFill", [variant("#ABABAB"), variant("#ABABAB", alpha: 0.5, "dark")]),
               "The colour set `PaleFill` cannot be placed in the four appearances: a value is in `srgb` with the "
                   + "alpha `0.5`;"),
        sample("a set with a value of the alpha 0.999 cannot be placed",
               sets: setting("PaleFill", [variant("#ABABAB", alpha: 0.999), variant("#ABABAB", "dark")]),
               "a value is in `srgb` with the alpha `0.999`;"),
    ]

    // MARK: The file and its colours of the system

    private static let systemSamples: [PlantedContrast] = [
        sample("a part the file does not know", data: changedData(#""oneValue": {"#, #""oneValues": {"#),
               "docs/design/contrast-pairs.json:6: `oneValues` is not a part the check knows"),
        sample("a missing part", data: changedData("  \"oneValue\": {\n    \(oneValueLine)\n  },\n", ""),
               "docs/design/contrast-pairs.json:1: the file has no `oneValue`."),
        sample("a file that is a list", data: "[\n]",
               "docs/design/contrast-pairs.json:1: the file is one object of `system`, `oneValue`, `pairs` and "
                   + "`pending`."),
        sample("a file that is not JSON",
               data: changedData(#""where": "a pale mark" },"#, #""where": "a pale mark" },,"#),
               "docs/design/contrast-pairs.json:15: the file is not JSON the check reads: a value is expected."),
        sample("a key written twice", data: changedData(#""ground": {"#, #""white": {"#),
               "docs/design/contrast-pairs.json:4: the file is not JSON the check reads: the key `white` is written "
                   + "twice in one object."),
        sample("system is a list", data: changedData(#""system": {"#, #""system": [], "spare": {"#),
               "docs/design/contrast-pairs.json:2: `system` is an object: one member for each colour of the system."),
        sample("a colour of the system that is a string",
               data: changedData(##"{ "light": "#FFFFFF", "dark": "#000000", "from": "another stop" }"##,
                                 ##""#FFFFFF""##),
               "docs/design/contrast-pairs.json:4: `system.ground` is `\"#FFFFFF\"`: a colour of the system has "
                   + "`light`, `dark` and `from`, or `every` and `from`."),
        sample("a key a colour of the system does not know",
               data: changedData(##""from": "another stop""##, ##""from": "another stop", "high": "#000000""##),
               "docs/design/contrast-pairs.json:4: `system.ground` has `high`, a key the check does not know"),
        sample("a colour of the system with light and no dark", data: changedData(##""dark": "#000000", "##, ""),
               "docs/design/contrast-pairs.json:4: `system.ground` has `from`, `light`; a colour of the system has"),
        sample("a colour of the system with every and light",
               data: changedData(##"{ "every": "#FFFFFF","##, ##"{ "every": "#FFFFFF", "light": "#FFFFFF","##),
               "docs/design/contrast-pairs.json:3: `system.white` has `every`, `from`, `light`; a colour of the"),
        sample("a colour of the system with no from", data: changedData(#", "from": "another stop""#, ""),
               "docs/design/contrast-pairs.json:4: `system.ground` has `dark`, `light`; a colour of the system has"),
        sample("a colour of the system with no key",
               data: changedData(##"{ "light": "#FFFFFF", "dark": "#000000", "from": "another stop" }"##, "{}"),
               "docs/design/contrast-pairs.json:4: `system.ground` has no key; a colour of the system has"),
        sample("a from with no words", data: changedData(#""from": "another stop""#, #""from": "  ""#),
               "docs/design/contrast-pairs.json:4: `system.ground.from` is `\"  \"`: say where the value was "
                   + "measured."),
        sample("a value in lower case", data: changedData(##""dark": "#000000""##, ##""dark": "#00000a""##),
               "docs/design/contrast-pairs.json:4: `system.ground.dark` is `\"#00000a\"`, not a colour written "
                   + "`#RRGGBB`."),
        sample("a value with five digits", data: changedData(##""dark": "#000000""##, ##""dark": "#00000""##),
               "`system.ground.dark` is `\"#00000\"`, not a colour written `#RRGGBB`."),
        sample("a value with seven digits", data: changedData(##""dark": "#000000""##, ##""dark": "#0000000""##),
               "`system.ground.dark` is `\"#0000000\"`, not a colour written `#RRGGBB`."),
        sample("a value with no hash", data: changedData(##""dark": "#000000""##, ##""dark": "0000000""##),
               "`system.ground.dark` is `\"0000000\"`, not a colour written `#RRGGBB`."),
        sample("a value that is no hexadecimal", data: changedData(##""dark": "#000000""##, ##""dark": "#00000G""##),
               "`system.ground.dark` is `\"#00000G\"`, not a colour written `#RRGGBB`."),
        sample("a value that is a number", data: changedData(##""dark": "#000000""##, ##""dark": 0"##),
               "`system.ground.dark` is `0`, not a colour written `#RRGGBB`."),
        sample("a value with digits and capital letters passes",
               data: changedData(##""dark": "#000000""##, ##""dark": "#0A0B0C""##),
               document: changedDocument("| 4.48 | 1.00 |", "| 4.48 | 1.07 |"), nil),
        sample("a colour of the system that no pair takes",
               data: changedData(#""from": "another stop" }"#, #""from": "another stop" },"# + "\n"
                                 + ##"    "spare": { "every": "#000000", "from": "a stop" }"##),
               "docs/design/contrast-pairs.json:5: `system.spare` is the colour of no pair: remove it."),
        sample("a colour of the system with the name of a colour set",
               data: changedData(#""white": {"#, #""PaleFill": {"#)
                .replacingOccurrences(of: #""foreground": "white""#, with: #""foreground": "PaleFill""#),
               "docs/design/contrast-pairs.json:3: `system.PaleFill` has the name of a colour set: give it another "
                   + "name."),
        sample("oneValue is a list", data: changedData(#""oneValue": {"#, #""oneValue": [], "spare": {"#),
               "docs/design/contrast-pairs.json:6: `oneValue` is an object: each colour set with one value, and its "
                   + "reason."),
        sample("a reason with no words",
               data: changedData(#""One deep value, so that white reads on it.""#, #"" ""#),
               "docs/design/contrast-pairs.json:7: `oneValue.DeepFill` is `\" \"`: say why the set has one value."),
    ]

    // MARK: The pairs

    private static let pairSamples: [PlantedContrast] = [
        sample("pairs is an object", data: changedData(#""pairs": ["#, #""pairs": {}, "spare": ["#),
               "docs/design/contrast-pairs.json:9: `pairs` is a list of pairs."),
        sample("pending is an object", data: changedData(#""pending": ["#, #""pending": {}, "spare": ["#),
               "docs/design/contrast-pairs.json:13: `pending` is a list of pairs."),
        sample("a pair that is a string", data: changedData(#""pairs": ["#, #""pairs": [ "deepLabel","#),
               "docs/design/contrast-pairs.json:9: `pairs[0]` is `\"deepLabel\"`: a pair is an object."),
        sample("a pair with a key the check does not know",
               data: changedData(#""where": "a pale mark""#, #""where": "a pale mark", "note": "x""#),
               "docs/design/contrast-pairs.json:15: `paleMark` has `note`, a key the check does not know"),
        sample("a pair with no where", data: changedData(",\n      \"where\": \"a pale mark\"", ""),
               "docs/design/contrast-pairs.json:14: `paleMark` has no `where`."),
        sample("a pair with no floor", data: changedData(#""PaleFill", "floor": 3,"#, #""PaleFill","#),
               "docs/design/contrast-pairs.json:14: `paleMark` has no `floor`."),
        sample("a pair with no name", data: changedData(#"{ "name": "paleMark", "#, "{ "),
               "docs/design/contrast-pairs.json:14: `pending[0]` has no `name`."),
        sample("a pair with no foreground",
               data: changedData(#""name": "paleMark", "foreground": "white", "#, #""name": "paleMark", "#),
               "docs/design/contrast-pairs.json:14: `paleMark` has no `foreground`."),
        sample("a pair with no background", data: changedData(#""background": "PaleFill", "#, ""),
               "docs/design/contrast-pairs.json:14: `paleMark` has no `background`."),
        sample("a pending pair with no issue", data: changedData(#""floor": 3, "issue": 702,"#, #""floor": 3,"#),
               "docs/design/contrast-pairs.json:14: `paleMark` has no `issue`."),
        sample("a pair that passes with an issue",
               data: changedData(#""role": "deepFill","#, #""role": "deepFill", "issue": 7,"#),
               "docs/design/contrast-pairs.json:10: `deepLabel` has `issue`, which only a pending pair has."),
        sample("a name that is two words", data: changedData(#""name": "paleMark""#, #""name": "pale mark""#),
               "docs/design/contrast-pairs.json:14: `pending[0]` has the name `\"pale mark\"`: a name is letters and "
                   + "digits, a letter first."),
        sample("a name that starts with a digit", data: changedData(#""name": "paleMark""#, #""name": "2paleMark""#),
               "`pending[0]` has the name `\"2paleMark\"`"),
        sample("a name with a dash", data: changedData(#""name": "paleMark""#, #""name": "pale-mark""#),
               "`pending[0]` has the name `\"pale-mark\"`"),
        sample("a name with a digit after its first letter passes",
               data: changedData(#""name": "paleMark""#, #""name": "paleMark2""#),
               document: changedDocument("| `paleMark` |", "| `paleMark2` |"), nil),
        sample("two pairs of one name", data: changedData(#""name": "inkOnGround""#, #""name": "paleMark""#),
               "docs/design/contrast-pairs.json:16: `paleMark` is the name of two pairs."),
        sample("a floor of 3.5", data: changedData(#""PaleFill", "floor": 3,"#, #""PaleFill", "floor": 3.5,"#),
               "docs/design/contrast-pairs.json:14: the floor of `paleMark` is `3.5`, not 3 or 4.5: 4.5 for text, 3 "
                   + "for a symbol or large text."),
        sample("a floor written as a string",
               data: changedData(#""PaleFill", "floor": 3,"#, #""PaleFill", "floor": "3","#),
               "the floor of `paleMark` is `\"3\"`, not 3 or 4.5"),
        sample("a floor written 3.0 is 3",
               data: changedData(#""PaleFill", "floor": 3,"#, #""PaleFill", "floor": 3.0,"#), nil),
        sample("an issue written as a string", data: changedData(#""issue": 702"#, #""issue": "702""#),
               "the issue of `paleMark` is `\"702\"`, not the number of an issue."),
        sample("an issue of 0", data: changedData(#""issue": 702"#, #""issue": 0"#),
               "the issue of `paleMark` is `0`, not the number of an issue."),
        sample("an issue of 7.5", data: changedData(#""issue": 702"#, #""issue": 7.5"#),
               "the issue of `paleMark` is `7.5`, not the number of an issue."),
        sample("an issue too large to be one", data: changedData(#""issue": 702"#, #""issue": 100000"#),
               "the issue of `paleMark` is `100000`, not the number of an issue."),
        sample("a foreground that is a number",
               data: changedData(#""foreground": "white", "background": "PaleFill""#,
                                 #""foreground": 1, "background": "PaleFill""#),
               "`paleMark` has `1` for `foreground`: it takes words."),
        sample("a where with no words", data: changedData(#""where": "a pale mark""#, #""where": "  ""#),
               "`paleMark` has `\"  \"` for `where`: it takes words."),
        sample("a colour that is neither a set nor a key of system",
               data: changedData(#""background": "PaleFill""#, #""background": "PaleFil""#),
               "docs/design/contrast-pairs.json:14: `paleMark` takes the colour `PaleFil`, which is neither a colour "
                   + "set of PrestoCV/Assets.xcassets nor a key of `system`."),
    ]

    // MARK: The table

    private static let tableSamples: [PlantedContrast] = [
        sample("a ratio cell that differs",
               document: changedDocument("| 4.55 | passes", "| 4.56 | passes"),
               "docs/design/design-system.md says `4.56`:1 for `deepLabel` in `dark with more contrast`; the colours "
                   + "give `4.55`:1."),
        sample("a ratio with one decimal", document: changedDocument("| 3 | 2.30 |", "| 3 | 2.3 |"),
               "docs/design/design-system.md says `2.3` for `paleMark` in `light`; the colours give `2.30`:1."),
        sample("a ratio where the pair is not computed",
               document: changedDocument("| 2.30 | — | — | pending, #702", "| 2.30 | 2.30 | — | pending, #702"),
               "docs/design/design-system.md says `2.30`:1 for `paleMark` in `light with more contrast`; the colours "
                   + "give `—`."),
        sample("a dash where the pair is computed", document: changedDocument("| 4.55 | passes", "| — | passes"),
               "docs/design/design-system.md says `—` for `deepLabel` in `dark with more contrast`; the colours give "
                   + "`4.55`:1."),
        sample("a floor cell that differs", document: changedDocument("| A mark. | 3 |", "| A mark. | 3.0 |"),
               "docs/design/design-system.md says `3.0` for the floor of `paleMark`; docs/design/contrast-pairs.json "
                   + "gives `3`."),
        sample("a state cell that says passes for a pending pair",
               document: changedDocument("— | pending, #702 |", "— | passes |"),
               "docs/design/design-system.md says `passes` for the state of `paleMark`; "
                   + "docs/design/contrast-pairs.json gives `pending, #702`."),
        sample("a state cell with another issue", document: changedDocument("pending, #702", "pending, #703"),
               "docs/design/design-system.md says `pending, #703` for the state of `paleMark`"),
        sample("a state cell that says pending for a pair that passes",
               document: changedDocument("| 4.55 | passes |", "| 4.55 | pending, #702 |"),
               "docs/design/design-system.md says `pending, #702` for the state of `deepLabel`; "
                   + "docs/design/contrast-pairs.json gives `passes`."),
        sample("a pair with no row", document: changedDocument(paleRow + "\n", ""),
               "`paleMark` has no row in the table of \"Contrast\" and one pair in docs/design/contrast-pairs.json: "
                   + "each pair has one row."),
        sample("a row with no pair",
               document: changedDocument(paleRow, paleRow + "\n" + paleRow.replacingOccurrences(of: "paleMark",
                                                                                                    with: "ghost")),
               "`ghost` has one row in the table of \"Contrast\" and no pair in docs/design/contrast-pairs.json"),
        sample("a pair with two rows", document: changedDocument(paleRow, paleRow + "\n" + paleRow),
               "`paleMark` has 2 rows in the table of \"Contrast\" and one pair"),
        sample("a document with no part Contrast", document: changedDocument("## Contrast", "## Contrasts"),
               "docs/design/design-system.md needs one heading `## Contrast` with the table of pairs under it: it has "
                   + "none."),
        sample("two rows out of order", document: changedDocument(deepRow + "\n" + inkRow, inkRow + "\n" + deepRow),
               "The rows under \"Contrast\" are not in order: `deepLabel` must stand before `inkOnGround`. The rows of "
                   + "a table are sorted by name, compared in lower case, character by character."),
    ]
}

/// A small document and what the reader of the table of pairs gives for it: the first cells of the rows it reads, and
/// its problems.
struct PlantedTable: Sendable, CustomStringConvertible {
    let what: String
    let document: String
    let rows: [String?]
    let problems: [String]

    var description: String { what }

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
        sample("a fence indented by four spaces is no fence", part("\n    ```\n| `third` | x |\n    ```\n\n"),
               [refused(19, "| `third` | x |")]),
        sample("a heading of level three right under the last row", part("### Notes\n\n| x | y |\n\n"),
               [refused(17, "### Notes"), refused(19, "| x | y |")]),
        sample("a table under a heading of level three after the table", part("\n### Notes\n\n| x | y |\n\n"),
               [refused(20, "| x | y |")]),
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
    ]
}
