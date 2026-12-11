import Testing
import Foundation

/// A control drawn in the accent shows its press without losing contrast. The styles of the design system keep the
/// label and its fill opaque while pressed, and every button, navigation link, menu or link of the app drawn in the
/// accent, or in the system's tint, goes through one of them, unless the system draws it.
@Suite("Buttons in the accent - an opaque press through the design system")
struct ButtonPressTests {

    // MARK: - The rule

    /// The controls the rule reads: each draws its label as a button does, and the system tints it.
    static let controlNames = ["Button", "NavigationLink", "Menu", "Link"]

    /// The styles of the design system, none of which fades a pressed control. None today: the buttons of the app take
    /// their look from the components of `PrestoCVNext/DesignSystem`. A style listed here is declared as a button style
    /// by a file of that folder (`everyListedStyleIsDeclared`).
    static let designSystemStyles: [String] = []

    /// The style the small sources below use in place of a style of the design system
    static let plantedStyle = "PlantedButtonStyle"

    /// The calls whose controls the system draws, press included: the bars of a navigation stack and of the keyboard
    /// (Liquid Glass), alerts, confirmation dialogs (`anchoredConfirmationDialog` presents one), swipe actions, and
    /// the items of a context menu or of a menu.
    static let systemContainers: Set<String> = [
        "toolbar", "ToolbarItem", "ToolbarItemGroup", "alert", "confirmationDialog", "anchoredConfirmationDialog",
        "swipeActions", "contextMenu", "Menu",
    ]

    /// A navigation link in a list or a form is one of its rows: the system draws its label in the colour of text,
    /// not in the tint, and its press as the row's highlight. One drawn in the accent still needs a style.
    static let untintedRowContainers: Set<String> = ["List", "Form"]

    /// The controls the system draws and presses although the source does not place them in one of the system's
    /// containers: the file, a piece of the call that tells the control, and why the system owns it.
    static let systemOwned: [(path: String, call: String, reason: String)] = []

    /// The colours that draw a control in the accent.
    static let accentTokens = ["Colors.accent", "Colors.onAccent", "primaryButton", "secondaryButton", "swipeActionTint", "accentColor", ".tint("]

    // MARK: - The rule on small sources

    /// A small source, and whether the rule rejects a control in it.
    struct Fixture: CustomTestStringConvertible, Sendable {
        let name: String
        let source: String
        let rejected: Bool
        var testDescription: String { name }
    }

