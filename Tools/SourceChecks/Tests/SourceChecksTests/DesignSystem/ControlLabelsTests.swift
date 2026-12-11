import Testing
import Foundation

// MARK: - The reader of a control's label

/// A source with one control, and the label the reader must read: the text between the braces of the label closure (or
/// the name after `label:`), with its spaces made single; nil when the control has no label to read.
struct LabelCase: Sendable, CustomStringConvertible {
    let source: String
    let control: String
    let expected: String?

    init(_ source: String, _ control: String, _ expected: String?) {
        self.source = source
        self.control = control
        self.expected = expected
    }

    var description: String { source }
}

/// A source and the word of a list of the reader that decides how the source is read.
struct WordSample: Sendable, CustomStringConvertible {
    let source: String
    let word: String

    init(_ source: String, _ word: String) {
        self.source = source
        self.word = word
    }

    var description: String { source }
}

@Suite("The look - the label of a control, and where the system draws a control")
struct ControlLabelsTests {

    /// The label takers of a planted folder source, as `ActionRow` declares itself
    private static let takers = ControlLabels.labelTakers(inFolder: folder("ActionRow", """
        struct ActionRow<Label: View>: View {
            init(action: @escaping () -> Void, @ViewBuilder label: () -> Label) { }
        }
        """))

    /// One planted file of the folder, named after the type it declares
    private static func folder(_ name: String, _ code: String) -> [(path: String, code: SwiftCode)] {
        [(path: "PrestoCVNext/DesignSystem/\(name).swift", code: SwiftCode(code))]
    }

    private static func labels(_ source: String) -> [ControlLabel] {
        let controls = ControlLabels.systemControls.merging(takers) { _, taker in taker }
        return ControlLabels.labels(in: SwiftCode(source), of: controls)
    }

    /// The lines of each label of `source`, counted from 0
    private static func lines(_ source: String) -> [[Int]] {
        labels(source).map { $0.text.keys.sorted() }
    }

