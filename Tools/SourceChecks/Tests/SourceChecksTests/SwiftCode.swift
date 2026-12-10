import Foundation

/// A Swift source as the checks that look for a word in its code read it: without the comments, and without losing a
/// character of code to them.
///
/// Both views keep the line breaks and the column of every character, so a line has the number it has in the file.
/// - `code` turns the comments into spaces and keeps the text of the string literals: a word in a string is a mention
///   that a check has to see (it can be a key path or a selector), and a `//` in a string is not a comment, so the code
///   after it is not hidden.
/// - `skeleton` turns the text of the string literals into spaces as well, and the `\(` and `)` that open and close an
///   interpolation, so that the braces and the parentheses of the code are the only ones left to match.
///
/// A comment that is not closed, or a string that is not, makes the rest of the file one: the compiler refuses such a
/// source. A regular expression literal is read as code, so a `//` in one starts a comment.
struct SwiftCode {
    let code: [String]
    let skeleton: [String]

    init(_ source: String) {
        code = Self.blanked(source, strings: false)
        skeleton = Self.blanked(source, strings: true)
    }

    // MARK: Members

    /// The lines of a declaration: from the first one that opens with `header` (`private` may come before it), within
    /// `scope` when it is given, to the one that closes its braces. A declaration whose first line holds no brace, such as a
    /// stored property, is that line; so is one whose signature runs over several lines, which makes the range too small
    /// and never too big: a check that allows the code of a member only in its range is stricter, not blinder.
    func member(startingWith header: String, within scope: Range<Int>? = nil) -> Range<Int>? {
        let lines = scope ?? skeleton.indices
        guard let start = lines.first(where: { Self.opens(skeleton[$0], with: header) }) else { return nil }
        var depth = 0
        for index in start..<skeleton.count {
            for character in skeleton[index] {
                if character == "{" { depth += 1 }
                if character == "}" { depth -= 1 }
            }
            if depth <= 0 { return start..<(index + 1) }
        }
        return nil
    }

    /// Whether `line` opens a declaration with `header`: after any attributes (`@ViewBuilder`, `@MainActor`) and access or other
    /// modifiers (`private`, `fileprivate(set)`, `public`, `static`, `final`…), and, when the header ends in a name, with the
    /// whole name: `var title` is not `var titleLine`.
    private static func opens(_ line: String, with header: String) -> Bool {
        let identifier = try! NSRegularExpression(pattern: #"^(?:@\w+(?:\([^)]*\))?\s+|(?:private|fileprivate|internal|package|public|open|static|class|final|override|lazy|mutating|nonmutating|nonisolated|indirect|required|convenience)(?:\((?:set)\))?\s+)*"#)
        let text = line.drop { $0 == " " }
        let string = String(text)
        let prefix = identifier.firstMatch(in: string, range: NSRange(string.startIndex..., in: string))?.range.length ?? 0
        let rest = string.dropFirst(prefix)
        guard rest.hasPrefix(header) else { return false }
        guard let last = header.last, last.isLetter || last.isNumber || last == "_" else { return true }
        guard let next = rest.dropFirst(header.count).first else { return true }
        return !(next.isLetter || next.isNumber || next == "_")
    }

    /// The lines of the code where `pattern` starts. The pattern may run over several lines (`\s` takes a line break), so a
    /// call split after its parenthesis is found on the line of its name.
    func lines(matching pattern: NSRegularExpression) -> [Int] {
        Self.lines(of: code, matching: pattern)
    }

    /// The lines of the skeleton where `pattern` starts: as `lines(matching:)`, without the text of the strings, so a
    /// declaration quoted in a string is not found, and one inside an interpolation is.
    func skeletonLines(matching pattern: NSRegularExpression) -> [Int] {
        Self.lines(of: skeleton, matching: pattern)
    }

    private static func lines(of view: [String], matching pattern: NSRegularExpression) -> [Int] {
        let text = view.joined(separator: "\n")
        let found = pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            text.utf16.prefix(match.range.location).filter { $0 == 10 }.count
        }
        return Array(Set(found)).sorted()
    }

    // MARK: Blanking

    /// A string literal being read: what ends it (the quotes, and the `#` of a raw string), what starts an escape in it, and
    /// the depth of the parentheses of the interpolation being read in it, or nil while reading its text
    private struct Literal {
        let closer: [Unicode.Scalar]
        let escape: [Unicode.Scalar]
        var interpolation: Int?
    }