    static let fixtures = [
        Fixture(name: "a Button in the accent", source: """
            struct Screen: View {
                var body: some View {
                    Button("Add") { add() }
                        .foregroundColor(DesignTokens.Colors.accent)
                }
            }
            """, rejected: true),
        Fixture(name: "a Button in the system's tint", source: """
            VStack {
                Button(action: add) { Label("Add", systemImage: "plus") }
            }
            """, rejected: true),
        Fixture(name: "a NavigationLink in the system's tint", source: """
            VStack {
                NavigationLink(value: Route.settings) { Text("Settings") }
            }
            """, rejected: true),
        Fixture(name: "a Menu in the accent", source: """
            Menu {
                Button("Rename") { rename() }
            } label: {
                Label("More", systemImage: "ellipsis").foregroundStyle(DesignTokens.Colors.accent)
            }
            """, rejected: true),
        Fixture(name: "a Link in the system's tint", source: """
            Link("Privacy policy", destination: policyURL)
            """, rejected: true),
        Fixture(name: "a Button built in a helper function", source: """
            struct Screen: View {
                var body: some View { addButton() }

                private func addButton() -> some View {
                    Button(action: add) {
                        Text("Add").foregroundColor(DesignTokens.Colors.accent)
                    }
                }
            }
            """, rejected: true),
        Fixture(name: "a Button with a role", source: """
            Button(role: .destructive) { delete() } label: {
                Text("Delete").foregroundColor(DesignTokens.Colors.accent)
            }
            """, rejected: true),
        Fixture(name: "an accent NavigationLink row of a List", source: """
            List {
                NavigationLink(value: Route.settings) {
                    Text("Settings").foregroundColor(DesignTokens.Colors.accent)
                }
            }
            """, rejected: true),
        Fixture(name: "a Button with a style of the design system", source: """
            Button(action: add) { Label("Add", systemImage: "plus") }
                .buttonStyle(PlantedButtonStyle())
            """, rejected: false),
        Fixture(name: "a NavigationLink with a style of the design system", source: """
            NavigationLink(value: Route.settings) { Text("Settings") }
                .buttonStyle(PlantedButtonStyle(isDisabled: false))
            """, rejected: false),
        Fixture(name: "a Menu with a style of the design system, and its items", source: """
            Menu {
                Button("Rename") { rename() }
            } label: {
                Text("More")
            }
            .buttonStyle(PlantedButtonStyle())
            """, rejected: false),
        Fixture(name: "a Button in a toolbar", source: """
            content.toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Add") { add() }.foregroundColor(DesignTokens.Colors.accent)
                }
            }
            """, rejected: false),
        Fixture(name: "a Menu in a toolbar", source: """
            content.toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu("More") { Button("Rename") { rename() } }
                }
            }
            """, rejected: false),
        Fixture(name: "a Button in an alert", source: """
            content.alert("Saved", isPresented: $isShowingAlert, actions: {
                Button("OK", role: .cancel) { }
            }, message: {
                Text("Your CV is saved.")
            })
            """, rejected: false),
        Fixture(name: "a NavigationLink row of a List in the colour of text", source: """
            List {
                NavigationLink(value: Route.settings) { Text("Settings") }
            }
            """, rejected: false),
        Fixture(name: "a Button that is only words in a comment or a string", source: """
            // Button("Add") { }.foregroundColor(DesignTokens.Colors.accent)
            Text("Button(Add) { } NavigationLink { } Menu { } Link(")
            """, rejected: false),
    ]

