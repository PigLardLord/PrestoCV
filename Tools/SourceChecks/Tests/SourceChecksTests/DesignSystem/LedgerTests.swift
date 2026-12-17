import Testing
import Foundation

// MARK: - The document of the design system says what the folder holds

/// `docs/design/design-system.md` lists every piece the folder declares, once, with a first user that uses it; the values
/// it gives are the values of the code; each piece the planned tickets need has one owner, and is not built twice or in
/// silence; every file of the folder that holds a control has a line in the table that names a view the file declares
/// (the table of the chapter "Use a component, never build one in a screen"), and that table names only real pieces.
/// Limits, stated in the document: the check forces one row per new name; it cannot see one piece built under two
/// names, and review holds that. The rule on the table checks files, not components: it does not see a second view that
/// holds a control, in a file whose first one has its line.
@Suite("The look - the document of the design system matches the folder")
struct LedgerTests {

    @Test("The check reads the tables of the document")
    func checkReadsTheDocument() throws {
        let document = try Repository.text(Ledger.document)

        let headings = ["Type roles", "Colour roles", "Tokens", "Motion and surfaces", "Components", "Ledger"]
        for heading in headings + [Ledger.componentChapter] {
            #expect(!MarkdownTable.tables(under: heading, in: document).isEmpty, "No table under \(heading)")
        }
        let declared = Ledger.declared(FolderNames(try LookSources.repository()))
        #expect(declared.count >= 80, "Only \(declared.count) names declared")
        #expect(declared["ButtonEmphasis.destructive"] != nil && declared["ButtonBorderShape.action"] != nil && declared["pageShadow"] != nil)
    }

    @Test("The document lists what the folder declares, and nothing else, in one row each")
    func theDocumentListsTheFolder() throws {
        try Self.record(.rows)
    }

    @Test("The first user of each row uses the name")
    func theFirstUserIsReal() throws {
        try Self.record(.firstUser)
    }

    @Test("A colour row says what its colour set holds, and a token or a symbol row what the code says")
    func theValuesAreTheCode() throws {
        try Self.record(.values)
    }

    @Test("A ledger row has one owner, and a planned piece is not built in the folder or in a screen")
    func theLedgerHoldsItsPieces() throws {
        try Self.record(.ledger)
    }

    @Test("The recipes name files that git tracks")
    func theRecipesNameRealFiles() throws {
        try Self.record(.recipes)
    }

    @Test("Every file of the folder that holds a control has a line in the table that names a view the file declares")
    func everyComponentHasALine() throws {
        try Self.record(.components)
    }

    @Test("The table of the chapter on components names only pieces that the folder declares")
    func theComponentTableNamesRealPieces() throws {
        try Self.record(.tableNames)
    }

    @Test("Every piece of the folder with a height of its own is measured by a Mac test, or the document says why not")
    func everyPieceWithAHeightIsMeasured() throws {
        for problem in try Ledger.repositoryUnmeasured() { Issue.record(Comment(rawValue: problem)) }
    }

    /// The problems of the real document against the real folder, found once per run: each test above records those of
    /// its rule.
    private static let found = Result {
        try Ledger(sources: LookSources.repository(), document: Repository.text(Ledger.document),
                   tracked: Set(Repository.trackedFiles()), unread: Ledger.repositoryUnread(),
                   colours: Ledger.repositoryColours).problems()
    }

    private static func record(_ rule: Ledger.Rule) throws {
        for problem in try found.get() where problem.rule == rule { Issue.record(Comment(rawValue: problem.message)) }
    }

    // MARK: - Planted samples

    @Test("The small document matches the small folder: a formula in words and a bare symbol name pass")
    func theSmallDocumentPasses() {
        let problems = PlantedLedger.ledger(document: PlantedLedger.document).problems().map(\.message)

        #expect(problems == [])
    }

    @Test("Each broken rule fails with its message", arguments: PlantedLedger.samples)
    func plantedSamples(sample: PlantedLedger) {
        let problems = PlantedLedger.ledger(document: sample.document, planted: sample.files, unread: sample.unread).problems().map(\.message)

        #expect(problems.contains { $0.contains(sample.message) }, "\(sample.what): \(problems)")
    }

    @Test("A name the folder does not declare is a problem of tableNames, a file with no line one of components")
    func eachProblemOfTheComponentTableHasItsRule() throws {
        let name = try #require(PlantedLedger.samples.first { $0.what.hasSuffix("that names GhostRow") })
        let file = try #require(PlantedLedger.samples.first { $0.what.hasPrefix("a folder file with a Button") })
        for (sample, rule, other) in [(name, Ledger.Rule.tableNames, Ledger.Rule.components),
                                      (file, .components, .tableNames)] {
            let problems = PlantedLedger.ledger(document: sample.document, planted: sample.files, unread: sample.unread)
                .problems()
            let mine = problems.filter { $0.rule == rule }.map(\.message)

            #expect(mine.count == 1 && mine.first?.hasPrefix(sample.message) == true, "\(sample.what): \(mine)")
            #expect(problems.filter { $0.rule == other }.map(\.message) == [], "\(sample.what)")
        }
    }

