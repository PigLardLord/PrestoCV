import Foundation

// MARK: - The label of a control

/// One label of one control: where the control starts, and the text of the label by line.
struct ControlLabel: Sendable {
    /// The control: "Button", "NavigationLink", "ActionRow", …
    let control: String
    /// The line of the control's name, counted from 0
    let line: Int
    /// Line -> the part of that line that belongs to the label: the label's own text, then the whole lines of the
    /// members of the file that it names (and they name, in turn)
    let text: [Int: String]
    /// The first line of the label itself, counted from 0
    let firstLine: Int
    /// The view statements at the top level of the label's closure; nil when the label is a name
    let views: Int?
    /// The name the label is, when the file gives that name no body to read
    let unreadName: String?
}

/// The reader of the labels of controls (the family `label` of `LookValuesTests`, and `ButtonLabelStyleTests`), and of
/// the places where the system draws a control (the family `systemControl`). Everything reads the skeleton of a file:
/// comments and the text of strings blanked, lines and columns kept (`SwiftCode`). Brackets and braces are matched by
/// `SwiftCode.matching(_:in:)`.
enum ControlLabels {

    // MARK: The controls

    /// The system's controls that take a label, with the argument labels that make a lone trailing closure the label.
    /// A control with none reads its label only after `label:`: its lone closure is its content.
    static let systemControls: [String: Set<String>] = [
        "Button": ["action:", "intent:"], "Toggle": ["isOn:", "intent:"], "NavigationLink": ["destination:", "value:"],
        "Link": ["destination:"], "ShareLink": ["item:", "items:"], "Stepper": ["value:", "onIncrement:"],
        "Slider": ["value:"], "DatePicker": ["selection:"], "MultiDatePicker": ["selection:"],
        "ColorPicker": ["selection:"], "PhotosPicker": ["selection:"], "TextField": ["text:", "value:"],
        "SecureField": ["text:"], "Menu": [], "DisclosureGroup": [], "Picker": [], "LabeledContent": [],
        "ControlGroup": [],
    ]

    /// The closed list of the family `systemControl`: every control of SwiftUI, and those of PhotosUI,
    /// AuthenticationServices and StoreKit.
    static let closedList = [
        "Button", "NavigationLink", "Link", "ShareLink", "PasteButton", "EditButton", "RenameButton", "Toggle",
        "Picker", "Menu", "DisclosureGroup", "OutlineGroup", "Stepper", "Slider", "DatePicker", "MultiDatePicker",
        "ColorPicker", "PhotosPicker", "TextField", "SecureField", "TextEditor", "LabeledContent", "ControlGroup",
        "SettingsLink", "HelpLink", "NewDocumentButton", "SignInWithAppleButton", "ProductView", "StoreView",
        "SubscriptionStoreView",
    ]