    @Test("The rule rejects an unprotected control in the accent or the tint, and passes a styled one or one the system draws",
          arguments: fixtures)
    func ruleOnSmallSources(fixture: Fixture) {
        let controls = Self.controls(in: ButtonScan(path: "Fixture.swift", text: fixture.source))

        #expect(!Self.unprotected(controls, styles: [Self.plantedStyle]).isEmpty == fixture.rejected,
                "\(fixture.name): \(controls.map { "\($0.name) in [\($0.enclosing.joined(separator: ", "))]" })")
    }

    @Test("The scanner sees a control wherever the source builds it, and not in a comment or a string", arguments: fixtures)
    func scannerSeesTheControls(fixture: Fixture) {
        let controls = Self.controls(in: ButtonScan(path: "Fixture.swift", text: fixture.source))

        if fixture.name.contains("comment") {
            #expect(controls.isEmpty, "\(controls.map(Self.describe))")
        } else {
            #expect(!controls.isEmpty, "the scanner sees no control in \(fixture.name)")
        }
    }

    @Test("Every style the list names is declared as a button style by a file of the folder")
    func everyListedStyleIsDeclared() throws {
        for problem in Self.undeclared(Self.designSystemStyles, in: try LookSources.repository()) {
            Issue.record(Comment(rawValue: problem))
        }
    }

    @Test("A listed style counts only when a file of the folder declares it as a button style")
    func aListedStyleThatNoFileDeclaresFails() throws {
        let repository = try LookSources.repository()
        let folder = "PrestoCVNext/DesignSystem/PlantedButtonStyle.swift"
        let screen = "PrestoCVNext/Features/Planted.swift"
        let view = "struct PlantedButtonStyle: View {\n    var body: some View { Text(\"a\") }\n}"
        let constrained = "struct PlantedButtonStyle<T>: View where T: ButtonStyle {\n"
            + "    var body: some View { Text(\"a\") }\n}"
        func style(_ conformance: String) -> String {
            "struct PlantedButtonStyle: \(conformance) {\n"
                + "    func makeBody(configuration: Configuration) -> some View {\n"
                + "        configuration.label\n    }\n}"
        }
        func problems(_ planted: [String: String]) -> [String] {
            Self.undeclared([Self.plantedStyle], in: repository.planting(planted))
        }
        let undeclared = [
            "`ButtonPressTests.designSystemStyles` names `PlantedButtonStyle`, which no file of "
                + "PrestoCVNext/DesignSystem declares as a button style: remove it from the list, or declare the "
                + "style there.",
        ]

        #expect(problems([:]) == undeclared, "no file declares it")
        #expect(problems([screen: view]) == undeclared, "a view of that name in a screen")
        #expect(problems([folder: view]) == undeclared, "a view of that name in the folder")
        #expect(problems([screen: style("ButtonStyle")]) == undeclared, "a button style of that name in a screen")
        #expect(problems([folder: style("MyButtonStyle")]) == undeclared, "a protocol whose name ends in ButtonStyle")
        #expect(problems([folder: style("ButtonStyleLike")]) == undeclared, "a protocol whose name starts with it")
        #expect(problems([folder: constrained]) == undeclared, "a view whose where clause names ButtonStyle")
        #expect(problems([folder: style("ButtonStyle")]) == [], "a button style of the folder")
        #expect(problems([folder: style("PrimitiveButtonStyle")]) == [], "a primitive button style of the folder")
    }

    @Test("A generic constraint in a where clause is no conformance of the type")
    func aConstraintIsNoConformance() {
        func views(_ source: String) -> [String] {
            let file = LookSources.File(path: "PrestoCVNext/DesignSystem/Planted.swift", source: source)
            return LookStructure.viewTypes(in: file.skeleton)
        }

        #expect(views("struct Planted<T>: Equatable where T: View {\n}") == [], "a where clause that names View")
        #expect(views("struct Planted<T>: View where T: Equatable {\n}") == ["Planted"], "View before the where clause")
        #expect(views("struct Planted: Anywhere, View {\n}") == ["Planted"], "a name that ends in where")
        #expect(views("struct Planted: whereabouts.Located, View {\n}") == ["Planted"], "a name that starts with where")
        #expect(views("struct Planted: `where`, View {\n}") == ["Planted"], "a where in backticks is a name")
        #expect(views("struct Planted: `where b`, View {\n}") == ["Planted"], "a raw name that starts with where")
        #expect(views("struct Planted: `a where`, View {\n}") == ["Planted"], "a raw name that ends in where")
    }

    /// The conformances that make a type a button style
    private static let buttonStyle = try! NSRegularExpression(pattern: #"\b(?:ButtonStyle|PrimitiveButtonStyle)\b"#)

    /// A problem for each name of `styles` that no file of PrestoCVNext/DesignSystem declares as a button style: a
    /// `struct`, `class` or `enum` of that name whose conformances, read up to `where` or its brace, name `ButtonStyle`
    /// or `PrimitiveButtonStyle` (`LookStructure.types(in:conformingTo:)`).
    static func undeclared(_ styles: [String], in sources: LookSources) -> [String] {
        let declared = Set(sources.folderFiles.flatMap { file in
            LookStructure.types(in: file.skeleton, conformingTo: buttonStyle)
        })
        return styles.filter { !declared.contains($0) }.map { style in
            "`ButtonPressTests.designSystemStyles` names `\(style)`, which no file of PrestoCVNext/DesignSystem "
                + "declares as a button style: remove it from the list, or declare the style there."
        }
    }

    // MARK: - Reading a control

    static func controls(in scan: ButtonScan) -> [ButtonScan.Use] {
        controlNames.flatMap { scan.uses(of: $0) }
    }

    /// The controls drawn in the accent or in the tint with no style of `styles`, outside what the system draws.
    static func unprotected(_ controls: [ButtonScan.Use], styles: [String]) -> [ButtonScan.Use] {
        controls.filter { control in
            (isInAccent(control) || isInTint(control, styles: styles)) && style(of: control, in: styles) == nil
                && !isSystemOwned(control)
        }
    }

    /// The style of `styles` that draws the control, if one does.
    static func style(of control: ButtonScan.Use, in styles: [String]) -> String? {
        styles.first { control.modifiers.contains(".buttonStyle(\($0)(") }
    }

    static func isInAccent(_ control: ButtonScan.Use) -> Bool {
        accentTokens.contains { (control.call + control.modifiers).contains($0) }
    }

    /// Whether the label takes the system's tint: the system's styles, all but the plain one, tint a label that sets no
    /// colour of its own; a navigation link that is a row of a list or a form takes the colour of text.
    static func isInTint(_ control: ButtonScan.Use, styles: [String]) -> Bool {
        let plain = control.modifiers.contains(".buttonStyle(.plain)") || control.modifiers.contains(".buttonStyle(PlainButtonStyle())")
        let row = control.name == "NavigationLink" && !untintedRowContainers.isDisjoint(with: control.enclosing)
        return !plain && !row && style(of: control, in: styles) == nil && !setsAColour(control.call + control.modifiers)
    }

    static func setsAColour(_ code: String) -> Bool {
        code.contains("foregroundColor(") || code.contains("foregroundStyle(")
    }

    static func isSystemOwned(_ control: ButtonScan.Use) -> Bool {
        !systemContainers.isDisjoint(with: control.enclosing)
            || systemOwned.contains { control.path == $0.path && control.call.contains($0.call) }
    }

    static func describe(_ control: ButtonScan.Use) -> String {
        "\(control.path):\(control.line): \(control.call.prefix { $0 != "\n" })"
    }
}