    @Test("A new piece with a height of its own that no Mac test names fails, through the reading of the repository")
    func anUnmeasuredPieceFails() throws {
        let row = "struct PlantedRow: View {\n"
            + "    var body: some View { Text(\"a\").frame(minHeight: TapTarget.minimumHeight) }\n}"
        let problems = try Ledger.repositoryUnmeasured(planting: ["PrestoCVNext/DesignSystem/PlantedRow.swift": row])

        #expect(problems.count == 1)
        #expect(problems.first?.hasPrefix("`PrestoCVNext/DesignSystem/PlantedRow.swift` sets `TapTarget.minimumHeight` "
                                          + "and declares `PlantedRow`, which neither TappableRowTests nor "
                                          + "ActionButtonTests names.") == true, "\(problems)")
    }

    @Test("A new piece with a height of its own that only ActionButtonTests names passes, through the repository")
    func aPieceNamedInTheSecondTestIsMeasured() throws {
        let row = "struct PlantedRow: View {\n"
            + "    var body: some View { Text(\"a\").frame(minHeight: TapTarget.minimumHeight) }\n}"
        let second = "PrestoCVNextTests/DesignSystem/ActionButtonTests.swift"
        let tests = try Repository.text(second) + "\nprivate let planted = PlantedRow()\n"
        let problems = try Ledger.repositoryUnmeasured(planting: ["PrestoCVNext/DesignSystem/PlantedRow.swift": row,
                                                                  second: tests])

        #expect(problems == [])
    }

    @Test("An exception that no piece needs fails")
    func aStaleExceptionFails() throws {
        let document = try Repository.text(Ledger.document)
        let heading = "### " + Ledger.unmeasuredHeading + "\n"
        let stale = document.replacingOccurrences(of: heading, with: heading + "\n- `TickRow.swift`: measured.\n")
        let problems = try Ledger.unmeasured(sources: LookSources.repository(),
                                             tests: Ledger.measuringTests.map(Repository.text), document: stale)

        #expect(stale != document)
        #expect(problems == ["\"\(Ledger.unmeasuredHeading)\" names `TickRow.swift`, which needs no exception: remove "
                             + "its bullet."])
    }

    @Test("An exception with no reason fails, and the two exceptions of today give theirs")
    func anExceptionWithNoReasonFails() throws {
        let document = try Repository.text(Ledger.document)
        let bullet = try NSRegularExpression(pattern: #"(?m)^- `KeyboardDoneBar\.swift`.*\n(?:  .*\n)*"#)
        func replaced(_ template: String) -> String {
            bullet.stringByReplacingMatches(in: document, range: NSRange(document.startIndex..., in: document),
                                            withTemplate: template)
        }
        let sources = try LookSources.repository()
        let tests = try Ledger.measuringTests.map(Repository.text)
        func problems(_ text: String) -> [String] {
            Ledger.unmeasured(sources: sources, tests: tests, document: text)
        }
        let message = "\"\(Ledger.unmeasuredHeading)\" names `KeyboardDoneBar.swift` with no reason: say why no "
            + "Mac test measures it."

        #expect(problems(document) == [], "the two bullets of today")
        #expect(replaced("- `KeyboardDoneBar.swift`\n") != document)
        #expect(problems(replaced("- `KeyboardDoneBar.swift`\n")) == [message], "the file alone")
        #expect(problems(replaced("- `KeyboardDoneBar.swift`:\n")) == [message], "a colon and nothing after it")
        #expect(problems(replaced("- `KeyboardDoneBar.swift` no Mac test measures its button yet.\n")) == [message],
                "words and no colon")
        #expect(problems(replaced("- `KeyboardDoneBar.swift`:\n  no Mac test measures its button yet.\n")) == [],
                "the reason on the line under the colon")
        for mark in ["-", "*", "+", "12.", "12)"] {
            #expect(problems(replaced("- `KeyboardDoneBar.swift`:\n  \(mark) `Other.swift`: measured.\n")) == [message],
                    "a colon and only an indented list under it, marked \(mark)")
        }
        for reason in ["*no* Mac test measures its button yet.", "no Mac test measures it - nor its button.",
                       "44 points: no Mac test measures its button yet.",
                       "no Mac test measures its button (see step 2) yet."] {
            #expect(problems(replaced("- `KeyboardDoneBar.swift`:\n  \(reason)\n")) == [],
                    "an indented reason: \(reason)")
        }
        #expect(problems(replaced("- `KeyboardDoneBar.swift`:\n\n  no Mac test measures its button yet.\n")) == [],
                "the reason indented after a blank line")
        #expect(problems(replaced("- `KeyboardDoneBar.swift`:\n\nno Mac test measures its button yet.\n")) == [message],
                "the reason not indented after a blank line")
    }

    @Test("A folder file whose only line with a control extends a control of the system needs no line in the table")
    func anExtensionOfAControlNeedsNoLine() {
        let planted = ["PrestoCVNext/DesignSystem/Planted.swift": """
            extension Button where Label == Text {
                init(words: LocalizedStringKey) { self.init(words) { } }
            }
            """]
        let problems = PlantedLedger.ledger(document: PlantedLedger.document, planted: planted).problems()

        #expect(problems.filter { $0.rule == .components }.map(\.message) == [])
    }
}

// MARK: - A piece with a height of its own is measured

