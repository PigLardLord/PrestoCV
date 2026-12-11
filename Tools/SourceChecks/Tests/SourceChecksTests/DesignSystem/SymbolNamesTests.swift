import Testing
import Foundation

// MARK: - The names of the system's symbols

/// `Symbols.swift` is the one file of the app that writes the name of a system symbol (the family `symbol` of
/// `LookValuesTests` refuses one anywhere else), and the string check does not read it (`symbolNameFiles` of
/// `StringCatalogTests`). So the file holds symbol names only: each one inside `name`, on a line
/// `case .<role>: "<name>"`, written as lower-case words joined by dots, and one for each role of `Symbol`. A string
/// is read where the code and the skeleton of a line differ (`SwiftCode`): comments do not count.
@Suite("Symbol names - Symbols.swift holds the names of system symbols only, one per role")
struct SymbolNamesTests {

    // MARK: - The rule

    private static let path = LookRules.symbols
    private static let caseLine = try! NSRegularExpression(pattern: #"^\s*case\s+\.(\w+)\s*:\s*"([^"\\]*)"\s*$"#)
    private static let symbolName = #"[a-z0-9]+(?:\.[a-z0-9]+)*"#
    private static let symbolEnum = try! NSRegularExpression(pattern: #"\benum\s+Symbol\b[^{]*\{"#)
    private static let caseList = NumberedText.lines(#"^[ \t]*case[ \t]+([\w ,]+?)[ \t]*$"#)

    /// The message for a string outside `name`, or off a line of the form `case .<role>: "<name>"`.
    static func outsideName(_ line: Int) -> String {
        "`Symbols.swift:\(line)`: a string outside `name`. This file holds the names of system symbols only, and the "
            + "string check does not read it."
    }

    /// The problems of a `Symbols.swift` whose text is `source`: a string outside `name` or off a line of the form
    /// `case .<role>: "<name>"`, a string that is not the name of a system symbol, a role with no name or with two.
    static func problems(in source: String) -> [String] {
        let code = SwiftCode(source)
        let name = code.member(startingWith: "var name")
        var names: [String: Int] = [:]
        var problems: [String] = []
        for (index, line) in code.code.enumerated() where line != code.skeleton[index] {
            let whole = NSRange(line.startIndex..., in: line)
            guard let name, name.contains(index), let found = caseLine.firstMatch(in: line, range: whole) else {
                problems.append(outsideName(index + 1))
                continue
            }
            let role = LookStructure.substring(line, found.range(at: 1))
            let text = LookStructure.substring(line, found.range(at: 2))
            if !NumberedText.whole(text, matches: symbolName) {
                problems.append("`Symbols.swift:\(index + 1)`: `\(text)` is not the name of a system symbol "
                                + "(lower-case words joined by dots).")
            }
            names[role, default: 0] += 1
        }
        for role in roles(in: code) where names[role] != 1 {
            problems.append("The role `\(role)` needs exactly one name in `Symbol.name`.")
        }
        return problems
    }

    /// The cases of `enum Symbol`, in their order: the names on the `case` lines of its own level.
    static func roles(in code: SwiftCode) -> [String] {
        let text = NumberedText(code.skeleton.joined(separator: "\n"))
        guard let found = text.matches(symbolEnum).first else { return [] }
        let open = NSMaxRange(found.range) - 1
        let own = NumberedText.depthOne(text.slice(open, text.blockEnd(from: open) + 1))
        return LookStructure.matchesOf(caseList, in: own).flatMap { line in
            LookStructure.substring(own, line.range(at: 1)).split(separator: ",").map {
                $0.trimmingCharacters(in: .whitespaces)
            }
        }
    }

    // MARK: - Tests

    @Test("The check reads the real Symbols.swift, with its roles, so that a wrong path does not pass it")
    func checkReadsTheFile() throws {
        let roles = Self.roles(in: SwiftCode(try Repository.text(Self.path)))

        #expect(roles.count >= 20, "Only \(roles.count) roles in \(Self.path)")
        #expect(roles.contains("opensPage"))
    }

    @Test("Symbols.swift holds a symbol name for each role, inside name, and nothing else")
    func symbolsHoldNamesOnly() throws {
        for problem in Self.problems(in: try Repository.text(Self.path)) {
            Issue.record(Comment(rawValue: problem))
        }
    }

    /// The line `case .add: "plus"` of the real file, which the planted samples change
    private static let addLine = #"        case .add: "plus""# + "\n"

    @Test("A string outside name, a string that is no symbol name, a role with no name and a role with two are found")
    func plantedSamples() throws {
        let real = try Repository.text(Self.path)
        try #require(real.contains(Self.addLine), "\(Self.path) has no line `case .add: \"plus\"` to change")
        let last = real.split(separator: "\n", omittingEmptySubsequences: false).count

        let text = real + #"let greeting = Text("Hello")"# + "\n"
        let words = real.replacingOccurrences(of: Self.addLine, with: #"        case .add: "Add a row""# + "\n")
        let none = real.replacingOccurrences(of: Self.addLine, with: "")
        let two = real.replacingOccurrences(of: Self.addLine, with: Self.addLine + Self.addLine)
        let comment = real.replacingOccurrences(of: Self.addLine, with: Self.addLine + #"        // "Hello""# + "\n")
        let wordsFound = Self.problems(in: words)

        #expect(Self.problems(in: text) == [Self.outsideName(last)])
        let notAName = "`Add a row` is not the name of a system symbol (lower-case words joined by dots)."
        #expect(wordsFound.count == 1, "\(wordsFound)")
        #expect(wordsFound.first?.hasSuffix(notAName) == true, "\(wordsFound)")
        #expect(Self.problems(in: none) == ["The role `add` needs exactly one name in `Symbol.name`."])
        #expect(Self.problems(in: two) == ["The role `add` needs exactly one name in `Symbol.name`."])
        #expect(Self.problems(in: comment) == [])
    }

    @Test("A string on a line of name that is not the case line of one role is found")
    func stringsOffACaseLine() throws {
        let real = try Repository.text(Self.path)
        try #require(real.contains(Self.addLine), "\(Self.path) has no line `case .add: \"plus\"` to change")

        let joinedLine = #"        case .add: "plus" + "x""# + "\n"
        let localLine = #"        let word = "plus""# + "\n"
        let joinedFound = Self.problems(in: real.replacingOccurrences(of: Self.addLine, with: joinedLine))
        let localFound = Self.problems(in: real.replacingOccurrences(of: Self.addLine, with: Self.addLine + localLine))
        let outside = "a string outside `name`. This file holds the names of system symbols only, and the string check "
            + "does not read it."

        #expect(joinedFound.contains { $0.hasSuffix(outside) }, "\(joinedFound)")
        #expect(localFound.count == 1, "\(localFound)")
    }
}