// MARK: - Helpers

/// The uses of a view in a Swift source, read from the source: each call with its trailing closures, its modifiers and
/// the calls it sits in. Comments and the text of string literals are blanked first, so that neither can unbalance a
/// bracket.
struct ButtonScan {
    struct Use {
        /// The view called, such as `Button`
        let name: String
        let path: String
        let line: Int
        /// The call with its trailing closures, which hold the label
        let call: String
        /// The modifiers chained after the call
        let modifiers: String
        /// The names of the calls and arguments around the use, innermost first: `ToolbarItem`, `toolbar`, ...
        let enclosing: [String]
    }

    let path: String
    private let code: [Character]

    init(path: String, text: String) {
        self.path = path
        self.code = Array(SwiftCode(text).skeleton.joined(separator: "\n"))
    }

    /// Every call of the view `name`, as `name(...)` or `name { ... }`.
    func uses(of name: String) -> [Use] {
        let target = Array(name)
        var result: [Use] = []
        var index = 0
        while index + target.count <= code.count {
            defer { index += 1 }
            guard Array(code[index..<index + target.count]) == target,
                  index == 0 || !(Self.isIdentifier(code[index - 1]) || code[index - 1] == "."),
                  index + target.count == code.count || !Self.isIdentifier(code[index + target.count]) else { continue }
            let open = skipBlanks(from: index + target.count, acrossLines: false)
            guard open < code.count, code[open] == "(" || code[open] == "{" else { continue }

            var end = closing(open) + 1
            while true {
                let next = skipBlanks(from: end, acrossLines: true)
                if next < code.count, code[next] == "{" {
                    end = closing(next) + 1
                } else if let closure = labelledClosure(at: next) {
                    end = closing(closure) + 1
                } else {
                    break
                }
            }
            let callEnd = end
            while true {
                let dot = skipBlanks(from: end, acrossLines: true)
                guard dot + 1 < code.count, code[dot] == ".", Self.isIdentifier(code[dot + 1]) else { break }
                end = dot + 1
                while end < code.count, Self.isIdentifier(code[end]) { end += 1 }
                let arguments = skipBlanks(from: end, acrossLines: false)
                if arguments < code.count, code[arguments] == "(" { end = closing(arguments) + 1 }
                while true {
                    let closure = skipBlanks(from: end, acrossLines: false)
                    guard closure < code.count, code[closure] == "{" else { break }
                    end = closing(closure) + 1
                }
            }
            result.append(Use(
                name: name,
                path: path,
                line: code[..<index].filter { $0 == "\n" }.count + 1,
                call: String(code[index..<callEnd]),
                modifiers: String(code[callEnd..<end]),
                enclosing: enclosing(index)
            ))
        }
        return result
    }