extension Ledger {
    /// The Mac tests that measure the height of a piece of the folder
    static let measuringTests = [
        "PrestoCVNextTests/DesignSystem/TappableRowTests.swift",
        "PrestoCVNextTests/DesignSystem/ActionButtonTests.swift",
    ]
    /// The heading whose bullets name the files of the folder that no Mac test measures yet, each with its reason
    static let unmeasuredHeading = "Pieces whose height no Mac test measures"
    private static let ownHeight = try! NSRegularExpression(pattern: #"\bTapTarget\.minimumHeight\b"#)
    /// A bullet: the name in backticks at its start, and the rest of its line
    private static let namedBullet = try! NSRegularExpression(pattern: "^- `([^`]+)`(.*)$")
    /// An indented line that opens an item of a list: a list mark (`-`, `*`, `+`, or a number and `.` or `)`, as
    /// Markdown reads it), then a space
    private static let listItem = try! NSRegularExpression(pattern: #"^ +(?:[-*+]|[0-9]+[.)]) "#)

    /// Every file of the folder whose skeleton holds `TapTarget.minimumHeight` and declares a view (read by
    /// `LookStructure.viewTypes(in:)`) has each of its views named in the skeleton of one of `measuringTests`, or a
    /// bullet under `unmeasuredHeading`; a bullet names such a file, and no other, and gives the reason.
    static func unmeasured(sources: LookSources, tests: [String], document: String) -> [String] {
        let named = tests.map { SwiftCode($0).skeleton.joined(separator: "\n") }
        let listed = bulletNames(under: unmeasuredHeading, in: document)
        var needed: Set<String> = []
        var problems: [String] = []
        for file in sources.folderFiles where LookStructure.first(ownHeight, in: file.skeleton.text) != nil {
            let name = String(file.path.split(separator: "/").last ?? "")
            let missing = LookStructure.viewTypes(in: file.skeleton).filter { view in
                let word = try! NSRegularExpression(pattern: #"\b"# + NumberedText.escaped(view) + #"\b"#)
                return named.allSatisfy { LookStructure.first(word, in: $0) == nil }
            }
            guard !missing.isEmpty else { continue }
            needed.insert(name)
            guard !listed.contains(name) else { continue }
            for view in missing {
                problems.append("`\(file.path)` sets `TapTarget.minimumHeight` and declares `\(view)`, which neither "
                                + "TappableRowTests nor ActionButtonTests names. A piece with a height of its own is "
                                + "measured on the Mac: name it in one of the two tests, or list its file under "
                                + "\"\(unmeasuredHeading)\" in docs/design/design-system.md, with the reason.")
            }
        }
        for name in listed where !needed.contains(name) {
            problems.append("\"\(unmeasuredHeading)\" names `\(name)`, which needs no exception: remove its bullet.")
        }
        for name in bulletsWithNoReason(under: unmeasuredHeading, in: document) {
            problems.append("\"\(unmeasuredHeading)\" names `\(name)` with no reason: say why no Mac test measures it.")
        }
        return problems
    }

    /// The names of the bullets under a heading of level 2 to 4 that give no reason. A bullet is a name in backticks, a
    /// colon, and words. Its reason is the words after the colon on its line and on the indented lines under it that
    /// are not items of a list (`listItem`). As in Markdown, a blank line does not end the bullet; the next line that
    /// is not indented, the next bullet or a heading does.
    static func bulletsWithNoReason(under heading: String, in document: String) -> [String] {
        var inside = false
        var bullets: [(name: String, rest: String)] = []
        var current: Int?
        for line in document.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init) {
            if NumberedText.whole(line, matches: "#{2,4} .*") {
                inside = line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces) == heading
                current = nil
            } else if inside, let found = LookStructure.first(namedBullet, in: line) {
                bullets.append((name: LookStructure.substring(line, found.range(at: 1)),
                                rest: LookStructure.substring(line, found.range(at: 2))))
                current = bullets.count - 1
            } else if inside, let index = current, line.hasPrefix(" ") {
                if LookStructure.first(listItem, in: line) == nil {
                    bullets[index].rest += " " + line
                }
            } else if !line.isEmpty {
                current = nil
            }
        }
        return bullets.filter { bullet in
            !(bullet.rest.hasPrefix(":") && bullet.rest.dropFirst().contains(where: \.isLetter))
        }.map(\.name)
    }

    /// `unmeasured(sources:tests:document:)` on the repository, with `planted` laid over its files: a file of the app,
    /// or one of `measuringTests`.
    static func repositoryUnmeasured(planting planted: [String: String] = [:]) throws -> [String] {
        let app = planted.filter { !measuringTests.contains($0.key) }
        return try unmeasured(sources: LookSources.repository().planting(app),
                              tests: measuringTests.map { try planted[$0] ?? Repository.text($0) },
                              document: Repository.text(document))
    }
}

// MARK: - The rules

/// The rules of `LedgerTests` on a document, the sources of the app, the files git tracks and the colours of the sets.
struct Ledger {
    enum Rule: String, Sendable {
        case rows, firstUser, values, ledger, recipes, components, tableNames
    }

    static let document = "docs/design/design-system.md"
    static let headings = ["Type roles", "Colour roles", "Tokens", "Motion and surfaces", "Components", "Symbols"]
    static let appearances = ["light", "dark", "light with more contrast", "dark with more contrast"]
    /// The chapter whose table says which component a screen takes
    static let componentChapter = "Use a component, never build one in a screen"
    /// The system's names a screen may write itself, which the table of the chapter may name: `Button` (in a bar, a
    /// menu, a swipe action or a dialog), `Section`, `Text`, `Label`
    static let systemNames: Set<String> = ["Button", "Section", "Text", "Label"]

    let sources: LookSources
    let document: String
    let tracked: Set<String>
    /// The colour sets that `docs/design/look-pending.json` gives no reader (its entries of family `colourSet`)
    let unread: [String]
    /// The hex of each appearance a colour set has (`light`, `dark`, and each with more contrast), by the set's name
    let colours: (String) throws -> [String: String]

    /// The colour sets that the pending list of the repository gives no reader.
    static func repositoryUnread() throws -> [String] {
        try LookPendingFile.decode(Repository.text(LookPendingFile.path)).pending.filter { $0.family == "colourSet" }.map { entry in
            String(entry.file.split(separator: "/").last ?? "").replacingOccurrences(of: ".colorset", with: "")
        }
    }

    /// The colours of a set of the repository, read by `FilledControlColourTests.variants(ofAsset:)`.
    static func repositoryColours(_ set: String) throws -> [String: String] {
        var found: [String: String] = [:]
        for variant in try FilledControlColourTests.variants(ofAsset: set) {
            let dark = variant.appearances.contains("dark")
            let high = variant.appearances.contains("high")
            let key = (dark ? "dark" : "light") + (high ? " with more contrast" : "")
            let channels = [variant.red, variant.green, variant.blue].map { Int(($0 * 255).rounded()) }
            found[key] = "#" + channels.map { String(format: "%02X", $0) }.joined()
        }
        return found
    }

    struct Row {
        let heading: String
        let cells: [String]
    }

    /// The texts in backticks of a cell; a text that starts with a dot after a name takes that name's owner
    /// (`ButtonEmphasis.preferred`, `.standard`).
    static func names(in cell: String) -> [String] {
        var names: [String] = []
        for part in LookStructure.matchesOf(try! NSRegularExpression(pattern: "`([^`]*)`"), in: cell) {
            var name = LookStructure.substring(cell, part.range(at: 1))
            if name.hasPrefix("."), let last = names.last, let dot = last.lastIndex(of: ".") { name = String(last[..<dot]) + name }
            names.append(name)
        }
        return names
    }

    /// A name without its labels: `motion(_:value:)` gives `motion`.
    static func base(_ name: String) -> String {
        String(name.prefix { $0 != "(" })
    }