    /// The lines of the source, an empty one included, with its comments, and its strings if `blankStrings`, turned into spaces
    private static func blanked(_ source: String, strings blankStrings: Bool) -> [String] {
        let text = Array(source.unicodeScalars)
        var result = text
        var literals: [Literal] = []

        func has(_ prefix: [Unicode.Scalar], at index: Int) -> Bool {
            index + prefix.count <= text.count && Array(text[index..<index + prefix.count]) == prefix
        }
        func clear(_ range: Range<Int>) {
            for index in range where index < text.count && text[index] != "\n" && text[index] != "\r" { result[index] = " " }
        }
        func clearString(_ range: Range<Int>) {
            if blankStrings { clear(range) }
        }

        var index = 0
        while index < text.count {
            if let literal = literals.last, literal.interpolation == nil {
                // In the text of a string
                if has(literal.escape + ["("], at: index) {
                    clearString(index..<index + literal.escape.count + 1)
                    literals[literals.count - 1].interpolation = 1
                    index += literal.escape.count + 1
                } else if has(literal.escape, at: index) {
                    clearString(index..<index + literal.escape.count + 1)
                    index += literal.escape.count + 1
                } else if has(literal.closer, at: index) {
                    literals.removeLast()
                    index += literal.closer.count
                } else {
                    clearString(index..<index + 1)
                    index += 1
                }
            } else if has(["/", "/"], at: index) {
                let end = text[index...].firstIndex { $0 == "\n" || $0 == "\r" } ?? text.count
                clear(index..<end)
                index = end
            } else if has(["/", "*"], at: index) {
                // Comments nest
                var depth = 1
                var end = index + 2
                while end < text.count && depth > 0 {
                    if has(["/", "*"], at: end) {
                        depth += 1
                        end += 2
                    } else if has(["*", "/"], at: end) {
                        depth -= 1
                        end += 2
                    } else {
                        end += 1
                    }
                }
                clear(index..<min(end, text.count))
                index = end
            } else if text[index] == "\"" || text[index] == "#" {
                var quote = index
                while quote < text.count && text[quote] == "#" { quote += 1 }
                if quote < text.count && text[quote] == "\"" {
                    let hashes = [Unicode.Scalar](text[index..<quote])
                    let quotes: [Unicode.Scalar] = has(["\"", "\"", "\""], at: quote) ? ["\"", "\"", "\""] : ["\""]
                    literals.append(Literal(closer: quotes + hashes, escape: ["\\"] + hashes, interpolation: nil))
                    index = quote + quotes.count
                } else {
                    index = quote
                }
            } else {
                if let depth = literals.last?.interpolation {
                    if text[index] == "(" {
                        literals[literals.count - 1].interpolation = depth + 1
                    } else if text[index] == ")" {
                        if depth == 1 {
                            clearString(index..<index + 1)
                            literals[literals.count - 1].interpolation = nil
                        } else {
                            literals[literals.count - 1].interpolation = depth - 1
                        }
                    }
                }
                index += 1
            }
        }
        return String(String.UnicodeScalarView(result)).split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
    }
}

// MARK: - Reading code: calls, brackets, declarations

/// The readers that several checks share. Each takes the skeleton of a source (`SwiftCode.skeleton`, joined with line
/// breaks), so a bracket or a brace in a comment or in the text of a string is never counted.
extension SwiftCode {
    /// The text from `start`, just after an opening parenthesis, to its matching closing one (or to the end of the text,
    /// when none matches).
    static func arguments(of text: String, from start: String.Index) -> String {
        var depth = 1
        var index = start
        while index < text.endIndex {
            switch text[index] {
            case "(": depth += 1
            case ")": depth -= 1
            default: break
            }
            if depth == 0 { return String(text[start..<index]) }
            index = text.index(after: index)
        }
        return String(text[start...])
    }

