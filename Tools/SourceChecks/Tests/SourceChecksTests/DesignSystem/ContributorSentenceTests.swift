import Testing
import Foundation

/// The rule for contributors has one wording: "In a page you write no system control: …". The message of the family
/// `systemControl` builds it, and every place of a file of the repository that holds its first words, or the words
/// of its list (`anchors`), holds it with the same words. Each file of `knownCopies` holds it in as many places as
/// the list gives it: `AGENTS.md`, `CONTRIBUTING.md` and ADR 0044 once, `docs/design/design-system.md` three times
/// today. Line breaks, list marks and code spans do not count. The files of `Tools/SourceChecks`, where the message is
/// built from pieces, are not read.
@Suite("The look - the sentence for contributors has one wording")
struct ContributorSentenceTests {
    /// The first words of the sentence
    static let firstWords = "In a page you write no system control"
    /// The words by which the check finds the copies: the first words, and the list of the first part. They share no
    /// word, so a copy with one word changed still holds one of them and is found.
    static let anchors = [firstWords, "a row, a button, a switch, a menu and a field come from the folder"]
    /// The files that hold a copy today, each with its number of copies: the search must find each copy, so that it
    /// cannot go empty and a copy that goes is seen
    static let knownCopies: [String: Int] = [
        "AGENTS.md": 1, "CONTRIBUTING.md": 1,
        "docs/architecture/adr/0044-keep-the-look-in-one-folder-of-named-roles-and-shared-components.md": 1,
        "docs/design/design-system.md": 3,
    ]
    private static let listMark = try! NSRegularExpression(pattern: #"^[ \t]*(?:[-*+>]|[0-9]+\.)[ \t]+"#)

    @Test("Every copy of the sentence for contributors has the words of the message of the family systemControl")
    func everyCopyHasTheWordsOfTheMessage() throws {
        for problem in try Self.allProblems(in: Self.repositoryCopies(), sentence: Self.sentence()) {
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
        #expect(Self.anchors.allSatisfy(sentence.contains), "\(sentence)")
        #expect(changed != agents.text)
        #expect(Self.problems(in: planted, sentence: sentence).count == 1)
        #expect(Self.problems(in: planted, sentence: sentence).first?.hasPrefix(
            "`AGENTS.md`: a copy of the rule for contributors differs from the message of the family systemControl.")
            == true)
    }

    @Test("A copy with a changed word among its first words fails, also beside another copy in the same file")
    func aCopyWithOtherFirstWordsFails() throws {
        let copies = try Self.repositoryCopies()
        let sentence = try Self.sentence()
        let path = "docs/design/design-system.md"
        let text = try #require(copies.first { $0.path == path }).text
        var found: [Range<String.Index>] = []
        var rest = text.startIndex..<text.endIndex
        while let next = text.range(of: "In a page you write", range: rest) {
            found.append(next)
            rest = next.upperBound..<text.endIndex
        }

        #expect(found.count >= 2, "\(path) holds \(found.count) copies")
        for range in found {
            let changed = text.replacingCharacters(in: range, with: "In a screen you write")
            let planted = copies.map { $0.path == path ? (path: path, text: changed) : $0 }
            #expect(Self.problems(in: planted, sentence: sentence).count == 1)
        }
    }

    @Test("A copy with words added between its two anchors fails once")
    func aLongerCopyFailsOnce() throws {
        let copies = try Self.repositoryCopies()
        let agents = try #require(copies.first { $0.path == "AGENTS.md" })
        let changed = agents.text.replacingOccurrences(of: "control: a row", with: "control at all: a row")
        let planted = copies.map { $0.path == "AGENTS.md" ? (path: $0.path, text: changed) : $0 }

        #expect(changed != agents.text)
        #expect(try Self.problems(in: planted, sentence: Self.sentence()).count == 1)
    }

