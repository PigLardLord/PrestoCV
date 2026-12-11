import Foundation
import Testing

// MARK: - Support Record Input Tests

/// The support record keeps the typed fields of the log's entries, never a text (ADR 0043). Its port, the logger that feeds
/// it and its file store take entries, times and folders: no function or initialiser of theirs that a caller can reach takes
/// a string, so no text can be handed to the record past the closed field kinds of ADR 0030.
@Suite("The support record takes no text")
struct SupportRecordInputTests {

    private static let root = Repository.root

    /// The types a caller hands entries to, each with the functions and initialisers it must offer: a pattern that no longer
    /// matches the code finds fewer and fails, instead of passing on nothing.
    private static let types: [(file: String, header: String, offers: Set<String>)] = [
        ("DiagnosticLogging/Sources/DiagnosticEvents/EventStoring.swift", "protocol EventStoring", ["record", "events", "clear"]),
        ("DiagnosticLogging/Sources/DiagnosticEvents/EventStoring.swift", "struct StoringLogger", ["init", "log"]),
        // `class` is read as a modifier, as `static` is, so the class is found by its name
        ("DiagnosticLogging/Sources/DiagnosticEventsFiles/EventFileStore.swift", "EventFileStore",
         ["init", "record", "events", "clear", "flush"]),
    ]

    /// A function or an initialiser, after its modifiers, up to the parenthesis that opens its parameters.
    private static let declaration = try! NSRegularExpression(
        pattern: #"^\s*((?:@\w+\s+|(?:private|fileprivate|internal|package|public|open|static|final|override|convenience|nonisolated|mutating|@concurrent)\s+)*)(?:func\s+(\w+)|(init)[?!]?)\s*(?:<[^>]*>)?\s*\("#,
        options: [.anchorsMatchLines]
    )

    /// A type that carries text.
    private static let text = try! NSRegularExpression(pattern: #"\b(?:String|Substring|Character|StringProtocol|StaticString)\b"#)

    /// The parameters of each function and initialiser of the type that a caller outside the file can reach, by name.
    private static func parameters(in path: String, of header: String) throws -> [(name: String, parameters: String)] {
        let source = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
        let code = SwiftCode(source)
        let lines = try #require(code.member(startingWith: header), "\(path) does not declare \(header)")
        let body = code.skeleton[lines].joined(separator: "\n")
        let range = NSRange(body.startIndex..., in: body)
        return declaration.matches(in: body, range: range).compactMap { match in
            guard let modifiers = Range(match.range(at: 1), in: body),
                  !body[modifiers].contains("private"),
                  let open = Range(match.range, in: body)?.upperBound
            else { return nil }
            let name = [2, 3].lazy.compactMap { Range(match.range(at: $0), in: body) }.first.map { String(body[$0]) } ?? "?"
            var depth = 1
            var end = open
            while end < body.endIndex, depth > 0 {
                if body[end] == "(" { depth += 1 }
                if body[end] == ")" { depth -= 1 }
                end = body.index(after: end)
            }
            return (name, String(body[open..<end]))
        }
    }

    @Test("No function or initialiser of the record's port, its logger or its file store takes a string")
    func theRecordTakesNoString() throws {
        for (file, header, offers) in Self.types {
            let found = try Self.parameters(in: file, of: header)

            #expect(Set(found.map(\.name)).isSuperset(of: offers), "\(header) offers \(found.map(\.name))")
            for (name, parameters) in found {
                let range = NSRange(parameters.startIndex..., in: parameters)
                #expect(Self.text.firstMatch(in: parameters, range: range) == nil, "\(header).\(name) takes text: (\(parameters)")
            }
        }
    }
}
