import Foundation

// MARK: - The names the folder declares

/// A name that `PrestoCVNext/DesignSystem` declares: a type, a case of one of its enums, a static of an extension (a type
/// role, a colour role, another static), a token of `Tokens.swift`, or a modifier of `View` or `Text`.
struct FolderName: Sendable {
    enum Kind: String, Sendable {
        case type, fontRole, colourRole, token, staticMember, modifier, enumCase
    }

    let name: String
    let kind: Kind
    let path: String
    let line: Int
    /// The skeleton of the declaration: a type with its body, a static or a modifier with its own; empty for a case
    let body: String
    /// The enum of a case or a token, or the extended type of a static or a modifier
    var owner = ""
    /// The case, the token or the function, without its owner
    var member = ""
    /// The UTF-16 offsets of a type's declaration, from its first word to its closing brace, in its file's skeleton
    var start = 0
    var end = 0
    var isPrivate = false
}

/// The names the folder declares, and the ones a screen or a live declaration of the folder uses (FirstUserTests, ADR 0044, point 6).
/// Each name is matched in its typed position, never by the dot and the name alone.
struct FolderNames {
    let sources: LookSources
    let names: [FolderName]
    /// The extensions in the folder of the folder's own types: each is live with its type
    let extensions: [(type: String, body: String)]

