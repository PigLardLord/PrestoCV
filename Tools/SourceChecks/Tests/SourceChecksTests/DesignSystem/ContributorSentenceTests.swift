import Testing
import Foundation

/// The rule for contributors has one wording: "In a page you write no system control: …". The message of the family
/// `systemControl` builds it, and every file of the repository that holds its first words holds it with the same
/// words: `AGENTS.md`, `CONTRIBUTING.md`, ADR 0044 and three places of `docs/design/design-system.md` today. Line
/// breaks, list marks and code spans do not count. The files of `Tools/SourceChecks`, where the message is built from
/// pieces, are not read.
@Suite("The look - the sentence for contributors has one wording")
struct ContributorSentenceTests {
    /// The first words of the sentence, by which the check finds its copies
    static let firstWords = "In a page you write no system control"
    /// The files that hold a copy today: the search must find each of them, so that it cannot go empty
    static let knownCopies = [
        "AGENTS.md", "CONTRIBUTING.md",
        "docs/architecture/adr/0044-keep-the-look-in-one-folder-of-named-roles-and-shared-components.md",
        "docs/design/design-system.md",
    ]
    private static let listMark = try! NSRegularExpression(pattern: #"^[ \t]*(?:[-*+>]|[0-9]+\.)[ \t]+"#)

    @Test("Every copy of the sentence for contributors has the words of the message of the family systemControl")
    func everyCopyHasTheWordsOfTheMessage() throws {
        let copies = try Self.repositoryCopies()

        #expect(Set(Self.knownCopies).isSubset(of: copies.map(\.path)), "copies found in \(copies.map(\.path))")
        for problem in Self.problems(in: copies, sentence: try Self.sentence()) {
            Issue.record(Comment(rawValue: problem))
        }
    }

    @Test("A copy of the sentence with one word changed fails")
    func aChangedCopyFails() throws {
        let copies = try Self.repositoryCopies()
        let sentence = try Self.sentence()
        let agents = try #require(copies.first { $0.path == "AGENTS.md" })
        let changed = agents.text.replacingOccurrences(of: "come from the folder", with: "come from the screen")
        let planted = copies.map { $0.path == "AGENTS.md" ? (path: $0.path, text: changed) : $0 }

        #expect(sentence.hasPrefix(Self.firstWords) && sentence.hasSuffix("dialog."), "\(sentence)")
        #expect(changed != agents.text)
        #expect(Self.problems(in: planted, sentence: sentence).count == 1)
        #expect(Self.problems(in: planted, sentence: sentence).first?.hasPrefix(
            "`AGENTS.md`: a copy of the rule for contributors differs from the message of the family systemControl.")
            == true)
    }

    @Test("A copy broken over the lines of a quote or a list, with code spans, has the words of the message")
    func aCopyOverLinesPasses() throws {
        let sentence = try Self.sentence()
        let broken = sentence.replacingOccurrences(of: "come from the folder. You write Button",
                                                   with: "come from\n  the folder. You write\n  `Button`")
        let files = [(path: "Quote.md", text: "> " + broken.replacingOccurrences(of: "\n  ", with: "\n> ")),
                     (path: "List.md", text: "- " + broken)]

        #expect(broken != sentence)
        #expect(Self.problems(in: files, sentence: sentence) == [])
    }

    /// The sentence as the message of an uncovered `systemControl` hit in a page gives it: from its first words to the
    /// end of the second sentence.
    static func sentence() throws -> String {
        let path = "PrestoCVNext/Features/Planted.swift"
        let sources = try LookSources.repository().planting([path: "Button(\"a\") { }"])
        let message = LookValuesTests.firstFailure(family: LookFamily.systemControl.rawValue, file: sources.file(path),
                                                   path: path, line: 1, rules: LookRules(sources))
        guard let start = message.range(of: firstWords) else { return "" }
        let rest = message[start.lowerBound...]
        let stops = rest.indices.filter { rest[$0] == "." }
        guard stops.count >= 2 else { return String(rest) }
        return String(rest[...stops[1]])
    }

    /// The tracked files outside `Tools/SourceChecks` whose text, normalised, holds the first words.
    static func repositoryCopies() throws -> [(path: String, text: String)] {
        try Repository.presentFiles().filter { !$0.hasPrefix("Tools/SourceChecks/") }.compactMap { path in
            guard let data = FileManager.default.contents(atPath: Repository.root.appendingPathComponent(path).path),
                  let text = String(data: data, encoding: .utf8), text.contains("system"),
                  normalised(text).contains(firstWords) else { return nil }
            return (path: path, text: text)
        }
    }

    /// One problem for each place of a file where the first words do not start the whole sentence.
    static func problems(in files: [(path: String, text: String)], sentence: String) -> [String] {
        var problems: [String] = []
        for file in files {
            let text = normalised(file.text)
            var rest = text[...]
            while let found = rest.range(of: firstWords) {
                if !rest[found.lowerBound...].hasPrefix(sentence) {
                    problems.append("`\(file.path)`: a copy of the rule for contributors differs from the message of "
                                    + "the family systemControl. The rule has one wording: write \"\(sentence)\", or "
                                    + "change the message and every copy in the same pull request.")
                }
                rest = rest[found.upperBound...]
            }
        }
        return problems
    }

    /// The text with its lines joined by one space, without a list or quote mark at the start of a line, without the
    /// backticks of code spans, and with every run of spaces as one space.
    static func normalised(_ text: String) -> String {
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map { line -> String in
            let line = String(line)
            let range = NSRange(location: 0, length: line.utf16.count)
            return listMark.stringByReplacingMatches(in: line, range: range, withTemplate: "")
        }
        return lines.joined(separator: " ").replacingOccurrences(of: "`", with: "")
            .split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
    }
}
