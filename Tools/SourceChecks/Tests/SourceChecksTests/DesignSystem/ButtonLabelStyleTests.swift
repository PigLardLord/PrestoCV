import Testing
import Foundation

// MARK: - The label of a button

/// Teal marks only what acts (#622). Inside a button of a form, a hierarchical style (`.primary`, `.secondary`, `.tertiary`) is
/// resolved against the button's tint: a row that navigates, styled that way, shows its title in the accent, its line in a dim
/// accent and its chevron in a dimmer one, and a person cannot tell their own text from what they can tap. A label that must read
/// as text takes a colour (`Color.primary`, `Color.secondary`), or the button takes `.tint(.primary)` and carries no hierarchical
/// style of its own, and the rule below lets neither of the hierarchical ones into a label unannounced. A status line
/// (`StatusLine`) and the footer text style carry such a style inside the design system, so a label holds neither.
///
/// The check covers the labels of `Button` and of the components of the folder that wrap a button
/// (`ActionButton`, `ActionRow`, `TickRow`), and of `Link`, which tints its label as a button does; `ControlLabels`
/// reads them. A piece of the folder that a label shows (`TiledWords` in the row of a link) is part of the label: its
/// file is read too, with the pieces it shows in turn (`pieceProblems`).
///
/// The check reads the code of the files, not their comments (`SwiftCode`).
@Suite("Button labels - a hierarchical style in a label takes the button's tint")
struct ButtonLabelStyleTests {

    // MARK: - The rule

    private static let folder = "PrestoCVNext/"

    /// A hierarchical foreground style written as a value, `.foregroundStyle(.secondary)`, or wrapped to be chosen
    /// beside a colour, `AnyShapeStyle(.secondary)`. A colour (`Color.secondary`) is not matched, nor is
    /// `.foregroundStyle(.tint)`, nor a bare style chosen by a condition (`on ? .primary : .secondary`).
    private static let hierarchical = try! NSRegularExpression(
        pattern: #"(?:\.foregroundStyle|\bAnyShapeStyle)\(\s*\.(primary|secondary|tertiary|quaternary|quinary)\s*\)"#
    )