    /// The expression that follows a label: from `index` to the next comma, or to the closing bracket, at depth zero,
    /// trimmed. `Glyph(.document, size: .hero)` after `size:` gives `.hero`.
    static func value(in text: String, after index: String.Index) -> String {
        var depth = 0
        var end = index
        scan: while end < text.endIndex {
            switch text[end] {
            case "(", "[", "{": depth += 1
            case ")", "]", "}":
                if depth == 0 { break scan }
                depth -= 1
            case "," where depth == 0: break scan
            default: break
            }
            end = text.index(after: end)
        }
        return String(text[index..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The lines of the skeleton, counted from 0, that are not inside `#if DEBUG … #endif`. A line whose trimmed text is
    /// `#if DEBUG` opens a block, `#else` (or `#elseif`) ends its Debug part, the matching `#endif` closes it; other `#if`
    /// lines only add depth. The lines of the conditions themselves are not counted either.
    var linesOutsideDebug: Set<Int> {
        enum Block { case debug, other, afterDebug }
        var blocks: [Block] = []
        var outside: Set<Int> = []
        for (number, line) in skeleton.enumerated() {
            let text = line.trimmingCharacters(in: .whitespaces)
            if text.hasPrefix("#if") {
                blocks.append(text == "#if DEBUG" ? .debug : .other)
            } else if text.hasPrefix("#else"), blocks.last == .debug {
                blocks[blocks.count - 1] = .afterDebug
            } else if text.hasPrefix("#endif"), !blocks.isEmpty {
                blocks.removeLast()
            } else if !blocks.contains(.debug) {
                outside.insert(number)
            }
        }
        return outside
    }

    /// The bracket, the brace or the square bracket that closes the one at `open`, in a skeleton; nil when the character at
    /// `open` opens none, or when none closes it.
    static func matching(_ open: String.Index, in text: String) -> String.Index? {
        guard open < text.endIndex else { return nil }
        let pairs: [Character: Character] = ["(": ")", "{": "}", "[": "]"]
        let opening = text[open]
        guard let closing = pairs[opening] else { return nil }
        var depth = 0
        var index = open
        while index < text.endIndex {
            if text[index] == opening { depth += 1 }
            if text[index] == closing { depth -= 1 }
            if depth == 0 { return index }
            index = text.index(after: index)
        }
        return nil
    }

    /// The parameters of a declaration that starts with `init(` or `func <name>(` (a generic clause may stand before the
    /// bracket), split at the commas of depth zero: brackets, braces and angle brackets count, and the arrow of a function
    /// type is no bracket. The label is nil for `_`; the type stops before a default value. An attribute before the names
    /// (`@ViewBuilder content: …`) is left out. `init(_ symbol: Symbol, size: Glyph.Size = .state)` gives
    /// `(nil, symbol, Symbol)` and `(size, size, Glyph.Size)`.
    static func parameters(of declaration: String) -> [(label: String?, name: String, type: String)] {
        guard let open = parameterBracket(in: declaration) else { return [] }
        let list = arguments(of: declaration, from: declaration.index(after: open))
        return split(list).compactMap { parameter in
            guard let colon = parameter.firstIndex(of: ":") else { return nil }
            let names = parameter[..<colon].split(whereSeparator: \.isWhitespace).map(String.init).filter { !$0.hasPrefix("@") }
            guard let first = names.first else { return nil }
            let rest = parameter[parameter.index(after: colon)...]
            let type = (defaultValue(in: rest).map { rest[..<$0] } ?? rest).trimmingCharacters(in: .whitespacesAndNewlines)
            let name = names.count > 1 ? names[1] : first
            return (label: first == "_" ? nil : first, name: name, type: type)
        }
    }

    /// The bracket that opens the parameter list: the first `(` that is not inside the generic clause.
    private static func parameterBracket(in declaration: String) -> String.Index? {
        var angles = 0
        var index = declaration.startIndex
        while index < declaration.endIndex {
            switch declaration[index] {
            case "<": angles += 1
            case ">": angles -= 1
            case "(" where angles == 0: return index
            default: break
            }
            index = declaration.index(after: index)
        }
        return nil
    }

    /// The parts of a list, split at its commas of depth zero: brackets, braces and angle brackets count, and the arrow of
    /// a function type is no bracket.
    static func split(_ list: String) -> [Substring] {
        var parts: [Substring] = []
        var depth = 0
        var start = list.startIndex
        var previous: Character = " "
        var index = list.startIndex
        while index < list.endIndex {
            let character = list[index]
            switch character {
            case "(", "[", "{", "<": depth += 1
            case ")", "]", "}": depth -= 1
            case ">" where previous != "-": depth -= 1
            case "," where depth == 0:
                parts.append(list[start..<index])
                start = list.index(after: index)
            default: break
            }
            previous = character
            index = list.index(after: index)
        }
        if !list[start...].allSatisfy(\.isWhitespace) { parts.append(list[start...]) }
        return parts
    }

    /// Where the default value of a parameter starts: its first `=` of depth zero.
    private static func defaultValue(in parameter: Substring) -> Substring.Index? {
        var depth = 0
        var index = parameter.startIndex
        while index < parameter.endIndex {
            switch parameter[index] {
            case "(", "[", "{": depth += 1
            case ")", "]", "}": depth -= 1
            case "=" where depth == 0: return index
            default: break
            }
            index = parameter.index(after: index)
        }
        return nil
    }

    /// The blocks of `#Preview { … }`, and of a type that conforms to `PreviewProvider`, in a skeleton: from the start of
    /// the declaration to its closing brace.
    static func previewBlocks(in skeleton: String) -> [Range<String.Index>] {
        let preview = try! NSRegularExpression(
            pattern: #"#Preview\b[^{\n]*\{|\b(?:struct|enum|class)\s+\w+\s*:[^{\n]*\bPreviewProvider\b[^{\n]*\{"#)
        return preview.matches(in: skeleton, range: NSRange(skeleton.startIndex..., in: skeleton)).compactMap { match in
            guard let found = Range(match.range, in: skeleton) else { return nil }
            let brace = skeleton.index(before: found.upperBound)
            guard let close = matching(brace, in: skeleton) else { return nil }
            return found.lowerBound..<skeleton.index(after: close)
        }
    }
}

// MARK: - Tables of a Markdown document

/// The tables of a Markdown document, as the checks that compare a document with the code read them.
enum MarkdownTable {
    /// The tables under `heading` (the text of a heading of level 2 to 4, without its marks), up to the next heading of
    /// any of those levels. A table is a run of lines that start with `|`; each is given as its rows of cells, the header
    /// row and the line under it left out. A `\|` inside a cell does not split it. Fenced code is not read.
    static func tables(under heading: String, in document: String) -> [[[String]]] {
        var tables: [[[String]]] = []
        var current: [[String]] = []
        var linesOfCurrent = 0
        var inPart = false
        var inFence = false
        func close() {
            if current.count > 1 { tables.append(Array(current.dropFirst())) }
            current = []
            linesOfCurrent = 0
        }
        for line in document.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            if line.hasPrefix("```") { inFence.toggle() }
            if inFence || line.hasPrefix("```") {
                close()
                continue
            }
            if let title = headingText(line) {
                close()
                inPart = title == heading
                continue
            }
            guard inPart, line.hasPrefix("|") else {
                close()
                continue
            }
            let row = cells(of: String(line))
            linesOfCurrent += 1
            if linesOfCurrent == 2 && row.allSatisfy(isSeparatorCell) { continue }
            current.append(row)
        }
        close()
        return tables
    }

    /// Whether a cell of the line under the header row is one of its separators (`---`, `:---`, `---:`, `:---:`). Only that
    /// line is read as the separator: a row of the table whose cells are dashes or empty is a row.
    private static func isSeparatorCell(_ cell: String) -> Bool {
        cell.contains("-") && cell.allSatisfy { $0 == "-" || $0 == ":" }
    }

    /// The text of a heading of level 2 to 4, or nil when the line is no such heading.
    private static func headingText(_ line: Substring) -> String? {
        let marks = line.prefix { $0 == "#" }.count
        guard (2...4).contains(marks), line.dropFirst(marks).first == " " else { return nil }
        return line.dropFirst(marks).trimmingCharacters(in: .whitespaces)
    }

    /// The cells of a table line: split at every `|` that no backslash escapes, the outer bars left out.
    static func cells(of line: String) -> [String] {
        var text = line.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("|") { text.removeFirst() }
        if text.hasSuffix("|") && !text.hasSuffix("\\|") { text.removeLast() }
        var cells: [String] = []
        var cell = ""
        var previous: Character = " "
        for character in text {
            if character == "|" && previous != "\\" {
                cells.append(cell)
                cell = ""
            } else {
                cell.append(character)
            }
            previous = character
        }
        cells.append(cell)
        return cells.map { $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "\\|", with: "|") }
    }
}
