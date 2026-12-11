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
/// The check covers `Button` labels only. A `Link`'s label in the tint is the look of a link, which acts: Settings' `LinkRow`
/// keeps `.primary` and `.secondary` on purpose, so "Contact support", "Privacy policy" and "Source code" show in teal.
///
/// The check reads the code of the files, not their comments (`SwiftCode`).
@Suite("Button labels - a hierarchical style in a label takes the button's tint")
struct ButtonLabelStyleTests {

    // MARK: - The rule

    private static let folder = "PrestoCVNext/"

    /// A hierarchical foreground style written as a value: `.foregroundStyle(.secondary)`. A colour (`Color.secondary`) and a
    /// style chosen by a condition are not matched, nor is `.foregroundStyle(.tint)`.
    private static let hierarchical = try! NSRegularExpression(
        pattern: #"\.foregroundStyle\(\s*\.(primary|secondary|tertiary|quaternary|quinary)\s*\)"#
    )

    /// A status line, or the footer text style: both carry a hierarchical style inside the design system, where the
    /// line of the label does not show it.
    private static let carriesHierarchical = try! NSRegularExpression(pattern: #"\b(StatusLine\(|footerTextStyle\(\))"#)

    /// Where a label may use a hierarchical style, with why: a file, and the reason its buttons are not rows of the person's
    /// own text. Each entry covers every hit of its file, so a new one in that file needs a new look at the entry.
    private static let allowed: [String: String] = [
        "PrestoCVNext/Features/Settings/DiagnosticsView.swift":
            "The rows of the diagnostics list pick a run to read; they carry no text the person wrote. Left as they are by #622, "
            + "which is about the editor; their look is a question of its own",
        "PrestoCVNext/Features/Export/LookLine.swift":
            "The button is plain, so its label is not drawn in the tint; the word Design names the row. "
            + "#699 rebuilds the row.",
        "PrestoCVNext/Features/Settings/TipJarView.swift":
            "A tip's price shows beside its name on a button that buys it; no text the person wrote. Left as it is by #622, "
            + "which is about the editor; the look of the tip jar is a question of its own",
    ]

    /// The lines of `source` where the label of a button has a hierarchical foreground style, counted from 1. The label is
    /// the closure of the button and every property or function of the file that it names (and they name, in turn): a row
    /// that builds its texts in a helper has the texts in its label.
    static func problems(in source: String) -> [Int] {
        linesOfLabels(in: source, matching: hierarchical)
    }

    /// The lines of `source` where the label of a button holds a status line or the footer text style, counted from 1,
    /// read as `problems(in:)` reads a label.
    static func carrierProblems(in source: String) -> [Int] {
        linesOfLabels(in: source, matching: carriesHierarchical)
    }

    /// The lines of the labels of the buttons of `source` where `pattern` matches, counted from 1.
    private static func linesOfLabels(in source: String, matching pattern: NSRegularExpression) -> [Int] {
        let code = SwiftCode(source)
        let text = code.skeleton.joined(separator: "\n")
        let characters = Array(text.utf16)
        var found: [Int] = []
        let button = try! NSRegularExpression(pattern: #"\bButton\b"#)
        for match in button.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let label = labelRange(of: characters, from: match.range.location + match.range.length) else { continue }
            let first = characters[..<label.location].filter { $0 == 10 }.count
            let last = first + characters[label.location..<(label.location + label.length)].filter { $0 == 10 }.count
            for line in labelLines(first...last, in: code) where pattern.firstMatch(
                in: code.skeleton[line], range: NSRange(code.skeleton[line].startIndex..., in: code.skeleton[line])
            ) != nil {
                found.append(line + 1)
            }
        }
        return Array(Set(found)).sorted()
    }

    /// The lines of the label, and of the members of the file that the lines name, as far as the names lead.
    private static func labelLines(_ label: ClosedRange<Int>, in code: SwiftCode) -> Set<Int> {
        var lines = Set(label)
        var read = Set<Int>()
        var pending = Array(lines)
        let word = try! NSRegularExpression(pattern: #"\b[a-z][A-Za-z0-9_]*\b"#)
        while let line = pending.popLast() {
            guard read.insert(line).inserted else { continue }
            let text = code.skeleton[line]
            for name in word.matches(in: text, range: NSRange(text.startIndex..., in: text)).map({ (text as NSString).substring(with: $0.range) }) {
                guard let range = code.member(startingWith: "var \(name)") ?? code.member(startingWith: "func \(name)") else { continue }
                for member in range where lines.insert(member).inserted { pending.append(member) }
            }
        }
        return lines
    }

    /// The range of the label of the button whose name ends at `start`: the closure after `label:`, else the trailing closure
    /// of a button that is given its action by `action:`, else the only closure of a button written `Button { … }` with no
    /// `label:` (which has no label of its own to style). A button with no closure has a title text.
    private static func labelRange(of text: [UInt16], from start: Int) -> NSRange? {
        var index = skipSpaces(text, start)
        var parenthesised: NSRange?
        if index < text.count, text[index] == u("(") {
            guard let close = closing(text, index) else { return nil }
            parenthesised = NSRange(location: index, length: close - index + 1)
            index = skipSpaces(text, close + 1)
        }
        // `label: { … }` inside the parentheses
        if let inside = parenthesised {
            let words = String(utf16CodeUnits: Array(text[inside.location..<(inside.location + inside.length)]), count: inside.length)
            if let at = words.range(of: #"label:\s*\{"#, options: .regularExpression) {
                let brace = inside.location + words.utf16.distance(from: words.utf16.startIndex, to: at.upperBound) - 1
                if let close = closing(text, brace) { return NSRange(location: brace, length: close - brace + 1) }
            }
        }
        guard index < text.count, text[index] == u("{"), let close = closing(text, index) else { return nil }
        let first = NSRange(location: index, length: close - index + 1)
        let after = skipSpaces(text, close + 1)
        let label = Array("label:".utf16)
        if after + label.count <= text.count, Array(text[after..<(after + label.count)]) == label {
            let brace = skipSpaces(text, after + label.count)
            if brace < text.count, text[brace] == u("{"), let end = closing(text, brace) {
                return NSRange(location: brace, length: end - brace + 1)
            }
        }
        // a trailing closure after parentheses that name the action is the label; with none, it is the action
        guard let inside = parenthesised else { return nil }
        let words = String(utf16CodeUnits: Array(text[inside.location..<(inside.location + inside.length)]), count: inside.length)
        return words.contains("action:") ? first : nil
    }

    private static func u(_ character: Unicode.Scalar) -> UInt16 { UInt16(character.value) }

    private static func skipSpaces(_ text: [UInt16], _ from: Int) -> Int {
        var index = from
        while index < text.count, [32, 10, 9, 13].contains(text[index]) { index += 1 }
        return index
    }

    /// The index of the bracket that closes the one at `open`, read by the shared `SwiftCode.matching(_:in:)`.
    private static func closing(_ text: [UInt16], _ open: Int) -> Int? {
        let string = String(decoding: text, as: UTF16.self)
        return SwiftCode.matching(String.Index(utf16Offset: open, in: string), in: string)?.utf16Offset(in: string)
    }

    private static func swiftFiles() throws -> [String] {
        try Repository.presentFiles().filter { $0.hasPrefix(folder) && $0.hasSuffix(".swift") }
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

        #expect(Self.problems(in: trailing) == [3])
        #expect(Self.problems(in: labelled) == [4])
        #expect(Self.problems(in: inline) == [1])
        #expect(Self.problems(in: roled) == [2])
    }

    @Test("a colour, a style outside a label, an action and a comment are not found")
    func leavesTheRestAlone() {
        let source = """
        Text("a").foregroundStyle(.secondary)
        Button(action: go) {
            Text("a").foregroundStyle(Color.secondary)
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

    @Test("no button label in the new stack has a hierarchical foreground style, a status line or a footer text style")
    func noHierarchicalStyleInALabel() throws {
        var found: [String] = []
        for path in try Self.swiftFiles() where Self.allowed[path] == nil {
            let source = try Repository.text(path)
            found += Self.problems(in: source).map { "\(path):\($0)" }
            for line in Self.carrierProblems(in: source) {
                let message = "`\(path):\(line)`: a status line or the footer text style in the label of a button. "
                    + "Both take a hierarchical style, which a button draws in its tint. "
                    + "Use a colour (`Color.secondary`) in a label that must read as text."
                Issue.record(Comment(rawValue: message))
            }
        }

        #expect(
            found.isEmpty,
            "A hierarchical style in a button's label takes the button's tint, so text the person wrote reads as a button: use Color.primary or Color.secondary, or .tint(.primary) on the button: \(found)"
        )
    }
}