    @Test("A file with one copy fewer, or one more, than the list gives it fails, and the real files pass")
    func aMissingCopyFails() throws {
        let copies = try Self.repositoryCopies()
        let sentence = try Self.sentence()
        let path = "docs/design/design-system.md"
        let text = try #require(copies.first { $0.path == path }).text
        var found: [Range<String.Index>] = []
        var rest = text.startIndex..<text.endIndex
        while let next = text.range(of: "In a page you write", range: rest) {
            found.append(next)
            rest = next.upperBound..<text.endIndex
        }
        try #require(found.count == 3, "\(path) holds \(found.count) copies")
        let end = try #require(text.range(of: "dialog.", range: found[1].upperBound..<text.endIndex))
        let removed = text.replacingCharacters(in: found[1].lowerBound..<end.upperBound, with: "")
        let added = text + "\n" + sentence + "\n"
        func planting(_ changed: String) -> [(path: String, text: String)] {
            copies.map { $0.path == path ? (path: path, text: changed) : $0 }
        }
        func message(_ number: Int) -> String {
            "`docs/design/design-system.md` holds \(number) copies of the rule for contributors, and "
                + "`ContributorSentenceTests.knownCopies` gives it 3: put back the copy that went, or change the "
                + "number in the list in the same pull request."
        }

        #expect(Self.allProblems(in: copies, sentence: sentence) == [])
        #expect(Self.problems(in: planting(removed), sentence: sentence) == [], "the copies that stay have the words")
        #expect(Self.allProblems(in: planting(removed), sentence: sentence) == [message(2)], "one copy fewer")
        #expect(Self.problems(in: planting(added), sentence: sentence) == [], "the added copy has the words")
        #expect(Self.allProblems(in: planting(added), sentence: sentence) == [message(4)], "one copy more")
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

    /// The tracked files outside `Tools/SourceChecks` whose text, normalised, holds one of the anchors.
    static func repositoryCopies() throws -> [(path: String, text: String)] {
        try Repository.presentFiles().filter { !$0.hasPrefix("Tools/SourceChecks/") }.compactMap { path in
            guard let data = FileManager.default.contents(atPath: Repository.root.appendingPathComponent(path).path),
                  let text = String(data: data, encoding: .utf8), text.contains("system") || text.contains("folder"),
                  anchors.contains(where: normalised(text).contains) else { return nil }
            return (path: path, text: text)
        }
    }

    /// The problems of `files`: those of the number of copies (`countProblems(in:sentence:)`), then those of the
    /// wording (`problems(in:sentence:)`). The test of the repository and `aMissingCopyFails` read both here.
    static func allProblems(in files: [(path: String, text: String)], sentence: String) -> [String] {
        countProblems(in: files, sentence: sentence) + problems(in: files, sentence: sentence)
    }

    /// One problem for each file of `knownCopies` whose number of places (`places(in:sentence:)`) is not the number the
    /// list gives it. A file that is not among `files` holds none.
    static func countProblems(in files: [(path: String, text: String)], sentence: String) -> [String] {
        knownCopies.keys.sorted().compactMap { path in
            let expected = knownCopies[path] ?? 0
            let text = files.first { $0.path == path }.map { normalised($0.text) }
            let found = text.map { places(in: $0, sentence: sentence).count } ?? 0
            guard found != expected else { return nil }
            return "`\(path)` holds \(found) \(found == 1 ? "copy" : "copies") of the rule for contributors, and "
                + "`ContributorSentenceTests.knownCopies` gives it \(expected): put back the copy that went, or change "
                + "the number in the list in the same pull request."
        }
    }

    /// The places of a normalised text where an anchor stands, each with the starts the anchors give it. A start is
    /// where the sentence would begin, from the offset of the anchor in it; the starts that the anchors give one copy
    /// lie closer together than the length of the sentence, and make one place.
    static func places(in text: String, sentence: String) -> [[Int]] {
        var starts: [Int] = []
        for anchor in anchors {
            guard let inSentence = sentence.range(of: anchor) else { continue }
            let offset = sentence.distance(from: sentence.startIndex, to: inSentence.lowerBound)
            var rest = text[...]
            while let found = rest.range(of: anchor) {
                starts.append(text.distance(from: text.startIndex, to: found.lowerBound) - offset)
                rest = rest[found.upperBound...]
            }
        }
        var places: [[Int]] = []
        for start in starts.sorted() {
            if let first = places.last?.first, start - first < sentence.count {
                places[places.count - 1].append(start)
            } else {
                places.append([start])
            }
        }
        return places
    }

    /// One problem for each place of a file where an anchor stands and the whole sentence does not
    /// (`places(in:sentence:)`).
    static func problems(in files: [(path: String, text: String)], sentence: String) -> [String] {
        var problems: [String] = []
        for file in files {
            let text = normalised(file.text)
            for place in places(in: text, sentence: sentence)
            where !place.contains(where: { $0 >= 0 && text.dropFirst($0).hasPrefix(sentence) }) {
                problems.append("`\(file.path)`: a copy of the rule for contributors differs from the message of "
                                + "the family systemControl. The rule has one wording: write \"\(sentence)\", or "
                                + "change the message and every copy in the same pull request.")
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