    /// A status line, or the footer text style: both carry a hierarchical style inside the design system, where the
    /// line of the label does not show it.
    private static let carriesHierarchical = try! NSRegularExpression(pattern: #"\b(StatusLine\(|footerTextStyle\(\))"#)

    /// Where a label may use a hierarchical style, with why: a file, and the reason its buttons are not rows of the person's
    /// own text. Each entry covers every hit of its file, so a new one in that file needs a new look at the entry. An
    /// entry whose file has no hit (no hierarchical style, status line or footer text style in a label), or is gone,
    /// fails: it would hide the next hit in that file (`staleEntries`).
    private static let allowed: [String: String] = [:]

    /// The pieces that keep a hierarchical style although a label shows them, each with why.
    private static let allowedPieces: [String: String] = [
        "PrestoCVNext/DesignSystem/ListRow.swift":
            "Most of its rows stand in a list that selects them, where the style follows the selection. The buttons "
                + "that show one set the style themselves: a row of the examples sheet takes `Color.primary`, and "
                + "`TickRow` has the plain button style.",
    ]

    /// The controls the test reads by default: the system's button.
    static let button: [String: Set<String>] = ["Button": ["action:", "intent:"]]

    /// The lines of `source` where the label of one of `controls` has a hierarchical foreground style, counted from 1.
    /// The label is the label `ControlLabels` reads: its closure, and every property or function of the file that it
    /// names (and they name, in turn), so a row that builds its texts in a helper has the texts in its label.
    static func problems(in source: String, controls: [String: Set<String>] = button) -> [Int] {
        linesOfLabels(in: source, of: controls, matching: hierarchical)
    }

    /// The lines of `source` where the label of one of `controls` holds a status line or the footer text style, counted
    /// from 1, read as `problems(in:controls:)` reads a label.
    static func carrierProblems(in source: String, controls: [String: Set<String>] = button) -> [Int] {
        linesOfLabels(in: source, of: controls, matching: carriesHierarchical)
    }

    /// The lines of the labels of the controls of `source` where `pattern` matches, counted from 1.
    private static func linesOfLabels(in source: String, of controls: [String: Set<String>],
                                      matching pattern: NSRegularExpression) -> [Int] {
        var found: Set<Int> = []
        for label in ControlLabels.labels(in: SwiftCode(source), of: controls) {
            for (line, text) in label.text where LookStructure.first(pattern, in: text) != nil {
                found.insert(line + 1)
            }
        }
        return found.sorted()
    }

    /// The names a text calls that start with a capital letter: the views it shows, among others.
    private static let called = try! NSRegularExpression(pattern: #"(?<![\w.])([A-Z]\w*)(?=\s*[({])"#)

    private static func numbered(_ source: String) -> NumberedText {
        NumberedText(SwiftCode(source).skeleton.joined(separator: "\n"))
    }

    private static func names(calledIn text: String) -> Set<String> {
        let whole = NSRange(text.startIndex..., in: text)
        return Set(called.matches(in: text, range: whole).compactMap { match in
            Range(match.range(at: 1), in: text).map { String(text[$0]) }
        })
    }

    /// The hierarchical styles in the pieces of the folder that a label of one of `controls` shows, as `path:line`:
    /// the label of a screen or of the folder names a piece, and a piece names others. A piece is read as its whole
    /// file, so one that also stands outside every label names its colours too.
    static func pieceProblems(in sources: [String: String], folder: String = "PrestoCVNext/DesignSystem/",
                              controls: [String: Set<String>] = button) -> [String] {
        var homes: [String: String] = [:]
        for (path, source) in sources where path.hasPrefix(folder) {
            for view in LookStructure.viewTypes(in: numbered(source)) { homes[view] = path }
        }
        var waiting = sources.values.reduce(into: Set<String>()) { names, source in
            for label in ControlLabels.labels(in: SwiftCode(source), of: controls) {
                for text in label.text.values { names.formUnion(Self.names(calledIn: text)) }
            }
        }
        // The controls themselves are read by their labels
        var read = Set(controls.keys)
        var files: Set<String> = []
        while let name = waiting.popFirst() {
            guard read.insert(name).inserted, let path = homes[name], files.insert(path).inserted else { continue }
            waiting.formUnion(names(calledIn: numbered(sources[path] ?? "").text))
        }
        return files.sorted().flatMap { path in
            numbered(sources[path] ?? "").lines(matching: hierarchical).sorted().map { "\(path):\($0)" }
        }
    }

    /// The controls of the repository the test reads: `Button`, `Link`, and the label takers of the folder that wrap a
    /// button (those whose argument label is `action:`).
    static func repositoryControls() throws -> [String: Set<String>] {
        let folder = try LookSources.repository().folderFiles.map(\.skeleton)
        let rows = ControlLabels.labelTakers(inFolder: folder).filter { $0.value.contains("action:") }
        return button.merging(["Link": ["destination:"]]) { mine, _ in mine }.merging(rows) { mine, _ in mine }
    }

    private static func swiftFiles() throws -> [String] {
        try Repository.presentFiles().filter { $0.hasPrefix(folder) && $0.hasSuffix(".swift") }
    }

    /// The entries of `allowed` that cover nothing, with their message: an entry whose file is not among `sources` (the
    /// file is gone, or moved), and an entry whose file has no hierarchical style, status line or footer text style in
    /// a label of one of `controls`. The list skips whole files, so such an entry would hide the next hit in its file.
    static func staleEntries(_ allowed: [String: String], sources: [String: String],
                             controls: [String: Set<String>] = button) -> [String] {
        allowed.keys.sorted().compactMap { path in
            if let source = sources[path] {
                let hits = problems(in: source, controls: controls) + carrierProblems(in: source, controls: controls)
                guard hits.isEmpty else { return nil }
            }
            return "`\(path)` is in the allowed list of ButtonLabelStyleTests and has no hierarchical style in a "
                + "label any more: remove its entry."
        }
    }

    /// Every failure of the rule on the Swift files `sources` (path -> text): the entries of `allowed` that cover
    /// nothing (`staleEntries`), each status line or footer text style in a label, then the hierarchical styles in
    /// labels, in one message. The files of `allowed` are not read for the last two.
    static func failures(_ allowed: [String: String], sources: [String: String],
                         controls: [String: Set<String>] = button) -> [String] {
        var failures = staleEntries(allowed, sources: sources, controls: controls)
        var found: [String] = []
        for (path, source) in sources.sorted(by: { $0.key < $1.key }) where allowed[path] == nil {
            found += problems(in: source, controls: controls).map { "\(path):\($0)" }
            failures += carrierProblems(in: source, controls: controls).map { line in
                "`\(path):\(line)`: a status line or the footer text style in the label of a button. "
                    + "Both take a hierarchical style, which a button draws in its tint. "
                    + "Use a colour (`Color.secondary`) in a label that must read as text."
            }
        }
        if !found.isEmpty {
            failures.append("A hierarchical style in a button's label takes the button's tint, so text the person "
                            + "wrote reads as a button: use Color.primary or Color.secondary, or .tint(.primary) on "
                            + "the button: \(found)")
        }
        return failures
    }

    // MARK: - Tests

    @Test("the check reads the code of the new stack, so that a wrong folder does not pass it")
    func checkReadsTheNewStack() throws {
        let files = try Self.swiftFiles()

        #expect(files.count >= 40, "Only \(files.count) Swift files under \(Self.folder)")
        #expect(files.contains("PrestoCVNext/Features/Editor/EntryRow.swift"))
    }

    @Test("the label of a button with a hierarchical foreground style is found, in each way a button is written")
    func findsHierarchicalStyleInLabels() {
        let trailing = """
        Button(action: go) {
            Text("a")
                .foregroundStyle(.secondary)
        }
        """
        let labelled = """
        Button {
            go()
        } label: {
            Image(systemName: "x").foregroundStyle(.tertiary)
        }
        """
        let inline = #"Button(action: go, label: { Text("a").foregroundStyle(.primary) })"#
        let roled = """
        Button(role: .destructive, action: go) {
            Label("a", systemImage: "x").foregroundStyle(.quaternary)
        }
        """
        let wrapped = """
        Button(action: go) {
            Text("a").foregroundStyle(isOn ? AnyShapeStyle(Color.primary) : AnyShapeStyle(.secondary))
        }
        """

        #expect(Self.problems(in: trailing) == [3])
        #expect(Self.problems(in: labelled) == [4])
        #expect(Self.problems(in: inline) == [1])
        #expect(Self.problems(in: roled) == [2])
        #expect(Self.problems(in: wrapped) == [2])
    }

    @Test("a colour, a style outside a label, an action and a comment are not found")
    func leavesTheRestAlone() {
        let source = """
        Text("a").foregroundStyle(.secondary)
        Button(action: go) {
            Text("a").foregroundStyle(Color.secondary)
            Text("b").foregroundStyle(AnyShapeStyle(Color.secondary))
            // .foregroundStyle(.secondary)
        }
        Button(role: .cancel) {
            note.foregroundStyle(.secondary)
        }
        Button("Retry", action: go)
        Button {
            go()
        } label: {
            Text("a").foregroundStyle(.tint)
        }
        """

        #expect(Self.problems(in: source).isEmpty)
    }

    @Test("a member is found by its whole name, whatever its access modifier or attribute, and the first of a prefix is not taken")
    func followsMembersByWholeName() {
        let source = """
        struct V {
            var titleLine: some View { Text("a") }
            var title: some View { Text("a").foregroundStyle(.secondary) }
            func rows() -> some View { Text("a") }
            func row() -> some View { Text("a").foregroundStyle(.tertiary) }
            var body: some View {
                Button(action: go) { title }
                Button(action: go) { row() }
            }
        }
        """
        let hidden = """
        struct V {
            fileprivate var title: some View { Text("a").foregroundStyle(.secondary) }
            @ViewBuilder var row: some View { Text("a").foregroundStyle(.primary) }
            @ViewBuilder private func line() -> some View { Text("a").foregroundStyle(.tertiary) }
            public private(set) var note: some View { Text("a").foregroundStyle(.quaternary) }
            var body: some View {
                Button(action: go) { title }
                Button(action: go) { row }
                Button(action: go) { line() }
                Button(action: go) { note }
            }
        }
        """

        #expect(Self.problems(in: source) == [3, 5])
        #expect(Self.problems(in: hidden) == [2, 3, 4, 5])
    }

    @Test("the label handed to a row of the folder is read with the row among the controls, not with the default list")
    func readsTheLabelOfARow() {
        let source = #"ActionRow(action: go) { Text("a").foregroundStyle(.secondary) }"#

        #expect(Self.problems(in: source, controls: ["ActionRow": ["action:"]]) == [1])
        #expect(Self.problems(in: source).isEmpty)
    }

    @Test("a piece of the folder that a label shows is read, through the pieces between them, and no other piece is")
    func readsThePiecesOfALabel() {
        let folder = "PrestoCVNext/DesignSystem/"
        let sources = [
            "PrestoCVNext/Features/Page.swift": #"Link(destination: url) { Outer("a") }"#,
            folder + "Outer.swift": "struct Outer: View {\n    var body: some View { Inner() }\n}",
            folder + "Inner.swift": """
            struct Inner: View {
                var body: some View {
                    Text("a").foregroundStyle(.primary)
                }
            }
            """,
            folder + "Beside.swift": """
            struct Beside: View {
                var body: some View { Text("a").foregroundStyle(.secondary) }
            }
            """,
        ]

        let read = Self.pieceProblems(in: sources, controls: ["Link": ["destination:"]])

        #expect(read == [folder + "Inner.swift:3"])
        #expect(Self.pieceProblems(in: sources).isEmpty)
    }

    @Test("the controls read in the repository include Button, Link and the rows that wrap a button, and not SwitchRow")
    func readsTheRowsOfTheFolder() throws {
        let controls = try Self.repositoryControls()

        let wrappers: Set<String> = ["Button", "Link", "ActionButton", "ActionRow", "TickRow"]
        #expect(Set(controls.keys).isSuperset(of: wrappers), "\(controls.keys.sorted())")
        #expect(controls["SwitchRow"] == nil, "\(controls.keys.sorted())")
    }

    @Test(
        "a status line and the footer text style are found in the label of a button, and not outside one or in a link"
    )
    func findsCarriersInLabels() {
        let status = #"Button { } label: { StatusLine("a", tone: .done) }"#
        let footer = #"Button { } label: { Text("a").footerTextStyle() }"#
        let outside = """
        StatusLine("a", tone: .done)
        Text("a").footerTextStyle()
        Button("Retry", action: go)
        """
        let link = #"Link(destination: url) { StatusLine("a", tone: .done) }"#

        #expect(Self.carrierProblems(in: status) == [1])
        #expect(Self.carrierProblems(in: footer) == [1])
        #expect(Self.carrierProblems(in: outside).isEmpty)
        #expect(Self.carrierProblems(in: link).isEmpty)
        #expect(Self.problems(in: status).isEmpty)
    }

    @Test("an entry of the allowed list fails when its file has no hit in a label, or is not read at all")
    func staleEntriesFail() {
        let allowed = ["Carrier.swift": "a reason", "Gone.swift": "a reason", "Plain.swift": "a reason",
                       "Styled.swift": "a reason"]
        let sources = [
            "Carrier.swift": #"Button { } label: { StatusLine("a", tone: .done) }"#,
            "Plain.swift": #"Button(action: go) { Text("a").foregroundStyle(Color.secondary) }"#,
            "Styled.swift": #"Button(action: go) { Text("a").foregroundStyle(.secondary) }"#,
        ]

        let read = Self.staleEntries(allowed, sources: sources)

        let expected = ["Gone.swift", "Plain.swift"].map { path in
            "`\(path)` is in the allowed list of ButtonLabelStyleTests and has no hierarchical style in a label any "
                + "more: remove its entry."
        }
        #expect(read == expected, "expected the entries of Gone.swift and Plain.swift, read \(read)")
    }

    @Test("the check of the files gives a stale entry, a status line in a label and a hierarchical style, in order")
    func failuresOfTheFiles() {
        let allowed = ["Gone.swift": "a reason", "Styled.swift": "a reason"]
        let styled = #"Button(action: go) { Text("a").foregroundStyle(.secondary) }"#
        let sources = [
            "Status.swift": #"Button { } label: { StatusLine("a", tone: .done) }"#,
            "Hit.swift": styled,
            "Styled.swift": styled,
        ]

        let read = Self.failures(allowed, sources: sources)

        let expected: [String] = [
            "`Gone.swift` is in the allowed list of ButtonLabelStyleTests and has no hierarchical style in a label any "
                + "more: remove its entry.",
            "`Status.swift:1`: a status line or the footer text style in the label of a button. Both take a "
                + "hierarchical style, which a button draws in its tint. Use a colour (`Color.secondary`) in a label "
                + "that must read as text.",
            "A hierarchical style in a button's label takes the button's tint, so text the person wrote reads as a "
                + "button: use Color.primary or Color.secondary, or .tint(.primary) on the button: [\"Hit.swift:1\"]",
        ]
        #expect(read == expected, "expected a stale entry, a status line and a hierarchical style, read \(read)")
    }

    @Test("no button label in the new stack has a hierarchical foreground style, a status line or a footer text style")
    func noHierarchicalStyleInALabel() throws {
        let controls = try Self.repositoryControls()
        var sources: [String: String] = [:]
        for path in try Self.swiftFiles() { sources[path] = try Repository.text(path) }

        for failure in Self.failures(Self.allowed, sources: sources, controls: controls) {
            Issue.record(Comment(rawValue: failure))
        }
        let pieces = Self.pieceProblems(in: sources, controls: controls)
        let files = Set(pieces.map { String($0.prefix { $0 != ":" }) })
        #expect(files == Set(Self.allowedPieces.keys),
                "A piece shown in the label of a button or a link names its colour, or is listed with why: \(pieces)")
    }
}