    /// The names the folder declares, as the document writes them: a token and a case as `Enum.case`, a nested type with
    /// its last two names, a modifier by its base name, a static of another type as `Type.name`, a role bare.
    static func declared(_ folder: FolderNames) -> [String: [FolderName]] {
        let types = folder.names.filter { $0.kind == .type }
        func written(_ type: FolderName) -> String {
            let parents = types.filter { $0.path == type.path && $0.start < type.start && type.end <= $0.end }.sorted { $0.start < $1.start }
            return (parents.last.map { $0.name + "." } ?? "") + type.name
        }
        var declared: [String: [FolderName]] = [:]
        for name in folder.names where !name.isPrivate {
            let text: String
            switch name.kind {
            case .type: text = written(name)
            case .staticMember: text = name.owner + "." + name.name
            case .enumCase:
                let owner = types.first { $0.path == name.path && $0.name == name.owner }.map(written) ?? name.owner
                text = owner + "." + name.member
            default: text = name.name
            }
            declared[base(text), default: []].append(name)
        }
        return declared
    }

    func problems() -> [(rule: Rule, message: String)] {
        let folder = FolderNames(sources)
        let declared = Self.declared(folder)
        var problems: [(rule: Rule, message: String)] = []
        var rows: [String: [Row]] = [:]
        for heading in Self.headings {
            for row in MarkdownTable.tables(under: heading, in: document).joined() {
                let found = Self.names(in: row.first ?? "")
                if found.count != 1 {
                    problems.append((.rows, "The first cell `\(row.first ?? "")` under \"\(heading)\" holds \(found.count) names in backticks: "
                                     + "a row names one piece."))
                }
                for name in found { rows[Self.base(heading == "Symbols" ? "Symbol." + name : name), default: []].append(Row(heading: heading, cells: row)) }
            }
        }
        for (name, declarations) in declared.sorted(by: { $0.key < $1.key }) where rows[name] == nil {
            problems.append((.rows, "`\(name)` is declared in `\(declarations[0].path)` and has no row in docs/design/design-system.md."))
        }
        for (name, found) in rows.sorted(by: { $0.key < $1.key }) {
            if declared[name] == nil { problems.append((.rows, "The row `\(name)` names nothing the folder declares.")) }
            if found.count > 1 { problems.append((.rows, "`\(name)` has \(found.count == 2 ? "two" : String(found.count)) rows.")) }
        }
        problems += order().map { (.rows, $0) }
        problems += unreadSets().map { (.rows, $0) }
        problems += firstUsers(rows: rows, declared: declared).map { (.firstUser, $0) }
        problems += values().map { (.values, $0) }
        problems += ledger(folder: folder, declared: declared).map { (.ledger, $0) }
        problems += recipes().map { (.recipes, $0) }
        problems += components(folder: folder, declared: declared)
        return problems
    }

    /// Every name in backticks in the second column of the table of the chapter is a name the folder declares (a
    /// function by its base name), or one of `systemNames`. Every file of the folder that holds a control of the closed
    /// list of the family `systemControl` (`ControlLabels.heldControl(in:)`) declares a name that the second column
    /// holds. The first kind of problem is the rule `tableNames`, the second the rule `components`.
    private func components(folder: FolderNames, declared: [String: [FolderName]]) -> [(rule: Rule, message: String)] {
        func last(_ name: String) -> String { String(Self.base(name).split(separator: ".").last ?? "") }
        let known = Set(declared.keys).union(folder.names.map { last($0.name) })
        let backticks = try! NSRegularExpression(pattern: "`([^`]*)`")
        var named: Set<String> = []
        var problems: [(rule: Rule, message: String)] = []
        for row in MarkdownTable.tables(under: Self.componentChapter, in: document).joined() where row.count >= 2 {
            for found in LookStructure.matchesOf(backticks, in: row[1]) {
                let name = LookStructure.substring(row[1], found.range(at: 1))
                named.insert(Self.base(name))
                if !known.contains(Self.base(name)) && !Self.systemNames.contains(Self.base(name)) {
                    problems.append((.tableNames, "The table \"\(Self.componentChapter)\" names `\(name)`, which "
                                     + "PrestoCVNext/DesignSystem does not declare."))
                }
            }
        }
        for file in sources.folderFiles {
            guard let control = ControlLabels.heldControl(in: file.skeleton) else { continue }
            let mine = folder.names.filter { $0.path == file.path }.flatMap { [Self.base($0.name), last($0.name)] }
            if named.isDisjoint(with: mine) {
                problems.append((.components, "`\(file.path)` holds a `\(control)`, and no line of the table "
                                 + "\"\(Self.componentChapter)\" names a piece it declares. A component that takes "
                                 + "a tap has a line in that table (docs/design/design-system.md)."))
            }
        }
        return problems
    }

    /// The rows of each table the check reads, the ledger's too, are sorted by name: the first names in backticks of the
    /// first cells, compared in lower case, character by character.
    private func order() -> [String] {
        var problems: [String] = []
        for heading in Self.headings + ["Ledger"] {
            for table in MarkdownTable.tables(under: heading, in: document) {
                let names = table.map { row in Self.names(in: row.first ?? "").first ?? row.first ?? "" }
                problems += Self.order(of: names, under: heading)
            }
        }
        return problems
    }

    /// The names of the rows of one table, in their order, are sorted: compared in lower case, character by character.
    /// One problem for each row that stands before a name it must follow. `ContrastPairsTests` holds the table of pairs
    /// with it too.
    static func order(of names: [String], under heading: String) -> [String] {
        zip(names, names.dropFirst()).filter { $0.lowercased() > $1.lowercased() }.map { above, under in
            "The rows under \"\(heading)\" are not in order: `\(under)` must stand before `\(above)`. The rows "
                + "of a table are sorted by name, compared in lower case, character by character."
        }
    }