    private static let typeDeclaration = NumberedText.lines(#"^([ \t]*)((?:(?:private|fileprivate|public|final|indirect)\s+)*)(struct|enum|class|protocol)\s+(\w+)"#)
    private static let caseLine = NumberedText.lines(#"^[ \t]*(?:indirect\s+)?case[ \t]+([^\n]+)$"#)
    private static let tokenLine = NumberedText.lines(#"^[ \t]*static\s+(let|var|func)\s+(\w+)"#)
    private static let extensionLine = NumberedText.lines(#"^extension\s+([\w.]+)([^{]*)\{"#)
    private static let staticLine = NumberedText.lines(#"^[ \t]*((?:\w+\s+)*)static\s+(?:let|var)\s+(\w+)"#)
    private static let functionLine = NumberedText.lines(#"^[ \t]*((?:@\w+\s+)*(?:\w+\s+)*)func\s+(\w+)"#)
    private static let hidden = try! NSRegularExpression(pattern: #"\b(private|fileprivate)\b"#)

    init(_ sources: LookSources) {
        self.sources = sources
        var names: [FolderName] = []
        for file in sources.folderFiles {
            let text = file.skeleton
            for found in text.matches(Self.typeDeclaration) {
                let isPrivate = LookStructure.first(Self.hidden, in: text.group(found, 2)) != nil
                let name = text.group(found, 4)
                let brace = text.offset(of: 123, from: NSMaxRange(found.range))
                let end = text.blockEnd(from: brace)
                names.append(FolderName(name: name, kind: .type, path: file.path, line: text.line(at: found.range.location),
                                        body: text.slice(found.range.location, end + 1), start: found.range.location, end: end,
                                        isPrivate: isPrivate))
                guard !isPrivate, text.group(found, 3) == "enum" else { continue }
                let own = NumberedText(NumberedText.depthOne(text.slice(brace, end + 1)))
                for line in own.matches(Self.caseLine) {
                    for part in SwiftCode.split(own.group(line, 1)) {
                        let member = String(part.drop { $0.isWhitespace }.prefix { $0.isLetter || $0.isNumber || $0 == "_" })
                        guard !member.isEmpty else { continue }
                        names.append(FolderName(name: "\(name).\(member)", kind: .enumCase, path: file.path,
                                                line: text.line(at: brace + line.range.location), body: "", owner: name, member: member))
                    }
                }
                guard file.path.hasSuffix("/Tokens.swift") else { continue }
                for token in own.matches(Self.tokenLine) {
                    let start = brace + token.range.location
                    let member = own.group(token, 2)
                    names.append(FolderName(name: "\(name).\(member)", kind: .token, path: file.path, line: text.line(at: start),
                                            body: Self.declaration(in: text, from: start, function: own.group(token, 1) == "func"),
                                            owner: name, member: member))
                }
            }
            for found in text.matches(Self.extensionLine) {
                let extended = text.group(found, 1)
                let open = NSMaxRange(found.range) - 1
                let own = NumberedText(NumberedText.depthOne(text.slice(open, text.blockEnd(from: open) + 1)))
                for member in own.matches(Self.staticLine) where LookStructure.first(Self.hidden, in: own.group(member, 1)) == nil {
                    let start = open + member.range.location
                    let kind: FolderName.Kind = extended == "Font" ? .fontRole
                        : ["Color", "ShapeStyle"].contains(extended) ? .colourRole : .staticMember
                    names.append(FolderName(name: own.group(member, 2), kind: kind, path: file.path, line: text.line(at: start),
                                            body: Self.declaration(in: text, from: start, function: false), owner: extended))
                }
                guard extended == "View" || extended == "Text" else { continue }
                for function in own.matches(Self.functionLine) where LookStructure.first(Self.hidden, in: own.group(function, 1)) == nil {
                    let start = open + function.range.location
                    let member = own.group(function, 2)
                    names.append(FolderName(name: "\(member)()", kind: .modifier, path: file.path, line: text.line(at: start),
                                            body: Self.declaration(in: text, from: start, function: true), owner: extended,
                                            member: member))
                }
            }
        }
        let types = Set(names.filter { $0.kind == .type }.map(\.name))
        var extensions: [(type: String, body: String)] = []
        for file in sources.folderFiles {
            let text = file.skeleton
            for found in text.matches(Self.extensionLine) {
                let extended = String(text.group(found, 1).split(separator: ".").last ?? "")
                guard types.contains(extended) else { continue }
                extensions.append((extended, text.slice(found.range.location, text.blockEnd(from: NSMaxRange(found.range) - 1) + 1)))
            }
        }
        self.names = names
        self.extensions = extensions
    }

    /// The text of a member's declaration from `start`: its line, or its block when it is a function or its line opens one.
    private static func declaration(in text: NumberedText, from start: Int, function: Bool) -> String {
        let line = text.slice(start, text.offset(of: 10, from: start))
        guard function || line.trimmingCharacters(in: .whitespaces).hasSuffix("{") else { return line }
        return text.slice(start, text.blockEnd(from: text.offset(of: 123, from: start)) + 1)
    }

    /// The text of a screen that may hold a user: the lines outside `#if DEBUG`, the blocks of previews blanked.
    static func userText(of file: LookSources.File) -> NumberedText {
        let lines = file.skeleton.text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        let kept = lines.enumerated().map { file.outsideDebug.contains($0.offset) ? String($0.element) : "" }.joined(separator: "\n")
        var units = Array(kept.utf16)
        for block in SwiftCode.previewBlocks(in: kept) {
            let low = block.lowerBound.utf16Offset(in: kept)
            let high = block.upperBound.utf16Offset(in: kept)
            for offset in low..<high where units[offset] != 10 { units[offset] = 32 }
        }
        return NumberedText(String(decoding: units, as: UTF16.self))
    }

    // MARK: Live names

    /// The names that have a user, each with its user: "a screen", or the name of the live declaration that holds it. A
    /// screen holds a name in its typed position on a line outside Debug code and previews; a live declaration of the
    /// folder (a private type too), or an extension of a live type, holds it in its own code. Repeated until nothing
    /// changes.
    func live() -> [Int: String] {
        let positions = TypedPositions(sources)
        let screens = NumberedText(sources.screens.map { Self.userText(of: $0).text }.joined(separator: "\n"))
        var alive: [Int: String] = [:]
        for (index, name) in names.enumerated() where positions.holds(name, in: screens) {
            alive[index] = "a screen"
        }
        var bodies: [Int: NumberedText] = [:]
        var changed = true
        while changed {
            changed = false
            let liveTypes = Set(alive.keys.filter { names[$0].kind == .type }.map { names[$0].name })
            var users: [(index: Int?, name: String, text: NumberedText)] = []
            for index in alive.keys.sorted() where !names[index].body.isEmpty {
                let text = bodies[index] ?? NumberedText(names[index].body)
                bodies[index] = text
                users.append((index, names[index].name, text))
            }
            users += extensions.filter { liveTypes.contains($0.type) }.map { (nil, "extension \($0.type)", NumberedText($0.body)) }
            for (index, name) in names.enumerated() where alive[index] == nil {
                for user in users where user.index != index {
                    let declaration = user.index.map { names[$0] }
                    var text = user.text
                    if name.kind == .type, let outer = declaration, outer.kind == .type, outer.path == name.path,
                       outer.start <= name.start, name.end <= outer.end {
                        // a type nested in its user: its own text is no use of it
                        text = NumberedText(text.slice(0, name.start - outer.start) + text.slice(name.end + 1 - outer.start, text.units.count))
                    }
                    if name.kind == .token, declaration?.kind == .type, declaration?.name == name.owner { continue }
                    if name.kind == .enumCase, declaration?.kind == .type, declaration?.name == name.owner,
                       !positions.typedResult(in: user.text, enum: name.owner, case: name.member) { continue }
                    let ownEnum = name.kind == .token && declaration?.kind == .token && declaration?.owner == name.owner
                    if positions.holds(name, in: text, ownEnum: ownEnum, inFolder: true) {
                        alive[index] = user.name
                        changed = true
                        break
                    }
                }
            }
        }
        return alive
    }

    /// The names that are not private and have no user.
    func unused() -> [FolderName] {
        let alive = live()
        return names.enumerated().filter { alive[$0.offset] == nil && !$0.element.isPrivate }.map(\.element)
    }
}

// MARK: - Typed positions

/// Where a name is used: the typed position of each kind of name (SPEC of FirstUserTests). A name is never matched by the
/// dot and the name alone.
final class TypedPositions {
    /// A parameter of a function or an initialiser under `PrestoCVNext`: its label, or the function or type that takes it
    /// first with no label, and its type.
    private struct Taker {
        let label: String?
        let callee: String?
        let type: String
    }

    private let takers: [Taker]
    private var patterns: [String: NSRegularExpression] = [:]
    private var enums: [String: (labels: [String], callees: [String])] = [:]

    private static let callable = try! NSRegularExpression(pattern: #"\b(init|func\s+(\w+))\s*(?:<[^>(]*>)?\("#)
    private static let scope = try! NSRegularExpression(pattern: #"\b(?:struct|class|enum|extension)\s+([\w.]+)[^{\n]*\{"#)
    private static let fontCall = try! NSRegularExpression(pattern: #"\bfont\("#)
    private static let colourCall = try! NSRegularExpression(pattern: #"\b(foregroundStyle|tint|fill|background|stroke|strokeBorder|border|shadow)\("#)
    private static let choice = #"(?:[^?,()\n]+\?\s*(?:\.\w+\s*:\s*)?)?"#

    init(_ sources: LookSources) {
        var takers: [Taker] = []
        for file in sources.files {
            let text = file.skeleton
            let scopes = text.matches(Self.scope).map { found in
                (start: found.range.location, end: text.blockEnd(from: NSMaxRange(found.range) - 1),
                 name: String(text.group(found, 1).split(separator: ".").last ?? ""))
            }
            for found in text.matches(Self.callable) {
                let head = text.slice(found.range.location, NSMaxRange(found.range))
                let parameters = SwiftCode.parameters(of: head + text.arguments(after: NSMaxRange(found.range)) + ")")
                for (position, parameter) in parameters.enumerated() {
                    if let label = parameter.label {
                        takers.append(Taker(label: label, callee: nil, type: parameter.type))
                    } else if position == 0 {
                        let function = found.range(at: 2).location == NSNotFound ? nil : text.group(found, 2)
                        let owner = scopes.last { $0.start < found.range.location && found.range.location <= $0.end }?.name
                        if let callee = function ?? owner { takers.append(Taker(label: nil, callee: callee, type: parameter.type)) }
                    }
                }
            }
        }
        self.takers = takers
    }

    private func regex(_ pattern: String) -> NSRegularExpression {
        if let known = patterns[pattern] { return known }
        let made = try! NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines])
        patterns[pattern] = made
        return made
    }

    private func has(_ pattern: String, in text: NumberedText) -> Bool {
        regex(pattern).firstMatch(in: text.text, range: text.whole) != nil
    }

    /// The labels under which a function or an initialiser takes the enum, and the callees whose first parameter has no
    /// label and takes it.
    private func takers(of enumName: String) -> (labels: [String], callees: [String]) {
        if let known = enums[enumName] { return known }
        let type = #"(?:\w+\.)?"# + NumberedText.escaped(enumName) + #"\??"#
        let taking = takers.filter { NumberedText.whole($0.type, matches: type) }
        let found = (Array(Set(taking.compactMap(\.label))).sorted(), Array(Set(taking.compactMap(\.callee))).sorted())
        enums[enumName] = found
        return found
    }

    /// `.case` as a result inside a property or a function whose declared type is the enum (the labels of `case` lines
    /// left out).
    func typedResult(in text: NumberedText, enum enumName: String, case member: String) -> Bool {
        guard text.text.contains(member) else { return false }
        let declared = regex(#"\b(?:var\s+\w+\s*:\s*|func\s+\w+\s*\([^)]*\)\s*->\s*)(?:\w+\.)?"# + NumberedText.escaped(enumName) + #"\s*\{"#)
        for found in text.matches(declared) {
            let open = NSMaxRange(found.range) - 1
            let body = text.slice(open, text.blockEnd(from: open) + 1)
            let results = regex(#"\bcase\b[^:\n]*:"#).stringByReplacingMatches(in: body, range: NSRange(location: 0, length: body.utf16.count), withTemplate: " ")
            if has(#"(?<![\w.)\]])\."# + NumberedText.escaped(member) + #"\b"#, in: NumberedText(results)) { return true }
        }
        return false
    }

    /// Whether `text` holds the name in its typed position. `ownEnum`: the text is a token of the same enum, where the
    /// bare name counts. `inFolder`: the text is a declaration of the folder, where a modifier may start a statement.
    func holds(_ name: FolderName, in text: NumberedText, ownEnum: Bool = false, inFolder: Bool = false) -> Bool {
        let key = name.kind == .type || name.kind == .fontRole || name.kind == .colourRole || name.kind == .staticMember ? name.name : name.member
        guard text.text.contains(key) else { return false }
        let escaped = NumberedText.escaped(key)
        switch name.kind {
        case .type:
            return has(#"\b"# + escaped + #"\b"#, in: text)
        case .fontRole:
            if has(#"\bFont\."# + escaped + #"\b"#, in: text) { return true }
            return text.matches(Self.fontCall).contains { call in
                let argument = text.arguments(after: NSMaxRange(call.range)).trimmingCharacters(in: .whitespacesAndNewlines)
                if argument == "." + key { return true }
                let either = try! NSRegularExpression(pattern: #"\A[^?]+\?\s*\.(\w+)\s*:\s*\.(\w+)\z"#)
                guard let found = either.firstMatch(in: argument, range: NSRange(location: 0, length: argument.utf16.count)) else { return false }
                let results = [1, 2].map { (argument as NSString).substring(with: found.range(at: $0)) }
                return results.contains(key)
            }
        case .colourRole:
            if has(#"\bColor\."# + escaped + #"\b"#, in: text) { return true }
            let member = regex(#"(?<![\w)\]])\."# + escaped + #"\b"#)
            return text.matches(Self.colourCall).contains { call in
                let arguments = text.arguments(after: NSMaxRange(call.range))
                return member.firstMatch(in: arguments, range: NSRange(location: 0, length: arguments.utf16.count)) != nil
            }
        case .token:
            if has(#"\b"# + NumberedText.escaped(name.owner) + #"\."# + escaped + #"\b"#, in: text) { return true }
            return ownEnum && has(#"(?<![\w.])"# + escaped + #"\b"#, in: text)
        case .staticMember:
            if has(#"\b"# + NumberedText.escaped(name.owner) + #"\."# + escaped + #"\b"#, in: text) { return true }
            let modifier = (name.owner.first.map { $0.lowercased() } ?? "") + name.owner.dropFirst()
            return has(#"\b"# + NumberedText.escaped(modifier) + #"\(\s*\."# + escaped + #"\b"#, in: text)
        case .modifier:
            return has((inFolder ? #"(?:\.|(?:^|[{;]|\breturn\b)[ \t]*)"# : #"\."#) + escaped + #"\("#, in: text)
        case .enumCase:
            let owner = NumberedText.escaped(name.owner)
            if has(#"\b"# + owner + #"\."# + escaped + #"\b"#, in: text) { return true }
            let (labels, callees) = takers(of: name.owner)
            for label in labels where has(#"\b"# + NumberedText.escaped(label) + #":\s*"# + Self.choice + #"\."# + escaped + #"\b"#, in: text) {
                return true
            }
            for callee in callees where has(#"\b"# + NumberedText.escaped(callee) + #"\(\s*"# + Self.choice + #"\."# + escaped + #"\b"#, in: text) {
                return true
            }
            if has(#":\s*(?:\w+\.)?"# + owner + #"\??\s*=\s*\."# + escaped + #"\b"#, in: text) { return true }
            return typedResult(in: text, enum: name.owner, case: name.member)
        }
    }
}

extension NumberedText {
    /// The text of group `index` of a match, or an empty text when the group took no part.
    func group(_ found: NSTextCheckingResult, _ index: Int) -> String {
        let range = found.range(at: index)
        guard range.location != NSNotFound else { return "" }
        return slice(range.location, NSMaxRange(range))
    }

    /// The UTF-16 offset of the first `unit` at or after `start`, or the end of the text.
    func offset(of unit: UInt16, from start: Int) -> Int {
        var offset = max(0, start)
        while offset < units.count && units[offset] != unit { offset += 1 }
        return offset
    }
}
