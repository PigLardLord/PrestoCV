import Foundation

// MARK: - The rules of LookValuesTests that are no family

/// A component takes roles, no type outside the folder is a piece of the look, and every type role follows the text size.
enum LookStructure {
    /// A raw look value as a type: a component that takes one lets its caller choose the look.
    private static let lookType = try! NSRegularExpression(pattern: #"(?<![\w.])(?:Font\.Weight|Font\.Design|Color|Font|CGFloat|Double|Float|CGSize|CGPoint|EdgeInsets|Angle|UnitPoint|Alignment|TimeInterval|Duration|Animation|Material|AnyShapeStyle|some\s+ShapeStyle|any\s+ShapeStyle|some\s+Shape|any\s+Shape)\b"#)
    /// The system types an extension of which is read as a component
    private static let extended = ["View", "Text", "Image", "Label", "Button"]
    private static let viewType = try! NSRegularExpression(pattern: #"\b(struct|class|enum)\s+(\w+)\s*(<[^>{]*>)?\s*:\s*([^{]*)\{"#)
    private static let viewConformance = try! NSRegularExpression(pattern: #"\b(View|ViewModifier)\b"#)
    /// The word that opens the generic constraints of a declaration. It is never in backticks: `` `where` `` is a name
    private static let whereClause = try! NSRegularExpression(pattern: #"(?<!`)\bwhere\b(?!`)"#)
    private static let boundToShapeStyle = try! NSRegularExpression(pattern: #"(\w+)\s*:\s*ShapeStyle\b"#)
    private static let storedProperty = NumberedText.lines(#"^[ \t]*((?:@\w+(?:\([^)\n]*\))?\s+)*)((?:\w+(?:\(set\))?[ \t]+)*)(let|var)[ \t]+(\w+)\s*:\s*([^={\n]+)"#)
    private static let function = NumberedText.lines(#"^[ \t]*((?:@\w+(?:\([^)\n]*\))?\s+)*)((?:\w+(?:\(set\))?[ \t]+)*)(init\??|func[ \t]+\w+)[ \t]*(<[^>(]*>)?\("#)
    private static let hidden = try! NSRegularExpression(pattern: #"\b(private|fileprivate)\b"#)
    /// The names under which a component would take the name of a symbol as a string: it takes a `Symbol` role instead
    private static let symbolNames: Set<String> = [
        "symbol", "symbolName", "systemImage", "systemName", "icon", "iconName", "image", "imageName",
    ]
    private static let string = try! NSRegularExpression(pattern: #"\bString\b"#)

    /// A component that takes a raw look value: its line, its name and the type it takes.
    struct Problem: Equatable {
        let line: Int
        let name: String
        let type: String
    }

    /// The view types the folder declares: an extension of one of them is read as a component too.
    static func viewTypes(of sources: LookSources) -> [String] {
        sources.folderFiles.flatMap { viewTypes(in: $0.skeleton) }
    }

    /// The view types a skeleton declares: each `struct`, `class` or `enum` whose conformances, read up to `where` or
    /// its opening brace, name `View` or `ViewModifier`. The one reader of the view types of a file, for every rule
    /// that needs them.
    static func viewTypes(in text: NumberedText) -> [String] {
        types(in: text, conformingTo: viewConformance)
    }

    /// The types a skeleton declares whose conformances match `conformance`: the reader of `viewTypes(in:)`, for
    /// another protocol (a button style, for `ButtonPressTests`). The conformances are read up to the first `where`
    /// that is a whole word with no backtick beside it, or up to the opening brace when there is none
    /// (`ownConformances(_:)`): a generic constraint, such as `where T: ButtonStyle`, is no conformance of the type.
    static func types(in text: NumberedText, conformingTo conformance: NSRegularExpression) -> [String] {
        text.matches(viewType).compactMap { found -> String? in
            let conformances = ownConformances(substring(text.text, found.range(at: 4)))
            guard first(conformance, in: conformances) != nil else { return nil }
            return substring(text.text, found.range(at: 2))
        }
    }

    /// The conformances of a declaration, from the text between its colon and its opening brace: the text before
    /// `where`, or all of it when there is no `where`. A `where` in backticks is a name: it does not end them.
    private static func ownConformances(_ text: String) -> String {
        guard let found = first(whereClause, in: text) else { return text }
        return substring(text, NSRange(location: 0, length: found.range.location))
    }

    /// In a file of the folder: the stored properties that are not private, and the parameters of every initialiser and
    /// function that is not private, of each type that conforms to `View` or `ViewModifier`, each extension of `View`,
    /// `Text`, `Image`, `Label` or `Button`, and each extension of a view type of the folder, that are typed with a raw
    /// look value, or with a `String` under a name of `symbolNames`. The words before `let`, `var`, `init` and `func`
    /// are read on the line of the declaration only.
    static func componentProblems(in file: LookSources.File, viewTypes: [String]) -> [Problem] {
        let text = file.skeleton
        var scopes: [(name: String, open: Int, close: Int, generics: String)] = []
        for found in text.matches(viewType) {
            let conformances = substring(text.text, found.range(at: 4))
            guard first(viewConformance, in: ownConformances(conformances)) != nil else { continue }
            let open = NSMaxRange(found.range) - 1
            // The `where` clause stays here: it may bound a generic parameter to `ShapeStyle`
            let generics = (found.range(at: 3).location == NSNotFound ? "" : substring(text.text, found.range(at: 3))) + " " + conformances
            scopes.append((substring(text.text, found.range(at: 2)), open, text.blockEnd(from: open), generics))
        }
        let names = (extended + viewTypes).map(NumberedText.escaped).joined(separator: "|")
        let extensionPattern = try! NSRegularExpression(pattern: #"\bextension\s+("# + names + #")\b[^{]*\{"#)
        for found in text.matches(extensionPattern) {
            let open = NSMaxRange(found.range) - 1
            scopes.append(("extension " + substring(text.text, found.range(at: 1)), open, text.blockEnd(from: open), ""))
        }
        var problems: [Problem] = []
        for scope in scopes {
            let body = text.slice(scope.open, scope.close + 1)
            let own = NumberedText.depthOne(body)
            let bound = matchesOf(boundToShapeStyle, in: scope.generics).map { substring(scope.generics, $0.range(at: 1)) }
            for found in matchesOf(storedProperty, in: own) {
                let modifiers = substring(own, found.range(at: 2))
                if first(hidden, in: modifiers) != nil || modifiers.contains("static") { continue }
                let name = substring(own, found.range(at: 4))
                if let type = rawLook(in: substring(own, found.range(at: 5)), bound: bound, names: [name]) {
                    problems.append(Problem(line: text.line(at: scope.open + found.range(at: 4).location), name: "\(scope.name).\(name)", type: type))
                }
            }
            for found in matchesOf(function, in: own) {
                if first(hidden, in: substring(own, found.range(at: 2))) != nil { continue }
                let generic = found.range(at: 4).location == NSNotFound ? "" : substring(own, found.range(at: 4))
                let ownBound = matchesOf(boundToShapeStyle, in: generic).map { substring(generic, $0.range(at: 1)) }
                let declaration = NumberedText.slice(body, found.range(at: 3).location, body.utf16.count)
                let head = substring(own, found.range(at: 3)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
                for parameter in SwiftCode.parameters(of: declaration) {
                    let names = [parameter.label, parameter.name].compactMap { $0 }
                    guard let type = rawLook(in: parameter.type, bound: bound + ownBound, names: names) else {
                        continue
                    }
                    let label = parameter.label ?? "_"
                    problems.append(Problem(line: text.line(at: scope.open + found.range(at: 3).location), name: "\(scope.name).\(head)(\(label):)", type: type))
                }
            }
        }
        return problems
    }

    /// The raw look value a type names, or nil: a type of the list, a generic parameter bound to `ShapeStyle`, or a
    /// `String` taken under one of `symbolNames` (`names` holds the label and the name of a parameter, or the name of a
    /// property).
    private static func rawLook(in type: String, bound: [String], names: [String]) -> String? {
        if let found = first(lookType, in: type) {
            return substring(type, found.range).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        for name in bound where NumberedText.contains(type, #"\b"# + NumberedText.escaped(name) + #"\b"#) {
            return "\(name): ShapeStyle"
        }
        if first(string, in: type) != nil && !symbolNames.isDisjoint(with: names) {
            return "String"
        }
        return nil
    }

    /// A type that is a style, a shape or a layout, declared in a screen: its line, its name and the protocol.
    private static let lookProtocol = try! NSRegularExpression(pattern: #"\b(?:struct|class|enum|actor|extension|protocol)\s+([\w.]+)[^{\n]*:[^{\n]*\b(ButtonStyle|PrimitiveButtonStyle|LabelStyle|ToggleStyle|ProgressViewStyle|TextFieldStyle|GroupBoxStyle|MenuStyle|GaugeStyle|DatePickerStyle|DisclosureGroupStyle|FormStyle|LabeledContentStyle|ControlGroupStyle|NavigationSplitViewStyle|TableStyle|Shape|InsettableShape|Layout|ShapeStyle|Transition|GeometryEffect)\b"#)

    static func lookTypes(in file: LookSources.File) -> [(line: Int, type: String, protocol: String)] {
        file.skeleton.matches(lookProtocol).map { found in
            (file.skeleton.line(at: found.range.location), substring(file.skeleton.text, found.range(at: 1)), substring(file.skeleton.text, found.range(at: 2)))
        }
    }

    /// Two tones that show the same symbol: a case of `Tone`, the earlier case whose symbol it shows, the system name
    /// of that symbol, and the role of `Symbol` that each of the two names.
    struct SharedSymbol: Equatable, CustomStringConvertible {
        let tone: String
        let earlier: String
        let symbol: String
        let role: String
        let earlierRole: String

        var description: String { "\(earlier)/\(tone): \(symbol)" }
    }

    private static let toneSymbol = try! NSRegularExpression(pattern: #"\bvar\s+symbol\s*:\s*Symbol\s*\{"#)
    /// A case line of the one form: `case`, a closed list of `.name`, `:`, an optional `return`, the role as
    /// `Symbol.alert` or `.alert`, with any white space between the pieces. What follows the role is not part of it.
    private static let toneCase = try! NSRegularExpression(
        pattern: #"\bcase\s+(\.\w+(?:\s*,\s*\.\w+)*)\s*:\s*(?:return\s+)?(?:Symbol)?\.(\w+)"#
    )
    private static let caseName = try! NSRegularExpression(pattern: #"\.(\w+)"#)
    /// The first `switch` of a body and the brace that opens its block, with the words between them
    private static let toneSwitch = try! NSRegularExpression(pattern: #"\bswitch\b([^{]*)\{"#)

    /// The skeleton of `Tone.swift` from the brace of the first `var symbol: Symbol {` to its matching brace, with the
    /// offset of that brace in the skeleton. Nil when the file has no such property.
    private static func toneBody(in file: LookSources.File) -> (body: String, offset: Int)? {
        let text = file.skeleton
        guard let start = text.matches(toneSymbol).first else { return nil }
        let open = NSMaxRange(start.range) - 1
        return (body: text.slice(open, text.blockEnd(from: open) + 1), offset: open)
    }

    /// The case names of the `switch` of `var symbol: Symbol` in `Tone.swift`, each with the symbol it shows, in the
    /// order of the file, read on the case lines of the one form (`toneCase`). A line may name several cases
    /// (`case .problem, .caution: Symbol.alert`), and each name of the list counts; the symbol is read as
    /// `Symbol.alert` or `.alert`, with or without `return`. Empty when the file has no such `switch`, or when none of
    /// its case lines reads so.
    static func toneSymbols(in file: LookSources.File) -> [(tone: String, symbol: String)] {
        guard let body = toneBody(in: file)?.body else { return [] }
        var read: [(tone: String, symbol: String)] = []
        for found in matchesOf(toneCase, in: body) {
            let symbol = substring(body, found.range(at: 2))
            let list = substring(body, found.range(at: 1))
            for name in matchesOf(caseName, in: list).map({ substring(list, $0.range(at: 1)) }) {
                read.append((tone: name, symbol: symbol))
            }
        }
        return read
    }

    /// The lines, from 1, of the `switch` of `var symbol: Symbol` in `Tone.swift` that hold something the check does
    /// not read, in the order of the file. The body must be `{ switch self { <case lines> } }` and nothing else: every
    /// case line of the one form (`toneCase`) is taken out of it, and the frame: the two braces of the body, the brace
    /// that opens the block of its first `switch` and the brace that closes it, and the words `switch self` before
    /// that block (a `switch` on another subject leaves its words). A line that still holds something other than white
    /// space is a line the check does not read. Empty when the file has no such property.
    static func unreadToneLines(in file: LookSources.File) -> [Int] {
        guard let (body, offset) = toneBody(in: file), !body.isEmpty else { return [] }
        var left = Array(body.utf16)
        func blank(_ start: Int, _ end: Int) {
            for index in max(0, start)..<min(end, left.count) where left[index] != 10 { left[index] = 32 }
        }
        blank(0, 1)
        blank(left.count - 1, left.count)
        if let header = first(toneSwitch, in: body) {
            let brace = NSMaxRange(header.range) - 1
            let subject = substring(body, header.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            blank(subject == "self" ? header.range.location : brace, brace + 1)
            let close = NumberedText(body).blockEnd(from: brace)
            blank(close, close + 1)
        }
        for found in matchesOf(toneCase, in: body) {
            blank(found.range.location, NSMaxRange(found.range))
        }
        var lines: Set<Int> = []
        for (index, unit) in left.enumerated() where !(Unicode.Scalar(unit)?.properties.isWhitespace ?? false) {
            lines.insert(file.skeleton.line(at: offset + index))
        }
        return lines.sorted()
    }

    /// The case lines of the `switch` of `var symbol: Symbol` in `Tone.swift` whose role is not a key of
    /// `systemNames`, as `systemNames(inSymbols:)` reads `Symbols.swift`: the line of the word `case` (from 1) and the
    /// role, in the order of the file, read with the pattern of the one form (`toneCase`). Every case line when
    /// `systemNames` is empty.
    static func unnamedToneRoles(in file: LookSources.File,
                                 systemNames: [String: String]) -> [(line: Int, role: String)] {
        guard let (body, offset) = toneBody(in: file) else { return [] }
        return matchesOf(toneCase, in: body).compactMap { found in
            let role = substring(body, found.range(at: 2))
            guard systemNames[role] == nil else { return nil }
            return (line: file.skeleton.line(at: offset + found.range.location), role: role)
        }
    }

    /// The cases of the `switch` of `var symbol: Symbol` in `Tone.swift` whose symbol an earlier case shows, as
    /// `toneSymbols(in:)` reads them. Two roles may give one system name (`done` and `selectedBadge`), so each role is
    /// compared by its system name in `systemNames`, as `systemNames(inSymbols:)` reads `Symbols.swift`. Nil when a
    /// role has no system name there: no role is compared by its own name, and the check fails on such a role first
    /// (`unnamedToneRoles(in:systemNames:)`), so a caller cannot take a switch with an unnamed role for a whole one.
    static func sharedSymbols(inTones file: LookSources.File, systemNames: [String: String]) -> [SharedSymbol]? {
        var first: [String: (tone: String, role: String)] = [:]
        var shared: [SharedSymbol] = []
        for (name, role) in toneSymbols(in: file) {
            guard let symbol = systemNames[role] else { return nil }
            if let earlier = first[symbol] {
                shared.append(SharedSymbol(tone: name, earlier: earlier.tone, symbol: symbol, role: role,
                                           earlierRole: earlier.role))
            } else {
                first[symbol] = (tone: name, role: role)
            }
        }
        return shared
    }

    private static let symbolCase = try! NSRegularExpression(
        pattern: #"case\s+((?:\.\w+\s*,\s*)*\.\w+)\s*:\s*(?:return\s+)?"([^"]+)""#
    )

    /// The system name of each role of `Symbol`, as `Symbols.swift` writes it: `case .<role>: "<name>"`, or several
    /// roles before one name. The file is read without its comments. Empty when there is no file.
    static func systemNames(inSymbols file: LookSources.File?) -> [String: String] {
        let code = file?.code ?? ""
        var names: [String: String] = [:]
        for found in matchesOf(symbolCase, in: code) {
            let cases = substring(code, found.range(at: 1))
            for name in cases.split(separator: ",") {
                let role = name.trimmingCharacters(in: CharacterSet(charactersIn: ". \t"))
                names[role] = substring(code, found.range(at: 2))
            }
        }
        return names
    }

    /// The lines of `Typography.swift` with a font of a fixed size: `.system(size:`, `fixedSize:`, or a `size:` with no
    /// `relativeTo:` in the same call.
    static func fixedSizeFonts(in file: LookSources.File) -> [Int] {
        let text = file.skeleton
        var lines: Set<Int> = text.lines(matching: try! NSRegularExpression(pattern: #"\.system\(\s*size:|\bfixedSize\s*:"#))
        for found in text.matches(try! NSRegularExpression(pattern: #"\bsize\s*:"#)) {
            let before = text.units[..<found.range.location]
            let call = before.lastIndex(of: 40).map { text.arguments(after: $0 + 1) } ?? ""
            if !call.contains("relativeTo:") { lines.insert(text.line(at: found.range.location)) }
        }
        return lines.sorted()
    }

    /// The lines of `Typography.swift` that build a font from a platform font: `Font(`, `UIFont`, `NSFont`, `CTFont`. A
    /// role names a text style.
    static func platformFonts(in file: LookSources.File) -> [Int] {
        file.skeleton.lines(matching: try! NSRegularExpression(pattern: #"\bFont\(|\b(UIFont|NSFont|CTFont)\b"#)).sorted()
    }

    // MARK: Reading

    static func substring(_ text: String, _ range: NSRange) -> String {
        (text as NSString).substring(with: range)
    }

    static func matchesOf(_ pattern: NSRegularExpression, in text: String) -> [NSTextCheckingResult] {
        pattern.matches(in: text, range: NSRange(location: 0, length: text.utf16.count))
    }

    static func first(_ pattern: NSRegularExpression, in text: String) -> NSTextCheckingResult? {
        pattern.firstMatch(in: text, range: NSRange(location: 0, length: text.utf16.count))
    }
}

extension NumberedText {
    /// The text between two UTF-16 offsets of `text`.
    static func slice(_ text: String, _ start: Int, _ end: Int) -> String {
        let units = Array(text.utf16)
        let low = max(0, min(start, units.count))
        let high = max(low, min(end, units.count))
        return String(decoding: units[low..<high], as: UTF16.self)
    }
}