    /// A name with no word character or dot before it, after the name of its module or of any type, or alone
    static let module = #"(?<![\w.])(?:[A-Z_]\w*\.)?"#
    private static let control = try! NSRegularExpression(
        pattern: module + "(" + closedList.joined(separator: "|") + #")\b"#
    )
    private static let importLine = try! NSRegularExpression(pattern: #"\A\s*import\b"#)
    private static let extensionOfAControl = try! NSRegularExpression(
        pattern: #"\A\s*extension\s+(?:"# + closedList.joined(separator: "|") + #")\b"#
    )

    // MARK: Reading a label

    /// A name, or a chain of names joined by dots that ends with a name that starts with a lower-case letter
    private static let chain = #"(?:[A-Za-z_]\w*\.)*[a-z_]\w*\b"#
    private static let labelBrace = try! NSRegularExpression(pattern: #"label:\s*\{"#)
    private static let labelName = try! NSRegularExpression(pattern: #"label:\s*("# + chain + ")")
    private static let chainAtStart = try! NSRegularExpression(pattern: chain)
    /// The argument labels of the closure that follows the label of `Stepper` and `Slider`
    private static let firstClosure = ["onIncrement:", "onEditingChanged:"]
    /// A name that rule 5 follows: no dot before it and no colon after it; or after a name and a dot
    private static let bareName = try! NSRegularExpression(pattern: #"(?<![\w.])[a-z][A-Za-z0-9_]*\b(?!\s*:)"#)
    private static let memberName = try! NSRegularExpression(pattern: #"(?<=\w)\.([a-z][A-Za-z0-9_]*)\b(?!\s*:)"#)
    /// The words that start no name
    private static let noName: Set<String> = [
        "if", "switch", "for", "while", "guard", "let", "var", "return", "try", "await", "do", "repeat", "defer", "in",
        "nil", "true", "false",
    ]
    private static let noView = try! NSRegularExpression(
        pattern: #"\A(let|var|else|case|default|#if|#elseif|#else|#endif)\b"#
    )
    private static let endsWithIn = try! NSRegularExpression(pattern: #"\bin\z"#)
    private static let declarationModifiers = [
        "private", "fileprivate", "internal", "package", "public", "open", "static", "class", "final", "override",
        "lazy", "mutating", "nonmutating", "nonisolated", "indirect", "required", "convenience",
    ].joined(separator: "|")
    /// A declaration where it starts its line, after its attributes and modifiers: `var <name>`, `func <name>` or
    /// `let <name>`
    fileprivate static let declaration = NumberedText.lines(
        #"^[ \t]*(?:@\w+(?:\([^)]*\))?\s+|(?:"# + declarationModifiers + #")(?:\((?:set)\))?\s+)*"#
            + #"(var|func|let) ([A-Za-z_][A-Za-z0-9_]*)(?![A-Za-z0-9_])"#
    )

    /// The labels of the controls named in `controls`, in the order they are written.
    static func labels(in code: SwiftCode, of controls: [String: Set<String>]) -> [ControlLabel] {
        labels(in: NumberedText(code.skeleton.joined(separator: "\n")), of: controls)
    }

    /// The labels of the controls named in `controls` in a skeleton, in the order they are written.
    static func labels(in text: NumberedText, of controls: [String: Set<String>]) -> [ControlLabel] {
        guard !controls.isEmpty else { return [] }
        let names = controls.keys.sorted().map(NumberedText.escaped).joined(separator: "|")
        let written = try! NSRegularExpression(pattern: module + "(" + names + #")\b"#)
        let declarations = Declarations(text)
        var labels: [ControlLabel] = []
        for found in text.matches(written) {
            let control = text.group(found, 1)
            let argumentLabels = controls[control] ?? []
            guard let range = labelRange(in: text, after: NSMaxRange(found.range), argumentLabels: argumentLabels)
            else { continue }
            let own = masked(text, range)
            var views: Int?
            var single: String?
            if text.units[range.lowerBound] != 123 {
                single = text.slice(range.lowerBound, range.upperBound + 1)
            } else {
                let statements = topViews(own)
                views = statements.count
                single = statements.count == 1 ? statements[0] : nil
            }
            let unread = single.flatMap { labelName($0, declarations) }.flatMap { declarations.readable($0) ? nil : $0 }
            labels.append(ControlLabel(control: control, line: text.line(at: found.range.location) - 1,
                                       text: followed(own, in: text, declarations), firstLine: own.keys.min() ?? 0,
                                       views: views, unreadName: unread))
        }
        return labels
    }

    /// The offsets of the first and the last character of the label of the control whose name ends at `start`: rule 1.
    private static func labelRange(in text: NumberedText, after start: Int,
                                   argumentLabels: Set<String>) -> ClosedRange<Int>? {
        let units = text.units
        var index = skip(units, start)
        if index < units.count, units[index] == 60 {
            guard let close = closingAngle(units, index) else { return nil }
            index = skip(units, close + 1)
        }
        if starts(units, ".init", at: index) { index = skip(units, index + 5) }
        var inside: ClosedRange<Int>?
        if index < units.count, units[index] == 40 {
            guard let close = closing(text, index) else { return nil }
            inside = index...close
            let words = text.slice(index, close + 1)
            if let found = LookStructure.first(labelBrace, in: words) {
                let brace = index + NSMaxRange(found.range) - 1
                if let end = closing(text, brace) { return brace...end }
            }
            if let found = LookStructure.first(labelName, in: words) {
                let name = found.range(at: 1)
                return (index + name.location)...(index + NSMaxRange(name) - 1)
            }
            index = skip(units, close + 1)
        }
        guard index < units.count, units[index] == 123, let close = closing(text, index) else { return nil }
        let first = index...close
        let after = skip(units, close + 1)
        if starts(units, "label:", at: after) {
            let brace = skip(units, after + 6)
            if brace < units.count, units[brace] == 123, let end = closing(text, brace) { return brace...end }
            if let found = match(chainAtStart, in: text.text, at: brace) {
                return found.range.location...(NSMaxRange(found.range) - 1)
            }
        }
        if firstClosure.contains(where: { starts(units, $0, at: after) }) { return first }
        guard let inside, !argumentLabels.isEmpty else { return nil }
        let words = text.slice(inside.lowerBound, inside.upperBound + 1)
        return argumentLabels.contains { words.contains($0) } ? first : nil
    }

    /// Rule 4: line -> the part of that line inside the label, from the line of its first character to the line of
    /// its last; what stands before the label on its first line is blanked, so the columns are kept.
    private static func masked(_ text: NumberedText, _ range: ClosedRange<Int>) -> [Int: String] {
        var lines: [Int: String] = [:]
        var start = text.lineStart(range.lowerBound)
        var number = text.line(at: range.lowerBound)
        while start <= range.upperBound {
            let end = text.offset(of: 10, from: start)
            let low = max(start, range.lowerBound)
            let high = min(end, range.upperBound + 1)
            lines[number - 1] = String(repeating: " ", count: low - start) + text.slice(low, high)
            start = end + 1
            number += 1
        }
        return lines
    }

    /// Rule 5: the label's lines, and the whole lines of each declaration of the file that a followed name starts, as
    /// far as the names lead.
    private static func followed(_ own: [Int: String], in text: NumberedText,
                                 _ declarations: Declarations) -> [Int: String] {
        var lines = own
        var read = Set<Int>()
        var pending = Array(own.keys)
        while let number = pending.popLast() {
            guard read.insert(number).inserted, let line = lines[number] else { continue }
            for name in followedNames(in: line) {
                guard let range = declarations.lines(of: "var " + name) ?? declarations.lines(of: "func " + name)
                    ?? declarations.lines(of: "let " + name) else { continue }
                for member in range where lines[member] == nil {
                    lines[member] = text.lineText(member + 1)
                    pending.append(member)
                }
            }
        }
        return lines
    }

    /// The names of a line that rule 5 follows.
    private static func followedNames(in line: String) -> [String] {
        let whole = NSRange(location: 0, length: line.utf16.count)
        return bareName.matches(in: line, range: whole).map { LookStructure.substring(line, $0.range) }
            + memberName.matches(in: line, range: whole).map { LookStructure.substring(line, $0.range(at: 1)) }
    }

    /// The view statements at the top level of a label closure: its text between its braces, cut at each line end and
    /// each `;` outside every bracket and brace, without the parts that are no view. An `if` with its `else` is one.
    private static func topViews(_ own: [Int: String]) -> [String] {
        let whole = own.keys.sorted().compactMap { own[$0] }.joined(separator: "\n")
        guard let open = whole.firstIndex(of: "{"), let close = whole.lastIndex(of: "}"), open < close else {
            return []
        }
        var depth = 0
        var parts: [String] = []
        var current = ""
        for character in whole[whole.index(after: open)..<close] {
            if "({[".contains(character) { depth += 1 } else if ")}]".contains(character) { depth -= 1 }
            if depth == 0 && (character == "\n" || character == ";") {
                parts.append(current)
                current = ""
            } else {
                current.append(character == "\n" ? " " : character)
            }
        }
        parts.append(current)
        return parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { part in
            let range = NSRange(location: 0, length: part.utf16.count)
            return !part.isEmpty && !part.hasPrefix(".") && !part.hasPrefix("}")
                && noView.firstMatch(in: part, range: range) == nil
                && endsWithIn.firstMatch(in: part, range: range) == nil
        }
    }

    /// The name a label is, when it starts with a name or a chain of names (`content`, `self.row`, `Parts.title`,
    /// `item.rowLabel`, `title.foregroundStyle(…)`): the last name of the chain that the file declares, or the last
    /// name of the chain when it declares none. Nil when the label starts with a type, a keyword or a dot.
    private static func labelName(_ label: String, _ declarations: Declarations) -> String? {
        let text = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let found = match(chainAtStart, in: text, at: 0) else { return nil }
        let names = LookStructure.substring(text, found.range).split(separator: ".").map(String.init)
            .filter { !["self", "Self", "init"].contains($0) }
        guard let first = names.first, !noName.contains(first) else { return nil }
        return names.last { declarations.declares($0) } ?? names.last
    }

    // MARK: The folder

    /// The components of the folder that take a label, read from the sources of the folder.
    static func labelTakers(inFolder sources: [(path: String, code: SwiftCode)]) -> [String: Set<String>] {
        labelTakers(inFolder: sources.map { NumberedText($0.code.skeleton.joined(separator: "\n")) })
    }

    /// The open slots of the folder: its types that take any content under another name than `label:`.
    static func openSlots(inFolder sources: [(path: String, code: SwiftCode)]) -> Set<String> {
        openSlots(inFolder: sources.map { NumberedText($0.code.skeleton.joined(separator: "\n")) })
    }

    private static let takesALabel = try! NSRegularExpression(pattern: #"\blabel:\s*(?:@escaping\s+)?\("#)
    private static let takesContent = try! NSRegularExpression(pattern: #"@ViewBuilder\s+(?:_\s+)?(?!label\b)\w+\s*:"#)

    /// Rule 3: a type of the folder is a label taker when one of its initialisers has a parameter `label:` that is a
    /// closure; its argument labels are those of that initialiser's other parameters, out of `action:` and `isOn:`.
    static func labelTakers(inFolder skeletons: [NumberedText]) -> [String: Set<String>] {
        var takers: [String: Set<String>] = [:]
        for (type, parameters) in initialisers(inFolder: skeletons)
        where LookStructure.first(takesALabel, in: parameters) != nil {
            let labels = ["action:", "isOn:"].filter { NumberedText.contains(parameters, #"\b"# + $0) }
            takers[type, default: []].formUnion(labels)
        }
        return takers
    }

    /// A type of the folder with an initialiser that takes a `@ViewBuilder` closure under another name than `label:`.
    static func openSlots(inFolder skeletons: [NumberedText]) -> Set<String> {
        let slots = initialisers(inFolder: skeletons).filter {
            LookStructure.first(takesContent, in: $0.parameters) != nil
        }
        return Set(slots.map(\.type))
    }

    private static let typeDeclaration = try! NSRegularExpression(pattern: #"\b(?:struct|class|enum)\s+(\w+)"#)
    private static let initialiser = try! NSRegularExpression(pattern: #"\binit\s*\("#)

    /// Each initialiser in the body of a type of the folder, with the type and the text of its parameters.
    private static func initialisers(inFolder skeletons: [NumberedText]) -> [(type: String, parameters: String)] {
        var found: [(type: String, parameters: String)] = []
        for text in skeletons {
            for type in text.matches(typeDeclaration) {
                let brace = text.offset(of: 123, from: NSMaxRange(type.range))
                guard brace < text.units.count else { continue }
                let end = closing(text, brace) ?? text.units.count
                let body = text.slice(brace, end)
                for call in LookStructure.matchesOf(initialiser, in: body) {
                    found.append((text.group(type, 1), text.arguments(after: brace + NSMaxRange(call.range))))
                }
            }
        }
        return found
    }

    /// The control of the closed list that a file of the folder holds, or nil. A line that starts with `import`, or
    /// with `extension` and a name of the list, is not read: an extension gives the system's control a new
    /// initialiser and builds none.
    static func heldControl(in text: NumberedText) -> String? {
        for found in text.matches(control) {
            let line = text.lineText(text.line(at: found.range.location))
            if LookStructure.first(importLine, in: line) != nil
                || LookStructure.first(extensionOfAControl, in: line) != nil {
                continue
            }
            return text.group(found, 1)
        }
        return nil
    }

    // MARK: The places where the system draws a control

    /// The calls whose first trailing closure is a place
    static let placeWords = [
        "toolbar", "ToolbarItem", "ToolbarItemGroup", "toolbarTitleMenu", "swipeActions", "contextMenu", "Menu",
        "alert", "confirmationDialog", "accessibilityActions", "commands", "CommandMenu", "CommandGroup",
        "accessibilityRepresentation", "searchSuggestions",
    ]
    /// The types among the places: a word after a dot is not read as one of them
    private static let typePlaces: Set<String> = ["Menu", "CommandMenu", "CommandGroup"]
    /// The places that always take an argument list: each is a place only when `(` follows its name (after spaces),
    /// and its argument `actions:` is a place too
    private static let actionsArgument: Set<String> = ["alert", "confirmationDialog"]
    /// The presentations, which open a page again
    private static let pageWords = ["sheet", "popover", "fullScreenCover", "inspector", "navigationDestination"]
    private static let place = try! NSRegularExpression(
        pattern: #"(?<![\w])("# + placeWords.joined(separator: "|") + #")\b"#
    )
    private static let page = try! NSRegularExpression(pattern: #"\.("# + pageWords.joined(separator: "|") + #")\b"#)
    private static let declaredPlace = try! NSRegularExpression(
        pattern: #"\b(?:func|var|let|struct|class|enum|actor|typealias)\s+("#
            + placeWords.joined(separator: "|") + #")\b"#
    )
    private static let notACall = try! NSRegularExpression(pattern: #"\b(let|var|func|in|case)\s+\z"#)
    /// A statement of a condition: `if`, `else if`, `switch`, `guard`, `while` or `for`
    private static let condition = try! NSRegularExpression(pattern: #"\A\s*(switch|if|else\s+if|guard|while|for)\b"#)
    private static let actionsClosure = try! NSRegularExpression(pattern: #"\bactions\s*:\s*\{"#)
    private static let contentClosure = try! NSRegularExpression(pattern: #"\bcontent\s*:\s*\{"#)

    /// The brace blocks of a skeleton that are places, from their opening brace to their closing one.
    static func places(in text: NumberedText) -> [ClosedRange<Int>] {
        var blocks: [ClosedRange<Int>] = []
        for found in text.matches(place) {
            let name = text.group(found, 1)
            let start = found.range.location
            if typePlaces.contains(name), start > 0, text.units[start - 1] == 46 { continue }
            if actionsArgument.contains(name) {
                var after = NSMaxRange(found.range)
                while after < text.units.count, text.units[after] == 32 || text.units[after] == 9 { after += 1 }
                if after >= text.units.count || text.units[after] != 40 { continue }
            }
            let before = statementBefore(text, start)
            let whole = NSRange(location: 0, length: before.utf16.count)
            if notACall.firstMatch(in: before, range: whole) != nil
                || condition.firstMatch(in: before, range: whole) != nil {
                continue
            }
            let argument = actionsArgument.contains(name) ? actionsClosure : nil
            blocks += closures(in: text, after: NSMaxRange(found.range), argument: argument)
        }
        return blocks
    }

    /// The brace blocks that a presentation opens: its trailing closure, and the closure of its argument `content:`.
    static func pages(in text: NumberedText) -> [ClosedRange<Int>] {
        text.matches(page).flatMap { closures(in: text, after: NSMaxRange($0.range), argument: contentClosure) }
    }

    /// The closure of `argument` inside the brackets that start at `start` (after spaces), and the trailing closure
    /// after them or straight after `start`. A brace that nothing closes runs to the end of the text.
    private static func closures(in text: NumberedText, after start: Int,
                                 argument: NSRegularExpression?) -> [ClosedRange<Int>] {
        let units = text.units
        var blocks: [ClosedRange<Int>] = []
        var index = start
        while index < units.count, units[index] == 32 || units[index] == 9 { index += 1 }
        if index < units.count, units[index] == 40 {
            let end = closing(text, index) ?? units.count - 1
            if let argument, let found = LookStructure.first(argument, in: text.slice(index, end)) {
                let open = index + NSMaxRange(found.range) - 1
                blocks.append(open...(closing(text, open) ?? units.count - 1))
            }
            index = end + 1
        }
        while index < units.count, [32, 9, 10].contains(units[index]) { index += 1 }
        if index < units.count, units[index] == 123 { blocks.append(index...(closing(text, index) ?? units.count - 1)) }
        return blocks
    }

    /// The text of the line of `location` before it, from the last brace, opening or closing, or semicolon: after
    /// `if a { Text("x") } else if route == .toolbar {` the statement of `toolbar` starts with `else if`.
    private static func statementBefore(_ text: NumberedText, _ location: Int) -> String {
        let line = Array(text.units[text.lineStart(location)..<location])
        let cut = line.lastIndex { $0 == 123 || $0 == 125 || $0 == 59 }.map { $0 + 1 } ?? 0
        return String(decoding: line[cut...], as: UTF16.self)
    }

    /// A property, a function or a type of a file that has a body
    struct Member: Sendable {
        let kind: String
        let name: String
        let isPrivate: Bool
        /// The offsets of the brace that opens its body and of the one that closes it
        let body: ClosedRange<Int>
        /// The offset of its name in its declaration
        let nameStart: Int
    }

    private static let memberDeclaration = NumberedText.lines(
        #"^[ \t]*((?:@\w+(?:\([^)\n]*\))?\s+)*)"#
            + #"((?:(?:private|fileprivate|internal|package|public|static|final|nonisolated|mutating|override)\s+)*)"#
            + #"(var|func|struct|class|enum|actor|extension)\s+(\w+)"#
    )
    private static let hidden = try! NSRegularExpression(pattern: #"\b(private|fileprivate)\b"#)

    /// The properties and the functions with a body (a brace on the line of the name, outside brackets), and the types
    /// and extensions, of a skeleton. A property with `=` before its brace is stored, and has no body.
    static func members(in text: NumberedText) -> [Member] {
        let units = text.units
        var members: [Member] = []
        for found in text.matches(memberDeclaration) {
            let kind = text.group(found, 3)
            var index = NSMaxRange(found.range)
            var depth = 0
            var open: Int?
            scan: while index < units.count {
                switch units[index] {
                case 40, 91: depth += 1
                case 41, 93: depth -= 1
                case 123 where depth == 0: open = index; break scan
                case 10 where depth == 0 && (kind == "var" || kind == "func"): break scan
                case 125 where depth == 0: break scan
                default: break
                }
                index += 1
            }
            guard let open else { continue }
            if kind == "var" && text.slice(NSMaxRange(found.range), open).contains("=") { continue }
            members.append(Member(kind: kind, name: text.group(found, 4),
                                  isPrivate: LookStructure.first(hidden, in: text.group(found, 2)) != nil,
                                  body: open...(closing(text, open) ?? units.count - 1),
                                  nameStart: found.range(at: 4).location))
        }
        return members
    }

    /// The members of a file that only places use: private properties, functions and types, each with at least one
    /// use, every use standing in a place or in the body of such a member (the smallest such set).
    static func placeMembers(in text: NumberedText) -> [Member] {
        let map = PlaceMap(text)
        return map.placeMembers.sorted().map { map.members[$0] }
    }

    /// Whether the offset stands where the system draws a control: going outwards, the first thing met is a place or
    /// the body of a place member, before any presentation.
    static func standsInAPlace(_ offset: Int, in text: NumberedText) -> Bool {
        PlaceMap(text).standsInAPlace(offset)
    }

    /// A hit of the family `systemControl`: a control of the closed list that stands in no place, or a declaration
    /// named like a place.
    struct SystemControlHit: Sendable, Equatable {
        /// The line, counted from 1
        let line: Int
        /// The control, or the name of the declaration
        let name: String
        let isDeclaration: Bool
    }

    /// The hits of the family `systemControl` in a skeleton, in the order they are found: the controls first, then the
    /// declarations. A line that starts with `import` is not read.
    static func systemControlHits(in text: NumberedText) -> [SystemControlHit] {
        let map = PlaceMap(text)
        var hits: [SystemControlHit] = []
        for found in text.matches(control) {
            let start = text.lineStart(found.range.location)
            if LookStructure.first(importLine, in: text.slice(start, found.range.location + 1)) != nil { continue }
            if !map.standsInAPlace(found.range.location) {
                hits.append(SystemControlHit(line: text.line(at: found.range.location), name: text.group(found, 1),
                                             isDeclaration: false))
            }
        }
        for found in text.matches(declaredPlace) {
            hits.append(SystemControlHit(line: text.line(at: found.range.location), name: text.group(found, 1),
                                         isDeclaration: true))
        }
        return hits
    }

    // MARK: A frame on a control

    private static let smallestSize = try! NSRegularExpression(pattern: #"\bmin(?:Height|Width)\s*:"#)
    private static let conditionLine = try! NSRegularExpression(pattern: #"\A#(?:if|elseif|else|endif)\b"#)
    private static let modifier = try! NSRegularExpression(pattern: #"\.(\w+)"#)
    private static let argumentLabel = try! NSRegularExpression(pattern: #"\w+\s*:\s*"#)

    /// Pattern 2 of the family `tapTarget`: the lines, from 1, of a frame with a smallest height or width, whatever its
    /// value, in the chain of modifiers that follows a control of the closed list or a component of `components` (the
    /// call, its trailing closures, then each `.name(…)`). A line of a compiler condition inside the chain is stepped
    /// over.
    static func framesOnControls(in text: NumberedText, components: Set<String>) -> Set<Int> {
        let names = (closedList + components.sorted()).map(NumberedText.escaped).joined(separator: "|")
        let written = try! NSRegularExpression(pattern: module + "(" + names + #")\b"#)
        var lines: Set<Int> = []
        for found in text.matches(written) {
            var index = call(in: text, from: NSMaxRange(found.range))
            while true {
                let start = blank(text, index)
                guard let name = match(modifier, in: text.text, at: start) else { break }
                let arguments = NSMaxRange(name.range)
                index = call(in: text, from: arguments)
                if text.group(name, 1) == "frame",
                   LookStructure.first(smallestSize, in: text.slice(arguments, index)) != nil {
                    lines.insert(text.line(at: start))
                }
            }
        }
        return lines
    }

    /// The offset after spaces, line ends and the lines of a compiler condition that start at `start`.
    private static func blank(_ text: NumberedText, _ start: Int) -> Int {
        let units = text.units
        var index = start
        while true {
            while index < units.count, [32, 9, 10, 13].contains(units[index]) { index += 1 }
            guard index < units.count, units[index] == 35,
                  match(conditionLine, in: text.text, at: index) != nil,
                  text.slice(text.lineStart(index), index).allSatisfy(\.isWhitespace) else { return index }
            index = text.offset(of: 10, from: index)
        }
    }

    /// The offset past the generic clause, `.init`, the argument list and the trailing closures that follow `start`.
    private static func call(in text: NumberedText, from start: Int) -> Int {
        let units = text.units
        var index = blank(text, start)
        if index < units.count, units[index] == 60 {
            index = blank(text, (closingAngle(units, index) ?? units.count - 1) + 1)
        }
        if starts(units, ".init", at: index) { index = blank(text, index + 5) }
        if index < units.count, units[index] == 40 { index = (closing(text, index) ?? units.count - 1) + 1 }
        while true {
            var next = blank(text, index)
            if let label = match(argumentLabel, in: text.text, at: next),
               NSMaxRange(label.range) < units.count, units[NSMaxRange(label.range)] == 123 {
                next = NSMaxRange(label.range)
            }
            guard next < units.count, units[next] == 123 else { return index }
            index = (closing(text, next) ?? units.count - 1) + 1
        }
    }

    // MARK: Helpers

    /// The offset of the bracket, the brace or the square bracket that closes the one at `open`, read by
    /// `SwiftCode.matching(_:in:)`.
    static func closing(_ text: NumberedText, _ open: Int) -> Int? {
        SwiftCode.matching(text.index(open), in: text.text)?.utf16Offset(in: text.text)
    }

    /// The offset of the `>` that closes the `<` at `open`.
    private static func closingAngle(_ units: [UInt16], _ open: Int) -> Int? {
        var depth = 0
        for offset in open..<units.count {
            if units[offset] == 60 { depth += 1 }
            if units[offset] == 62 { depth -= 1 }
            if depth == 0 { return offset }
        }
        return nil
    }

    /// The match of `pattern` that starts at the UTF-16 offset `start` of `text`, or nil.
    private static func match(_ pattern: NSRegularExpression, in text: String, at start: Int) -> NSTextCheckingResult? {
        let length = text.utf16.count
        guard start <= length else { return nil }
        let rest = NSRange(location: start, length: length - start)
        return pattern.firstMatch(in: text, options: [.anchored], range: rest)
    }

    private static func skip(_ units: [UInt16], _ start: Int) -> Int {
        var index = start
        while index < units.count, [32, 10, 9, 13].contains(units[index]) { index += 1 }
        return index
    }

    private static func starts(_ units: [UInt16], _ word: String, at index: Int) -> Bool {
        let word = Array(word.utf16)
        return index + word.count <= units.count && Array(units[index..<(index + word.count)]) == word
    }
}

// MARK: - The declarations of one file

/// The first `var <name>`, `func <name>` and `let <name>` of a skeleton, each where it starts its line, after its
/// attributes and modifiers (rule 5): the lines it takes, from its line to the brace that closes the first brace on
/// that line, and whether that line gives it a body or a value.
private struct Declarations {
    private var found: [String: (lines: ClosedRange<Int>, valued: Bool)] = [:]

    init(_ text: NumberedText) {
        for match in text.matches(ControlLabels.declaration) {
            let key = text.group(match, 1) + " " + text.group(match, 2)
            guard found[key] == nil else { continue }
            let end = NSMaxRange(match.range)
            let lineEnd = text.offset(of: 10, from: end)
            let first = text.line(at: match.range.location) - 1
            let brace = text.units[end..<lineEnd].firstIndex(of: 123)
            let equals = text.units[end..<lineEnd].contains(61)
            var lines = first...first
            if let brace, let close = ControlLabels.closing(text, brace) { lines = first...(text.line(at: close) - 1) }
            found[key] = (lines, brace != nil || equals)
        }
    }

    /// The lines, counted from 0, of the declaration that starts with `header` (`var row`).
    func lines(of header: String) -> ClosedRange<Int>? {
        found[header]?.lines
    }

    func declares(_ name: String) -> Bool {
        found["func " + name] != nil || found["var " + name] != nil || found["let " + name] != nil
    }

    /// A name can be read when the file declares it as a function, or as a property or a constant with a brace or an
    /// equals sign on the line of its name.
    func readable(_ name: String) -> Bool {
        if found["func " + name] != nil { return true }
        return (found["var " + name] ?? found["let " + name])?.valued ?? false
    }
}

// MARK: - The places of one file

/// The places, the pages and the members of one skeleton, read once, with its place members.
private struct PlaceMap {
    let text: NumberedText
    let places: [ClosedRange<Int>]
    let pages: [ClosedRange<Int>]
    let members: [ControlLabels.Member]
    private(set) var placeMembers: Set<Int> = []

    init(_ text: NumberedText) {
        self.text = text
        places = ControlLabels.places(in: text)
        pages = ControlLabels.pages(in: text)
        members = ControlLabels.members(in: text)
        var changed = true
        while changed {
            changed = false
            for (index, member) in members.enumerated()
            where !placeMembers.contains(index) && member.isPrivate && member.kind != "extension" {
                let uses = uses(of: member)
                if !uses.isEmpty && uses.allSatisfy(standsInAPlace) {
                    placeMembers.insert(index)
                    changed = true
                }
            }
        }
    }

    /// Every mention of the name with no dot before it (or after `self.` or `Self.`, for a property or a function), but
    /// for its declaration and an argument label.
    private func uses(of member: ControlLabels.Member) -> [Int] {
        let function = member.kind == "var" || member.kind == "func"
        let name = NumberedText.escaped(member.name)
        let owner = function ? #"(?:self\.|Self\.)?"# : ""
        let pattern = try! NSRegularExpression(pattern: #"(?<![\w.])"# + owner + name + #"\b"#)
        let units = text.units
        return text.matches(pattern).compactMap { found in
            let start = found.range.location
            if member.nameStart - 8 <= start && start <= member.nameStart { return nil }
            if function {
                var after = NSMaxRange(found.range)
                while after < units.count, [32, 9, 10, 13].contains(units[after]) { after += 1 }
                var before = start - 1
                while before >= 0, [32, 9, 10, 13].contains(units[before]) { before -= 1 }
                if after < units.count, units[after] == 58, before >= 0, units[before] == 40 || units[before] == 44 {
                    return nil
                }
            }
            return start
        }
    }

    func standsInAPlace(_ offset: Int) -> Bool {
        enum Block { case place, page, member(Int) }
        var blocks: [(open: Int, order: Int, block: Block)] = []
        for range in places where range.lowerBound < offset && offset < range.upperBound {
            blocks.append((range.lowerBound, blocks.count, .place))
        }
        for range in pages where range.lowerBound < offset && offset < range.upperBound {
            blocks.append((range.lowerBound, blocks.count, .page))
        }
        for (index, member) in members.enumerated()
        where member.body.lowerBound < offset && offset < member.body.upperBound {
            blocks.append((member.body.lowerBound, blocks.count, .member(index)))
        }
        for found in blocks.sorted(by: { ($1.open, $0.order) < ($0.open, $1.order) }) {
            switch found.block {
            case .place: return true
            case .page: return false
            case .member(let index):
                let member = members[index]
                if member.kind == "var" || member.kind == "func" {
                    if member.isPrivate { return placeMembers.contains(index) }
                    continue
                }
                return placeMembers.contains(index)
            }
        }
        return false
    }
}