    /// The text of a snippet as the skeleton holds it (the text of a string blanked), with its spaces made single.
    private static func shown(_ code: String) -> String {
        SwiftCode(code).skeleton.joined(separator: " ").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The text of a label, without the braces of its closure, with its spaces made single.
    private static func read(_ label: ControlLabel) -> String {
        let lines = label.text.keys.sorted().compactMap { label.text[$0] }.joined(separator: " ")
        var text = lines.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if text.hasPrefix("{") && text.hasSuffix("}") { text = String(text.dropFirst().dropLast()) }
        return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    // MARK: Where a label is

    static let cases: [LabelCase] = [
        LabelCase("Button(action: go) {\n    Text(\"a\")\n        .foregroundStyle(.secondary)\n}", "Button",
                  "Text(\"a\") .foregroundStyle(.secondary)"),
        LabelCase("Button {\n    go()\n} label: {\n    Image(systemName: \"x\").foregroundStyle(.tertiary)\n}",
                  "Button", "Image(systemName: \"x\").foregroundStyle(.tertiary)"),
        LabelCase(#"Button(action: go, label: { Text("a").foregroundStyle(.primary) })"#, "Button",
                  #"Text("a").foregroundStyle(.primary)"#),
        LabelCase("Button(role: .destructive, action: go) {\n"
                    + "    Label(\"a\", systemImage: \"x\").foregroundStyle(.quaternary)\n}",
                  "Button", "Label(\"a\", systemImage: \"x\").foregroundStyle(.quaternary)"),
        LabelCase(#"Button("a") { go() }"#, "Button", nil),
        LabelCase(#"Button { go() }"#, "Button", nil),
        LabelCase(#"Toggle(isOn: $on) { Text("a") }"#, "Toggle", #"Text("a")"#),
        LabelCase(#"NavigationLink { Detail() } label: { Text("a") }"#, "NavigationLink", #"Text("a")"#),
        LabelCase(#"NavigationLink(value: id) { Text("a") }"#, "NavigationLink", #"Text("a")"#),
        LabelCase(#"Menu { Button("a") {} } label: { Text("b") }"#, "Menu", #"Text("b")"#),
        LabelCase(#"Menu("b") { Button("a") {} }"#, "Menu", nil),
        LabelCase(#"DisclosureGroup(isExpanded: $open) { Text("a") } label: { Text("b") }"#, "DisclosureGroup",
                  #"Text("b")"#),
        LabelCase(#"Picker(selection: $x) { Text("a") } label: { Text("b") }"#, "Picker", #"Text("b")"#),
        LabelCase(#"ShareLink(items: files) { Label("a", symbol: .share) }"#, "ShareLink",
                  #"Label("a", symbol: .share)"#),
        LabelCase(#"ActionRow(action: go) { Text("a") }"#, "ActionRow", #"Text("a")"#),
        LabelCase(#"ActionRow { go() } label: { Text("a") }"#, "ActionRow", #"Text("a")"#),
        LabelCase(#"Button.init(action: go) { Text("a") }"#, "Button", #"Text("a")"#),
        LabelCase(#"Button<Text>(action: go) { Text("a") }"#, "Button", #"Text("a")"#),
        LabelCase(#"Button(action: go, label: rowLabel)"#, "Button", "rowLabel"),
        LabelCase(#"Button(action: go, label: self.rowLabel)"#, "Button", "self.rowLabel"),
        LabelCase(#"Stepper(value: $n) { Text("a") }"#, "Stepper", #"Text("a")"#),
        LabelCase(#"Stepper { Text("a") } onIncrement: { up() } onDecrement: { down() }"#, "Stepper", #"Text("a")"#),
        LabelCase(#"Slider(value: $v) { Text("a") } onEditingChanged: { _ in }"#, "Slider", #"Text("a")"#),
        LabelCase(#"Button(intent: Refresh()) { Text("a") }"#, "Button", #"Text("a")"#),
        LabelCase(#"Toggle(isOn: on, intent: Flip()) { Text("a") }"#, "Toggle", #"Text("a")"#),
        LabelCase(#"PhotosUI.PhotosPicker(selection: $p) { Text("a") }"#, "PhotosPicker", #"Text("a")"#),
        // Each control and each argument label of `systemControls`, with a label that only it lets the reader see.
        LabelCase(#"NavigationLink(destination: Detail()) { Text("a") }"#, "NavigationLink", #"Text("a")"#),
        LabelCase(#"ShareLink(item: url) { Text("a") }"#, "ShareLink", #"Text("a")"#),
        LabelCase(#"Stepper(onIncrement: up, onDecrement: down) { Text("a") }"#, "Stepper", #"Text("a")"#),
        LabelCase(#"Slider(value: $v, in: 0...1) { Text("a") }"#, "Slider", #"Text("a")"#),
        LabelCase(#"DatePicker(selection: $d) { Text("a") }"#, "DatePicker", #"Text("a")"#),
        LabelCase(#"MultiDatePicker(selection: $d) { Text("a") }"#, "MultiDatePicker", #"Text("a")"#),
        LabelCase(#"ColorPicker(selection: $c) { Text("a") }"#, "ColorPicker", #"Text("a")"#),
        LabelCase(#"TextField(text: $t) { Text("a") }"#, "TextField", #"Text("a")"#),
        LabelCase(#"TextField(value: $n, format: .number) { Text("a") }"#, "TextField", #"Text("a")"#),
        LabelCase(#"SecureField(text: $t) { Text("a") }"#, "SecureField", #"Text("a")"#),
        LabelCase(#"LabeledContent { Text("v") } label: { Text("a") }"#, "LabeledContent", #"Text("a")"#),
        LabelCase(#"ControlGroup { Button("b") { } } label: { Text("a") }"#, "ControlGroup", #"Text("a")"#),
        // The system writes the intent of a toggle beside `isOn:`; written `isOn :`, with a space the compiler accepts,
        // that label is not read, so `intent:` alone lets the reader see the label.
        LabelCase(#"Toggle(isOn : on, intent: Flip()) { Text("a") }"#, "Toggle", #"Text("a")"#),
        // A closure followed by `onEditingChanged:` is the label, whatever the brackets hold: `value :`, with a space
        // the compiler accepts, is not read, so only `onEditingChanged:` lets the reader see the label.
        LabelCase(#"Slider(value : $v) { Text("a") } onEditingChanged: { _ in }"#, "Slider", #"Text("a")"#),
    ]

    @Test("The label of a control is read in each way the control is written, and only the label", arguments: cases)
    func readsTheLabel(sample: LabelCase) {
        let found = Self.labels(sample.source).filter { $0.control == sample.control }
        let read = found.map(Self.read)

        #expect(read == (sample.expected.map { [Self.shown($0)] } ?? []),
                "\(sample.control): expected the label \(sample.expected ?? "none"), read \(read)")
    }

    // MARK: Following the names of a label

    @Test("A label that names a member of its file has the lines of that member, found by its whole name")
    func followsMembers() {
        let source = """
            struct V {
                var titleLine: some View { Text("a") }
                var title: some View { Text("a") }
                func rows() -> some View { Text("a") }
                func row() -> some View {
                    HStack { Text("a") }
                }
                var body: some View {
                    Button(action: go) { title }
                    Button(action: go) { row() }
                }
            }
            """
        let found = Self.labels(source)

        #expect(found.map { $0.text.keys.sorted() } == [[2, 8], [4, 5, 6, 9]],
                "Button: expected the lines [2, 8] and [4, 5, 6, 9], read \(found.map { $0.text.keys.sorted() })")
    }

    @Test("A member is found whatever its access modifier or attribute")
    func followsMembersWithModifiers() {
        let source = """
            struct V {
                fileprivate var title: some View { Text("a") }
                @ViewBuilder var row: some View { Text("a") }
                @ViewBuilder private func line() -> some View { Text("a") }
                public private(set) var note: some View { Text("a") }
                var body: some View {
                    Button(action: go) { title }
                    Button(action: go) { row }
                    Button(action: go) { line() }
                    Button(action: go) { note }
                }
            }
            """
        let found = Self.labels(source)

        #expect(found.map { $0.text.keys.sorted() } == [[1, 6], [2, 7], [3, 8], [4, 9]],
                "Button: expected the lines of title, row, line and note, read \(found.map { $0.text.keys.sorted() })")
    }

    @Test("A name after label:, a constant of the function and a name after a dot are followed")
    func followsNamesInEachForm() {
        let rowLabel = "func rowLabel() -> some View { HStack { Text(\"a\") } }\nButton(action: go, label: rowLabel)"
        let content = "func f() {\n    let content = HStack { Text(\"a\") }\n    Button(action: go) { content }\n}"
        let row = "var row: some View {\n    Text(\"a\")\n}\n"
        let dotted = ["self.row", "Self.row", "Parts.row", "item.row"].map { row + "Button(action: go) { \($0) }" }

        #expect(Self.lines(rowLabel) == [[0, 1]], "Button: expected the lines of rowLabel")
        #expect(Self.lines(content) == [[1, 2]], "Button: expected the line of content")
        for source in dotted {
            #expect(Self.lines(source) == [[0, 1, 2, 3]], "Button: expected the lines of row in \(source)")
        }
    }

    @Test("A name after a dot with no name before it, or before a colon, is not followed")
    func leavesOtherNames() {
        let share = "private var share: some View { HStack { } }\nButton(action: go) { Label(\"a\", symbol: .share) }"
        let export = "func export() { }\nButton(action: go) { Label(\"a\", symbol: .export) }"
        let row = "func row() -> some View { HStack { } }\nButton(action: go) { Label(\"a\", symbol: .row) }\n"
            + "Button(action: go) { Text(\"a\").row() }"

        #expect(Self.lines(share) == [[1]], "Button: expected the label's own line alone")
        #expect(Self.lines(export) == [[1]], "Button: expected the label's own line alone")
        #expect(Self.lines(row) == [[1], [2]], "Button: expected the labels' own lines alone")
    }

    // MARK: The whole label

    @Test("The views at the top level of a label are counted; an if with its else is one")
    func countsViews() {
        let two = Self.labels(#"Button(action: go) { Text("a"); Text("b") }"#)
        let choice = Self.labels(#"Button(action: go) { if busy { ProgressView() } else { Text("a") } }"#)
        let name = Self.labels(#"Button(action: go, label: content)"#)

        #expect(two.map(\.views) == [2], "Button: expected 2 views, read \(two.map(\.views))")
        #expect(choice.map(\.views) == [1], "Button: expected 1 view, read \(choice.map(\.views))")
        #expect(name.map(\.views) == [nil],
                "Button: a label that is a name has no count of views, read \(name.map(\.views))")
    }

    @Test("A label that is a name has an unread name unless its file gives the name a body or a value on its line")
    func namesThatCannotBeRead() {
        let samples: [(source: String, unread: String?)] = [
            ("let content: () -> Content\nButton(action: go, label: content)", "content"),
            ("func content() -> some View { Text(\"a\") }\nButton(action: go, label: content)", nil),
            ("let content: Content\nButton(action: go) { content }", "content"),
            ("Button(action: go) { content }", "content"),
            ("var content: some View { Text(\"a\") }\nButton(action: go) { content }", nil),
            ("let content = Text(\"a\")\nButton(action: go) { content }", nil),
            ("Button(action: go) { item.rowLabel }", "rowLabel"),
            ("var title: some View { Text(\"a\") }\n"
                + "Button(action: go) { title.foregroundStyle(Color.secondary) }", nil),
            ("Button(action: go) { Text(\"a\") }", nil),
        ]

        for sample in samples {
            let read = Self.labels(sample.source).map(\.unreadName)
            #expect(read == [sample.unread],
                    "Button: expected the unread name \(sample.unread ?? "none"), read \(read) in \(sample.source)")
        }
    }

    /// A label that starts with a keyword, a literal or `nil`, one for each word that starts no name: the label is no
    /// name, so it has no unread name. `let` and `var` stand after `label:`: in a closure, a statement that starts with
    /// either is no view, so only a name after `label:` brings them to the rule on names. A closure with a `return`
    /// is no view builder, so `while`, `guard` and `repeat` stand in it as the compiler accepts them.
    static let keywordLabels: [WordSample] = [
        WordSample(#"Button(action: go) { if busy { ProgressView() } else { Text("a") } }"#, "if"),
        WordSample(#"Button(action: go) { switch state { case .on: Text("a") default: Text("b") } }"#, "switch"),
        // Not a form the compiler accepts (a view builder takes no `for`); no label of one statement starts with it.
        WordSample(#"Button(action: go) { for word in words { Text(word) } }"#, "for"),
        WordSample(#"Button(action: go) { while true { return Text("a") } }"#, "while"),
        WordSample(#"Button(action: go) { guard false else { return Text("a") } }"#, "guard"),
        // Not a form the compiler accepts (no Swift puts `let` after `label:`); the word is on the list, so it stays.
        WordSample(#"Button(action: go, label: let)"#, "let"),
        // Not a form the compiler accepts (no Swift puts `var` after `label:`); the word is on the list, so it stays.
        WordSample(#"Button(action: go, label: var)"#, "var"),
        WordSample(#"Button(action: go) { return Text("a") }"#, "return"),
        WordSample(#"Button(action: go) { try Text("a") }"#, "try"),
        // Not a form the compiler accepts (a label closure is not async); no form puts `await` first in a label.
        WordSample(#"Button(action: go) { await Text("a") }"#, "await"),
        WordSample(#"Button(action: go) { do { Text("a") } }"#, "do"),
        WordSample(#"Button(action: go) { repeat { return Text("a") } while true }"#, "repeat"),
        // Not a form the compiler accepts (a label that returns a view needs a statement after `defer`); it stays.
        WordSample(#"Button(action: go) { defer { go() } }"#, "defer"),
        // Not a form the compiler accepts (`in` needs a signature before it, which is a view to the reader); it stays.
        WordSample("Button(action: go) {\n    in Text(\"a\")\n}", "in"),
        WordSample(#"Button(action: go) { nil as Text? }"#, "nil"),
        WordSample(#"Button(action: go) { true ? Text("a") : Text("b") }"#, "true"),
        WordSample(#"Button(action: go) { false ? Text("a") : Text("b") }"#, "false"),
    ]

    @Test("A label that starts with a keyword, a literal or nil is no name, so nothing is left unread",
          arguments: keywordLabels)
    func keywordsStartNoName(sample: WordSample) {
        let read = Self.labels(sample.source).map(\.unreadName)

        #expect(read == [nil], "Button: a label that starts with `\(sample.word)` has no unread name, read \(read)")
    }

    /// A label of one view and one statement that is no view, one for each word that starts no view. A `case` stands at
    /// the top level of a label only on the line after an `if`.
    static let statementsThatAreNoView: [WordSample] = [
        WordSample(#"Button(action: go) { let a = 1; Text("a") }"#, "let"),
        WordSample(#"Button(action: go) { var a = 1; Text("a") }"#, "var"),
        WordSample("Button(action: go) {\n    if busy { ProgressView() }\n    else { Text(\"a\") }\n}", "else"),
        WordSample("Button(action: go) {\n    if\n    case .on = state { Text(\"a\") }\n}", "case"),
        // Not a form the compiler accepts (no Swift puts `default` at the top level of a label); the word is on the
        // list, so it stays.
        WordSample("Button(action: go) {\n    Text(\"a\")\n    default\n}", "default"),
        WordSample("Button(action: go) {\n#if os(iOS)\n    Text(\"a\")\n#endif\n}", "#if"),
        WordSample("Button(action: go) {\n#if os(iOS)\n#elseif os(macOS)\n    Text(\"a\")\n#endif\n}", "#elseif"),
        WordSample("Button(action: go) {\n#if os(iOS)\n#else\n    Text(\"a\")\n#endif\n}", "#else"),
        WordSample("Button(action: go) {\n    Text(\"a\")\n#if os(iOS)\n#endif\n}", "#endif"),
    ]

    @Test("A statement that starts with let, var, else, case, default or a compiler condition is no view",
          arguments: statementsThatAreNoView)
    func statementsThatAreNoViewAreNotCounted(sample: WordSample) {
        let views = Self.labels(sample.source).map(\.views)

        #expect(views == [1], "Button: a statement that starts with `\(sample.word)` is no view, read \(views)")
    }

    /// A control on line 2, in the block of a place word that opens no place, one for each word that keeps a place word
    /// from opening one: a declaration (`let`, `var`, `func`), the parameters of a closure (`in`), a case of a switch,
    /// or a statement that starts with `if`, `else if`, `guard`, `while` or `for`. The control stands in a page. Each
    /// place word here is one that takes a lone closure, or `alert` with its argument list, so that only the word of
    /// the sample keeps it from opening a place.
    static let wordsBeforeAPlace: [WordSample] = [
        WordSample("if a,\n    let toolbar { Button(\"a\") { } }", "let"),
        WordSample("if a,\n    var toolbar { Button(\"a\") { } }", "var"),
        WordSample("func toolbar() {\n    Button(\"a\") { }\n}", "func"),
        WordSample("ForEach(rows) { row in toolbar {\n    Button(\"a\") { }\n} }", "in"),
        WordSample("switch mode { case alert(actions: {\n    Button(\"a\") { }\n}): break\ndefault: break\n}", "case"),
        WordSample("if model.toolbar {\n    Button(\"a\") { }\n}", "if"),
        WordSample("if a { } else if model.toolbar {\n    Button(\"a\") { }\n}", "else if"),
        WordSample("guard model.alert(actions: {\n    Button(\"a\") { }\n}) else { return }", "guard"),
        WordSample("while model.toolbar {\n    Button(\"a\") { }\n}", "while"),
        WordSample("for row in model.toolbar {\n    Button(\"a\") { }\n}", "for"),
    ]

    @Test("A place word after let, var, func, in or case, or in a statement of a condition, opens no place",
          arguments: wordsBeforeAPlace)
    func wordsThatOpenNoPlace(sample: WordSample) {
        let text = NumberedText(SwiftCode(sample.source).skeleton.joined(separator: "\n"))
        let lines = ControlLabels.systemControlHits(in: text).filter { !$0.isDeclaration }.map(\.line)

        #expect(lines == [2], "after `\(sample.word)` a place word opens no place: expected line 2, read \(lines)")
    }

    // MARK: The folder

    @Test("An open slot is a type of the folder that takes a ViewBuilder closure under another name than label:")
    func readsOpenSlots() {
        let slot = "struct Slot<C: View>: View {\n    init(@ViewBuilder content: () -> C) { }\n}"
        let row = "struct Row<L: View>: View {\n"
            + "    init(action: @escaping () -> Void, @ViewBuilder label: () -> L) { }\n}"

        #expect(ControlLabels.openSlots(inFolder: Self.folder("Slot", slot)) == ["Slot"])
        #expect(ControlLabels.openSlots(inFolder: Self.folder("Row", row)).isEmpty)
        #expect(ControlLabels.labelTakers(inFolder: Self.folder("Row", row)) == ["Row": ["action:"]])
    }

    @Test("The folder of the repository gives the label takers and the open slots of the rows and buttons it holds")
    func readsTheRepositoryFolder() throws {
        let folder = try LookSources.repository().folderFiles.map(\.skeleton)
        let takers = ControlLabels.labelTakers(inFolder: folder)
        let slots = ControlLabels.openSlots(inFolder: folder)

        let expected: [String: Set<String>] = [
            "ActionButton": ["action:"], "ActionRow": ["action:"], "TickRow": ["action:"], "SwitchRow": ["isOn:"],
        ]
        for (name, labels) in expected {
            #expect(takers[name] == labels,
                    "\(name): expected the label taker with \(labels), read \(takers[name] ?? [])")
        }
        let someSlots: Set<String> = ["SideBySide", "NameAndValue", "InlineNotice", "ValueMenu", "PageLinkRow"]
        #expect(slots.isSuperset(of: someSlots), "\(slots.sorted())")
    }

    @Test("A folder file holds a control unless its only line with one extends a control of the system")
    func readsAHeldControl() {
        let extended = NumberedText("""
            extension Button where Label == Text {
                init(words: LocalizedStringKey) { self.init(words) { } }
            }
            """)
        let built = NumberedText("struct Tap: View {\n    var body: some View { Button(\"a\") { } }\n}")

        #expect(ControlLabels.heldControl(in: extended) == nil)
        #expect(ControlLabels.heldControl(in: built) == "Button")
    }

    // MARK: The places

    @Test("A private member used only in a bar is a place member; two members that use only each other are not")
    func readsPlaceMembers() {
        let bar = NumberedText(SwiftCode("""
            var body: some View { Text("a").toolbar { ToolbarItem { save } } }
            private var save: some View { Button("a") { } }
            """).skeleton.joined(separator: "\n"))
        let circle = NumberedText(SwiftCode("""
            private var first: some View { second }
            private var second: some View { Group { first; Button("a") { } } }
            """).skeleton.joined(separator: "\n"))

        #expect(ControlLabels.placeMembers(in: bar).map(\.name) == ["save"])
        #expect(ControlLabels.placeMembers(in: circle).isEmpty)
        #expect(ControlLabels.places(in: bar).count == 2, "the closure of toolbar and the one of ToolbarItem")
    }

    @Test("A control in a bar item stands in a place; one in a popover opened from a bar item does not")
    func standsInAPlace() throws {
        let source = #".toolbar { ToolbarItem { Button("a") { }.popover(isPresented: $on) { Button("b") { } } } }"#
        let text = NumberedText(SwiftCode(source).skeleton.joined(separator: "\n"))
        let first = try #require(source.range(of: "Button(\"a\")")).lowerBound.utf16Offset(in: source)
        let second = try #require(source.range(of: "Button(\"b\")")).lowerBound.utf16Offset(in: source)

        #expect(ControlLabels.standsInAPlace(first, in: text))
        #expect(!ControlLabels.standsInAPlace(second, in: text))
        #expect(ControlLabels.systemControlHits(in: text) == [.init(line: 1, name: "Button", isDeclaration: false)])
    }

    @Test("A Menu in a page is a hit of its own, and the items of its content stand where the system draws them")
    func aMenuInAPageHoldsItsItems() {
        let source = """
            Menu {
                Button("a") { }
            } label: {
                Text("b")
            }
            """
        let text = NumberedText(SwiftCode(source).skeleton.joined(separator: "\n"))
        let hits = ControlLabels.systemControlHits(in: text)

        #expect(hits == [.init(line: 1, name: "Menu", isDeclaration: false)],
                "Menu: expected the hit of the Menu alone on line 1, read \(hits)")
    }
}