    // MARK: Brackets

    private func skipBlanks(from start: Int, acrossLines: Bool) -> Int {
        var index = start
        while index < code.count, code[index] == " " || code[index] == "\t" || (acrossLines && code[index] == "\n") { index += 1 }
        return index
    }

    /// The bracket that closes the one at `open`.
    private func closing(_ open: Int) -> Int {
        var depth = 0
        for index in open..<code.count {
            switch code[index] {
            case "(", "{", "[": depth += 1
            case ")", "}", "]":
                depth -= 1
                if depth == 0 { return index }
            default: break
            }
        }
        return code.count - 1
    }

    /// The bracket that opens the one at `close`.
    private func opening(_ close: Int) -> Int {
        var depth = 0
        for index in stride(from: close, through: 0, by: -1) {
            switch code[index] {
            case ")", "}", "]": depth += 1
            case "(", "{", "[":
                depth -= 1
                if depth == 0 { return index }
            default: break
            }
        }
        return 0
    }

    /// The opening brace of a labelled trailing closure starting at `start`, such as `label: {`.
    private func labelledClosure(at start: Int) -> Int? {
        var index = start
        while index < code.count, Self.isIdentifier(code[index]) { index += 1 }
        guard index > start else { return nil }
        index = skipBlanks(from: index, acrossLines: false)
        guard index < code.count, code[index] == ":" else { return nil }
        index = skipBlanks(from: index + 1, acrossLines: false)
        return index < code.count && code[index] == "{" ? index : nil
    }

    /// The names of the brackets that enclose `start`, innermost first.
    private func enclosing(_ start: Int) -> [String] {
        var names: [String] = []
        var depth = 0
        for index in stride(from: start - 1, through: 0, by: -1) {
            switch code[index] {
            case ")", "}", "]": depth += 1
            case "(", "{", "[":
                if depth > 0 { depth -= 1 } else { names.append(name(of: index)) }
            default: break
            }
        }
        return names
    }

    /// The call, the argument or the type a bracket belongs to: `toolbar` for `.toolbar {`, `alert` for
    /// `.alert(...) {`, `actions` for `actions: {`, `AddButton` for `struct AddButton: View {`.
    private func name(of open: Int) -> String {
        let lineStart = code[..<open].lastIndex(of: "\n").map { $0 + 1 } ?? 0
        let words = String(code[lineStart..<open]).split(whereSeparator: { " :<(,".contains($0) })
        if let keyword = words.firstIndex(where: { ["struct", "class", "enum", "extension", "actor"].contains($0) }),
           keyword + 1 < words.count {
            return String(words[keyword + 1])
        }
        func back(_ from: Int) -> Int {
            var index = from
            while index >= 0, code[index] == " " || code[index] == "\t" || code[index] == "\n" { index -= 1 }
            return index
        }
        var end = back(open - 1)
        if code[open] == "{", end >= 0, code[end] == ")" { end = back(opening(end) - 1) }
        if end >= 0, code[end] == ":" { end = back(end - 1) }
        var start = end
        while start >= 0, Self.isIdentifier(code[start]) { start -= 1 }
        return end > start ? String(code[(start + 1)...end]) : ""
    }

    private static func isIdentifier(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "_"
    }
}