    /// The bullets of "Colour sets with no reader yet" name the colour sets that the pending list gives no reader, and no
    /// other. A document with no such heading lists none.
    private func unreadSets() -> [String] {
        let heading = "Colour sets with no reader yet"
        let listed = Self.bulletNames(under: heading, in: document)
        var problems: [String] = []
        for set in unread.sorted() where !listed.contains(set) {
            problems.append("The colour set `\(set)` has no reader, and \"\(heading)\" in docs/design/design-system.md has no bullet for it.")
        }
        for set in listed.sorted() where !unread.contains(set) {
            problems.append("\"\(heading)\" names `\(set)`, which docs/design/look-pending.json does not list as having no reader: "
                            + "remove its bullet.")
        }
        return problems
    }

    /// The names in backticks at the start of the bullets (`- `name`…`) under a heading of level 2 to 4, up to the next
    /// heading.
    static func bulletNames(under heading: String, in document: String) -> [String] {
        var inside = false
        var names: [String] = []
        for line in document.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init) {
            if NumberedText.whole(line, matches: "#{2,4} .*") {
                inside = line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces) == heading
            } else if inside, let found = LookStructure.first(try! NSRegularExpression(pattern: "^- `([^`]+)`"), in: line) {
                names.append(LookStructure.substring(line, found.range(at: 1)))
            }
        }
        return names
    }

    /// The first user of each row holds the name in its typed position (the positions of `FirstUserTests`); in a screen on
    /// a line outside Debug code and previews. The declaration of the name in that file is no use of it.
    private func firstUsers(rows: [String: [Row]], declared: [String: [FolderName]]) -> [String] {
        let positions = TypedPositions(sources)
        var problems: [String] = []
        for (name, found) in rows.sorted(by: { $0.key < $1.key }) {
            guard let declarations = declared[name] else { continue }
            for row in found {
                guard let cell = row.cells.last, let path = Self.names(in: cell).first?.split(separator: ":").first.map(String.init) else {
                    problems.append("The first user of `\(name)` names no file.")
                    continue
                }
                guard let file = sources.file(path) else {
                    problems.append("The first user of `\(name)`, `\(path)`, is not a Swift file of the app.")
                    continue
                }
                let text = LookSources.isFolder(path) ? file.skeleton : FolderNames.userText(of: file)
                let used = declarations.contains { declaration in
                    var user = text
                    if declaration.path == path {
                        var lines = text.text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
                        let last = String(Self.base(declaration.name).split(separator: ".").last ?? "")
                        let own = try! NSRegularExpression(pattern: #"\b(struct|enum|class|protocol|case|static\s+(?:let|var|func)|func)\s+"# + NumberedText.escaped(last) + #"\b"#)
                        if declaration.line >= 1 && declaration.line <= lines.count {
                            let line = lines[declaration.line - 1]
                            lines[declaration.line - 1] = own.stringByReplacingMatches(in: line, range: NSRange(location: 0, length: line.utf16.count), withTemplate: "")
                        }
                        user = NumberedText(lines.joined(separator: "\n"))
                    }
                    return positions.holds(declaration, in: user, ownEnum: declaration.kind == .token && declaration.path == path)
                }
                if !used { problems.append("The first user of `\(name)`, `\(path)`, does not use it.") }
            }
        }
        return problems
    }

    /// The hex cells of a colour row against its set, the value of a token row against `Tokens.swift`, and the system
    /// symbol of a symbol row against `Symbols.swift`. A colour row has a cell for each appearance; its second cell names
    /// a colour set of the catalogue in backticks, or, with no backticks, a colour the system chooses, which is not
    /// compared.
    private func values() -> [String] {
        var problems: [String] = []
        for row in MarkdownTable.tables(under: "Colour roles", in: document).joined() {
            let role = Self.names(in: row.first ?? "").first ?? row.first ?? ""
            guard row.count >= 2 + Self.appearances.count else {
                problems.append("`\(role)`: the row under \"Colour roles\" has \(row.count) cells; it needs the role, "
                                + "its colour, and one cell for each of the four appearances.")
                continue
            }
            guard let set = Self.names(in: row[1]).first else { continue }
            guard sources.colourSets.contains(where: { $0.hasSuffix("/" + set + ".colorset") }) else {
                problems.append("`\(role)`: the document names the colour set `\(set)`, which "
                                + "\(LookSources.catalogue.dropLast()) does not hold.")
                continue
            }
            var held: [String: String]
            do { held = try colours(set) } catch {
                problems.append("`\(row[0])`: the colour set `\(set)` cannot be read: \(error).")
                continue
            }
            if held.count == 1, let only = held.values.first { held = Dictionary(uniqueKeysWithValues: Self.appearances.map { ($0, only) }) }
            for (offset, appearance) in Self.appearances.enumerated() {
                let said = row[2 + offset].filter { $0 != "`" && !$0.isWhitespace }
                let has = held[appearance] ?? "—"
                if said != has {
                    problems.append("`\(Self.names(in: row[0]).first ?? row[0])`: the document says `\(said)` for \(appearance), the colour set says `\(has)`.")
                }
            }
        }
        let tokens = sources.file(LookRules.tokens)?.skeleton.text ?? ""
        for row in MarkdownTable.tables(under: "Tokens", in: document).joined() where row.count >= 2 {
            let found = Self.names(in: row[0])
            guard found.count == 1, let dot = found[0].lastIndex(of: ".") else { continue }
            let said = row[1].trimmingCharacters(in: CharacterSet(charactersIn: "` "))
            guard NumberedText.whole(said, matches: #"-?\d+(\.\d+)?"#) else { continue }
            let enumName = String(found[0][..<dot])
            let member = String(found[0][found[0].index(after: dot)...])
            let code = Self.tokenValue(in: tokens, enum: enumName, member: member)
            let same = code.map { NumberedText.whole($0, matches: #"-?[\d_]+(\.[\d_]+)?"#) && LookRules.value(ofLiteral: $0) == Double(said) } ?? false
            if !same { problems.append("`\(found[0])`: the document says `\(said)`, the code says `\(code ?? "nothing")`.") }
        }
        let systemNames = LookStructure.systemNames(inSymbols: sources.file(LookRules.symbols))
        for row in MarkdownTable.tables(under: "Symbols", in: document).joined() where row.count >= 2 {
            let found = Self.names(in: row[0])
            guard found.count == 1, let code = systemNames[found[0]] else { continue }
            let said = row[1].trimmingCharacters(in: CharacterSet(charactersIn: "` "))
            if said != code { problems.append("`\(found[0])`: the document says `\(said)`, the code says `\(code)`.") }
        }
        return problems
    }

    /// The literal on the `static let` line of a token, in the skeleton of `Tokens.swift`.
    static func tokenValue(in tokens: String, enum enumName: String, member: String) -> String? {
        let text = NumberedText(tokens)
        let declaration = try! NSRegularExpression(pattern: #"\benum\s+"# + NumberedText.escaped(enumName) + #"\b[^{]*\{"#)
        guard let found = text.matches(declaration).first else { return nil }
        let open = NSMaxRange(found.range) - 1
        let body = text.slice(open, text.blockEnd(from: open) + 1)
        let value = try! NSRegularExpression(pattern: #"\bstatic\s+let\s+"# + NumberedText.escaped(member) + #"\b[^=\n]*=\s*([^\n]+)"#)
        guard let line = LookStructure.first(value, in: body) else { return nil }
        return LookStructure.substring(body, line.range(at: 1)).trimmingCharacters(in: .whitespaces)
    }

    /// A ledger row is planned with one owner, or landed with a file that exists; a planned piece is declared neither in
    /// the folder nor in a screen, and a landed one is declared in the folder.
    private func ledger(folder: FolderNames, declared: [String: [FolderName]]) -> [String] {
        var problems: [String] = []
        var inFolder: [String: String] = [:]
        for name in folder.names {
            let last = String(Self.base(name.name).split(separator: ".").last ?? "")
            if inFolder[last] == nil { inFolder[last] = name.path }
        }
        for (name, declarations) in declared where inFolder[name] == nil { inFolder[name] = declarations[0].path }
        for row in MarkdownTable.tables(under: "Ledger", in: document).joined() where row.count >= 4 {
            let owner = row[2].trimmingCharacters(in: .whitespaces)
            let status = row[3]
            for name in Self.names(in: row[0]) {
                if NumberedText.contains(status, #"\bplanned\b"#) {
                    let issues = Set(LookStructure.matchesOf(try! NSRegularExpression(pattern: #"#(\d+)"#), in: owner).map { LookStructure.substring(owner, $0.range(at: 1)) })
                    if issues.count != 1 || !NumberedText.whole(owner, matches: #"#\d+"#) {
                        problems.append("The ledger row `\(name)` needs one owner ticket.")
                    }
                    if !NumberedText.whole(name, matches: #"[A-Za-z][A-Za-z0-9]*(\([A-Za-z_:]*\))?"#) {
                        problems.append("The ledger row `\(name)` names no identifier: a planned name is the name the piece will have.")
                    }
                    let issue = issues.sorted().first ?? "?"
                    let built = "`\(name)` is planned in the ledger (owner #\(issue)) and is declared in "
                    let advice = ". Turn its row to landed, or, outside the folder, move the piece into PrestoCVNext/DesignSystem."
                    if let path = inFolder[Self.base(name)] { problems.append(built + "`\(path)`" + advice) }
                    let screen = try! NSRegularExpression(pattern: #"\b(struct|enum|class|protocol|func|typealias|static\s+(?:let|var))\s+"# + NumberedText.escaped(Self.base(name)) + #"\b"#)
                    for file in sources.screens where !file.skeleton.matches(screen).isEmpty {
                        problems.append(built + "`\(file.path)`" + advice)
                    }
                } else if NumberedText.contains(status, #"\blanded\b"#) {
                    let files = row.flatMap { Self.names(in: $0) }.filter { $0.hasSuffix(".swift") }
                    if files.isEmpty || !files.allSatisfy({ sources.file($0) != nil }) {
                        problems.append("The ledger row `\(name)` is landed and names no file of the app that exists: \(files).")
                    }
                    if inFolder[Self.base(name)] == nil { problems.append("The landed ledger row `\(name)` names nothing the folder declares.") }
                } else {
                    problems.append("The ledger row `\(name)` is neither planned nor landed.")
                }
            }
        }
        return problems
    }

    /// The texts in backticks of the part "How to change the look" that name a path of the repository.
    private func recipes() -> [String] {
        let lines = document.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        guard let start = lines.firstIndex(where: { $0 == "## How to change the look" }) else {
            return ["The document has no part \"How to change the look\"."]
        }
        let end = lines[(start + 1)...].firstIndex { $0.hasPrefix("## ") } ?? lines.endIndex
        let part = lines[(start + 1)..<end].joined(separator: "\n")
        var problems: [String] = []
        for found in LookStructure.matchesOf(try! NSRegularExpression(pattern: "`([^`\n]+)`"), in: part) {
            let text = LookStructure.substring(part, found.range(at: 1))
            guard ["PrestoCVNext/", "PrestoCV/", "docs/", "Tools/"].contains(where: { text.hasPrefix($0) }) else { continue }
            var path = String(text.prefix { $0 != ":" })
            while path.hasSuffix("/") { path.removeLast() }
            if !tracked.contains(path) && !tracked.contains(where: { $0.hasPrefix(path + "/") }) {
                problems.append("The recipe names `\(text)`, which is not in the repository.")
            }
        }
        return problems
    }
}

// MARK: - The planted samples

/// A small document and a small folder as strings (SPEC.md): the document matches the folder, and each sample breaks one
/// rule.
struct PlantedLedger: Sendable, CustomStringConvertible {
    let what: String
    let document: String
    let files: [String: String]
    let message: String
    /// The colour sets the pending list of the sample gives no reader
    var unread: [String] = []

    var description: String { what }

    private static let screen = "PrestoCVNext/Features/Home/HomeView.swift"
    private static let folderFiles = [
        "PrestoCVNext/DesignSystem/Typography.swift": "extension Font {\n    static var lead: Font { .headline }\n}",
        "PrestoCVNext/DesignSystem/Colours.swift": """
            extension ShapeStyle where Self == Color {
                static var filledControl: Color { Color(ColorResource(name: "FilledControlFill", bundle: .main)) }
            }
            """,
        "PrestoCVNext/DesignSystem/Tokens.swift": "enum Spacing {\n    static let large: CGFloat = 16\n    static let small: CGFloat = 8\n}",
        "PrestoCVNext/DesignSystem/Symbols.swift": """
            enum Symbol {
                case add

                var name: String {
                    switch self {
                    case .add: "plus.circle"
                    }
                }
            }
            """,
        screen: """
            struct HomeView: View {
                var body: some View {
                    VStack(spacing: Spacing.large) {
                        Text("a").font(.lead)
                        Image(systemName: Symbol.add.name).padding(Spacing.small)
                        Button("b") {}.tint(.filledControl)
                    }
                }
            }
            """,
        "PrestoCVNext/Features/Home/OtherView.swift": "struct OtherView: View {\n    var body: some View { Text(\"b\") }\n}",
    ]

    static let document = """
        # The design system

        ## Type roles

        | Role | Value | What it is for | First user |
        |---|---|---|---|
        | `lead` | `.headline` | A lead line. | `PrestoCVNext/Features/Home/HomeView.swift:4` |

        ## Colour roles

        | Role | Colour set or system colour | Light | Dark | Light with more contrast | Dark with more contrast | First user |
        |---|---|---|---|---|---|---|
        | `filledControl` | `FilledControlFill` | `#008575` | `#008575` | `#008575` | `#008575` | `PrestoCVNext/Features/Home/HomeView.swift` |

        ## Tokens

        | Token | Value | What it is for | First user |
        |---|---|---|---|
        | `Spacing` | — | The gaps. | `PrestoCVNext/Features/Home/HomeView.swift` |
        | `Spacing.large` | 16 | A large gap. | `PrestoCVNext/Features/Home/HomeView.swift` |
        | `Spacing.small` | half of a large gap | A small gap. | `PrestoCVNext/Features/Home/HomeView.swift` |
        | `Symbol` | — | The system symbols of the app. | `PrestoCVNext/Features/Home/HomeView.swift` |

        ## Symbols

        | Symbol | System symbol | First user |
        |---|---|---|
        | `add` | `plus.circle` | `PrestoCVNext/Features/Home/HomeView.swift` |

        ## Ledger

        | Piece | Kind | Owner | Status | File | What it replaces |
        |---|---|---|---|---|---|
        | `accentWash` | colour role | #694 | planned | — | Nothing today. |
        | `AppCard` | component | #701 | planned | — | Nothing today. Needed also by #711. |
        | `Spacing` | tokens | #690 | landed | `PrestoCVNext/DesignSystem/Tokens.swift` | The numbers of the screens. |

        ## Use a component, never build one in a screen

        | I need … | Use … | Until the planned piece exists |
        |---|---|---|
        | a button in a bar | a `Button` with words | |

        ## How to change the look

        Edit `PrestoCVNext/DesignSystem/Tokens.swift`, then `docs/design/design-system.md`.
        """

    static func ledger(document: String, planted: [String: String] = [:], unread: [String] = []) -> Ledger {
        let sources = LookSources(sources: folderFiles, colourSets: [LookSources.catalogue + "FilledControlFill.colorset"]).planting(planted)
        let tracked = Set(sources.files.map(\.path) + ["docs/design/design-system.md"])
        return Ledger(sources: sources, document: document, tracked: tracked, unread: unread) { set in
            set == "FilledControlFill" ? ["light": "#008575"] : [:]
        }
    }

    private static func changing(_ old: String, to new: String) -> String {
        precondition(document.contains(old), old)
        return document.replacingOccurrences(of: old, with: new)
    }

    private static let leadRow = "| `lead` | `.headline` | A lead line. | `PrestoCVNext/Features/Home/HomeView.swift:4` |\n"
    private static let appCard = "struct AppCard: View {\n    var body: some View { Text(\"a\") }\n}"

    static let samples: [PlantedLedger] = [
        PlantedLedger(what: "a declared name without a row", document: changing(leadRow, to: ""), files: [:],
                      message: "`lead` is declared in `PrestoCVNext/DesignSystem/Typography.swift` and has no row"),
        PlantedLedger(what: "a row without a declaration",
                      document: changing(leadRow, to: leadRow + "| `ghostRole` | `.body` | Nothing. | `PrestoCVNext/Features/Home/HomeView.swift` |\n"),
                      files: [:], message: "The row `ghostRole` names nothing the folder declares."),
        PlantedLedger(what: "a name with two rows", document: changing(leadRow, to: leadRow + leadRow), files: [:],
                      message: "`lead` has two rows."),
        PlantedLedger(what: "a first cell with two names",
                      document: changing("| `Spacing.large` | 16 |", to: "| `Spacing.large`, `Spacing.small` | 16 |"), files: [:],
                      message: "holds 2 names in backticks"),
        PlantedLedger(what: "a first user that does not hold the name",
                      document: changing("`PrestoCVNext/Features/Home/HomeView.swift:4`", to: "`PrestoCVNext/Features/Home/OtherView.swift`"),
                      files: [:], message: "The first user of `lead`, `PrestoCVNext/Features/Home/OtherView.swift`, does not use it."),
        PlantedLedger(what: "a wrong hex", document: changing("| `FilledControlFill` | `#008575` |", to: "| `FilledControlFill` | `#008576` |"),
                      files: [:], message: "`filledControl`: the document says `#008576` for light, the colour set says `#008575`."),
        PlantedLedger(what: "a colour row that names a colour set the catalogue does not hold",
                      document: changing("| `FilledControlFill` | `#008575` |", to: "| `FilledControlFil` | `#008576` |"), files: [:],
                      message: "names the colour set `FilledControlFil`, which PrestoCV/Assets.xcassets does not hold."),
        PlantedLedger(what: "a colour row with a cell for only two appearances",
                      document: changing("| `#008575` | `#008575` | `#008575` | `#008575` |", to: "| `#008575` | `#008575` |"),
                      files: [:], message: "`filledControl`: the row under \"Colour roles\" has 5 cells"),
        PlantedLedger(what: "two rows of a table swapped (Spacing.small before Spacing.large)",
                      document: changing("| `Spacing.large` | 16 | A large gap. | `PrestoCVNext/Features/Home/HomeView.swift` |\n"
                                         + "| `Spacing.small` | half of a large gap | A small gap. | `PrestoCVNext/Features/Home/HomeView.swift` |\n",
                                         to: "| `Spacing.small` | half of a large gap | A small gap. | `PrestoCVNext/Features/Home/HomeView.swift` |\n"
                                         + "| `Spacing.large` | 16 | A large gap. | `PrestoCVNext/Features/Home/HomeView.swift` |\n"),
                      files: [:], message: "The rows under \"Tokens\" are not in order: `Spacing.large` must stand before `Spacing.small`."),
        PlantedLedger(what: "two rows of the ledger swapped (AppCard before accentWash)",
                      document: changing("| `accentWash` | colour role | #694 | planned | — | Nothing today. |\n"
                                         + "| `AppCard` | component | #701 | planned | — | Nothing today. Needed also by #711. |\n",
                                         to: "| `AppCard` | component | #701 | planned | — | Nothing today. Needed also by #711. |\n"
                                         + "| `accentWash` | colour role | #694 | planned | — | Nothing today. |\n"),
                      files: [:], message: "The rows under \"Ledger\" are not in order: `accentWash` must stand before `AppCard`."),
        PlantedLedger(what: "a bullet under \"Colour sets with no reader yet\" for a set that has no pending entry",
                      document: document + "\n\n## Colour sets with no reader yet\n\n- `OnAccentColor`: no code of the app reads it.\n", files: [:],
                      message: "\"Colour sets with no reader yet\" names `OnAccentColor`, which docs/design/look-pending.json does not list as having no reader: remove its bullet."),
        PlantedLedger(what: "a pending entry of family colourSet with no bullet", document: document, files: [:],
                      message: "The colour set `OnAccentColor` has no reader, and \"Colour sets with no reader yet\" in docs/design/design-system.md has no bullet for it.",
                      unread: ["OnAccentColor"]),
        PlantedLedger(what: "a token row that says 12 when Tokens.swift says 16", document: changing("| `Spacing.large` | 16 |", to: "| `Spacing.large` | 12 |"),
                      files: [:], message: "`Spacing.large`: the document says `12`, the code says `16`."),
        PlantedLedger(what: "a symbol row that says plus when the case says plus.circle",
                      document: changing("| `add` | `plus.circle` |", to: "| `add` | `plus` |"), files: [:],
                      message: "`add`: the document says `plus`, the code says `plus.circle`."),
        PlantedLedger(what: "a planned row with two issues", document: changing("| #701 |", to: "| #701, #702 |"), files: [:],
                      message: "The ledger row `AppCard` needs one owner ticket."),
        PlantedLedger(what: "a planned row whose Owner cell is #694, later #696", document: changing("| #694 |", to: "| #694, later #696 |"),
                      files: [:], message: "The ledger row `accentWash` needs one owner ticket."),
        PlantedLedger(what: "a planned row whose Owner cell names one issue with words", document: changing("| #694 |", to: "| #694, later |"),
                      files: [:], message: "The ledger row `accentWash` needs one owner ticket."),
        PlantedLedger(what: "a planned name declared in a feature file", document: document,
                      files: ["PrestoCVNext/Features/Planted.swift": appCard],
                      message: "`AppCard` is planned in the ledger (owner #701) and is declared in `PrestoCVNext/Features/Planted.swift`."),
        PlantedLedger(what: "a planned name declared in a Swift file of a new folder of the app", document: document,
                      files: ["PrestoCVNext/Sharing/Planted.swift": appCard],
                      message: "`AppCard` is planned in the ledger (owner #701) and is declared in `PrestoCVNext/Sharing/Planted.swift`."),
        PlantedLedger(what: "a planned colour role declared in a feature file as static var", document: document,
                      files: ["PrestoCVNext/Features/Planted.swift": "extension Color {\n    static var accentWash: Color { .primary }\n}"],
                      message: "`accentWash` is planned in the ledger (owner #694) and is declared in `PrestoCVNext/Features/Planted.swift`."),
        PlantedLedger(what: "a planned name declared in the folder", document: document,
                      files: ["PrestoCVNext/DesignSystem/AppCard.swift": appCard],
                      message: "`AppCard` is planned in the ledger (owner #701) and is declared in `PrestoCVNext/DesignSystem/AppCard.swift`."),
        PlantedLedger(what: "a recipe that names a file git does not track",
                      document: changing("then `docs/design/design-system.md`", to: "then `docs/design/gone.md`"), files: [:],
                      message: "The recipe names `docs/design/gone.md`, which is not in the repository."),
        PlantedLedger(what: "a second column of the table of the chapter that names GhostRow",
                      document: changing("| a button in a bar | a `Button` with words | |",
                                         to: "| a button in a bar | `GhostRow` | |"),
                      files: [:],
                      message: "The table \"Use a component, never build one in a screen\" names `GhostRow`, which "
                        + "PrestoCVNext/DesignSystem does not declare."),
        PlantedLedger(what: "a second column of the table of the chapter that names Toggle, not written in a screen",
                      document: changing("a `Button` with words |", to: "a `Button` with words, or a `Toggle` |"),
                      files: [:],
                      message: "The table \"Use a component, never build one in a screen\" names `Toggle`"),
        PlantedLedger(what: "a folder file with a Button whose type has no line in the table of the chapter",
                      document: document,
                      files: ["PrestoCVNext/DesignSystem/Planted.swift":
                                "struct GhostTap: View {\n    var body: some View { Button(\"a\") { } }\n}"],
                      message: "`PrestoCVNext/DesignSystem/Planted.swift` holds a `Button`, and no line of the table "
                        + "\"Use a component, never build one in a screen\" names a piece it declares."),
        PlantedLedger(what: "a landed row whose file does not exist",
                      document: changing("| landed | `PrestoCVNext/DesignSystem/Tokens.swift` |", to: "| landed | `PrestoCVNext/DesignSystem/Gone.swift` |"),
                      files: [:], message: "The ledger row `Spacing` is landed and names no file of the app that exists"),
    ]
}
