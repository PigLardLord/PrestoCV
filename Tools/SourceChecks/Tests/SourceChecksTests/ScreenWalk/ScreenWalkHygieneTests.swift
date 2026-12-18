import Foundation
import Testing

// MARK: - The files of the screen walk hold nothing of one machine

/// The screen walk's files are tools any contributor runs on their own Mac: its runner, watcher and compare tool
/// (`Tools/ScreenWalk/`), the walk itself and its test plan, and the section "The screen walk" of `docs/ci.md`.
/// - They name no home folder, a Mac's, a Linux machine's or the shell's shortcut to it: the runner makes its own
///   folder under `/tmp` and is given the folder of its output. The roots are assembled below (`homeRoots`), so that
///   this file names no home folder either.
/// - They name none of the maintainer's own folders or older scripts. Those names are kept here only as hashes
///   (`privateNameHashes`), so that this file does not spell them either.
/// - They give a mail address only on a domain kept for examples (`example.com`, `.net`, `.org`, or under `.example`).
/// - The walk deletes a stop's `done-` file before it writes the stop's `ready-` file: a `done-` file left by an
///   earlier walk would answer the stop at once, and the stop would pass with no picture taken.
@Suite("The files of the screen walk hold nothing of one machine")
struct ScreenWalkHygieneTests {

    // MARK: - The rule

    private static let walkFile = "PrestoCVNextUITests/ScreenWalkUITests.swift"
    private static let walkPlan = "TestPlans/ScreenWalk.xctestplan"
    private static let tools = "Tools/ScreenWalk/"
    private static let walkSection = "docs/ci.md"
    private static let walkHeading = "The screen walk"

    /// The starts of a path into a home folder: a Mac's, a Linux machine's, and the shell's shortcut
    static let homeRoots = ["/" + "Users" + "/", "/" + "home" + "/", "~" + "/"]

    /// The FNV-1a hashes (64 bits, of the name in lower case) of the names of the maintainer's own folders and older
    /// scripts: the folder of their notes and tools, its copy for the runs on a Mac, the prefix of the older scripts of
    /// the walk, and the older watcher. `fnv1a(_:)` gives the hash of a name to add.
    static let privateNameHashes: Set<UInt64> = [
        0xeb14ed9a1abff423, 0xa9e855da6e1fe2e5, 0xf143dc66dc852137, 0xddd508a98d36f2a7,
    ]

    /// The FNV-1a hash of `text`, 64 bits, over its UTF-8 bytes
    static func fnv1a(_ text: String) -> UInt64 {
        text.utf8.reduce(0xcbf29ce484222325) { ($0 ^ UInt64($1)) &* 0x100000001b3 }
    }

    /// The home folders `text` names, in their order
    static func homePaths(in text: String) -> [String] {
        homeRoots.flatMap { root in text.ranges(of: root).map { (start: $0.lowerBound, root: root) } }
            .sorted { $0.start < $1.start }
            .map(\.root)
    }

    /// The words of `text` whose hash is in `hashes`: a name joined by a hyphen to the next (`name-word`), or a name
    /// and the hyphen after it (`name-`), each compared in lower case. A word is a run of letters, digits, `_` and `-`,
    /// so a path or a file's extension ends it.
    static func privateNames(in text: String, hashes: Set<UInt64>) -> [String] {
        var found: [String] = []
        for word in text.matches(of: /[A-Za-z0-9_-]+/) {
            let parts = word.output.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
            for index in parts.indices.dropLast() {
                let prefix = parts[index] + "-"
                let candidates = [prefix, prefix + parts[index + 1]]
                for candidate in candidates where hashes.contains(fnv1a(candidate.lowercased())) {
                    found.append(candidate)
                }
            }
        }
        return found
    }

    /// The domains kept for examples (RFC 2606), with the names under them
    private static let exampleDomains = ["example.com", "example.net", "example.org", "example"]

    /// The mail addresses of `text` on a domain that is not kept for examples
    static func realMailAddresses(in text: String) -> [String] {
        text.matches(of: /[A-Za-z0-9._%+-]+@([A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+)/).compactMap { match in
            let domain = match.output.1.lowercased()
            let kept = exampleDomains.contains { domain == $0 || domain.hasSuffix("." + $0) }
            return kept ? nil : String(match.output.0)
        }
    }

    /// What is wrong with the order of the walk's files at a stop, in `source`, the walk file: nil when it deletes the
    /// `done` file (`removeItem(at: done)`) before it writes the `ready` file (`write(to: ready`), each read from the
    /// code without its comments. A word boundary is one between a word's character and another, as in most engines:
    /// Unicode's own puts none in `manager.removeItem`.
    static func stopOrderProblem(in source: String) -> String? {
        let code = SwiftCode(source).code.joined(separator: "\n")
        guard let removal = code.firstRange(of: /\bremoveItem\(at:\s*done\b/.wordBoundaryKind(.simple)) else {
            return "no line deletes the done file (`removeItem(at: done)`)"
        }
        guard let write = code.firstRange(of: /\.write\(to:\s*ready\b/.wordBoundaryKind(.simple)) else {
            return "no line writes the ready file (`write(to: ready`)"
        }
        return removal.lowerBound < write.lowerBound ? nil : "the ready file is written before the done file is deleted"
    }

    /// The lines of `markdown` under the heading "The screen walk", outside fenced code, up to the next heading of its
    /// level or above; empty without that heading
    static func walkSection(of markdown: String) -> String {
        let lines = MarkdownText.lines(of: markdown)
        let fenced = MarkdownText.fencedLines(in: lines)
        func level(_ index: Int) -> Int? { fenced[index] ? nil : MarkdownText.headingLevel(of: lines[index]) }
        guard let start = lines.indices.first(where: {
                  level($0) != nil && ScreenWalkDocsTests.headingText(lines[$0]) == walkHeading
              }),
              let top = level(start)
        else { return "" }
        let rest = lines.indices.dropFirst(start + 1)
        let end = rest.first { level($0).map { $0 <= top } ?? false } ?? lines.endIndex
        return lines[(start + 1)..<end].joined(separator: "\n")
    }

    /// The texts the rule reads, by path: every file under Tools/ScreenWalk/, the walk and its plan, and the walk's
    /// section of docs/ci.md. A file is read as UTF-8, and a byte that is not is replaced.
    private static func texts() throws -> [(path: String, text: String)] {
        let files = try Repository.presentFiles().filter {
            $0.hasPrefix(Self.tools) || $0 == Self.walkFile || $0 == Self.walkPlan
        }
        var texts = try files.map { path in
            (path, String(decoding: try Data(contentsOf: Repository.root.appendingPathComponent(path)), as: UTF8.self))
        }
        let section = walkSection(of: try Repository.text(Self.walkSection))
        if !section.isEmpty { texts.append(("\(Self.walkSection), \"\(Self.walkHeading)\"", section)) }
        return texts
    }

    // MARK: - Tests

    @Test("the check reads the walk and its plan, and every file under Tools/ScreenWalk/")
    func checkReadsTheFiles() throws {
        let paths = try Self.texts().map(\.path)
        let tools = try Repository.presentFiles().filter { $0.hasPrefix(Self.tools) }

        #expect(paths.contains(Self.walkFile) && paths.contains(Self.walkPlan), "The files read: \(paths)")
        #expect(Set(tools).isSubset(of: Set(paths)))
    }

    @Test("no file of the walk names a home folder")
    func noHomeFolder() throws {
        let found = try Self.texts().flatMap { file in Self.homePaths(in: file.text).map { "\(file.path): \($0)" } }

        #expect(found.isEmpty, "\(found)")
    }

    @Test("no file of the walk names the maintainer's own folders or older scripts")
    func noPrivateName() throws {
        let found = try Self.texts().flatMap { file in
            Self.privateNames(in: file.text, hashes: Self.privateNameHashes).map { "\(file.path): \($0)" }
        }

        #expect(found.isEmpty, "\(found)")
    }

    @Test("every mail address in the files of the walk is on a domain kept for examples")
    func mailOnlyOnExampleDomains() throws {
        let found = try Self.texts().flatMap { file in
            Self.realMailAddresses(in: file.text).map { "\(file.path): \($0)" }
        }

        #expect(found.isEmpty, "\(found)")
    }

    @Test("the walk deletes a stop's done file before it writes the stop's ready file")
    func doneIsDeletedBeforeReady() throws {
        let problem = Self.stopOrderProblem(in: try Repository.text(Self.walkFile))

        #expect(problem == nil, "\(Self.walkFile): \(problem ?? "")")
    }

    // MARK: - The readers on text made up for them

    @Test("the hash is FNV-1a over 64 bits, as its published values give it")
    func hashIsFNV1a() {
        #expect(Self.fnv1a("") == 0xcbf29ce484222325)
        #expect(Self.fnv1a("a") == 0xaf63dc4c8601ec8c)
        #expect(Self.fnv1a("foobar") == 0x85944171f73967e8)
    }

    @Test("a home folder is found in a path, a command and a string, and a folder that only ends in home is not")
    func homePathsAreFound() {
        let (mac, linux, shortcut) = (Self.homeRoots[0], Self.homeRoots[1], Self.homeRoots[2])
        let text = """
            out="\(mac)someone/walk"; cp x \(linux)someone/; cd \(shortcut)walk
            ls /tmp/prestocv-screen-walk.ABC; echo "$HOME"; a ~ b
            https://example.com\(linux.dropLast()); \(linux.dropLast())s/x
            """

        #expect(Self.homePaths(in: text) == Self.homeRoots)
    }

    @Test("a private name is found by its hash, alone, as a prefix, in a path, in any case, and a longer word is not")
    func privateNamesAreFound() {
        let hashes: Set<UInt64> = [Self.fnv1a("sample-folder"), Self.fnv1a("old-")]
        let text = """
            cd ../Sample-Folder/infra; ./old-run.sh --x; /tmp/old-shots-iphone
            sample-folders, bold-run.sh, sample folder, old_run, gold-, a-sample-folder-b
            """

        #expect(Self.privateNames(in: text, hashes: hashes) == [
            "Sample-Folder", "old-", "old-", "sample-folder",
        ])
    }

    @Test("a mail address on a real domain is found, and one on a domain kept for examples is not")
    func mailAddressesAreJudged() {
        let text = """
            emily.parker@example.com, a.b+c@mail.example.org, x@example.net, y@shop.example, \
            someone@gmail.com, z@example.com.evil.net, w@examples.com, "$@" ${list[@]} @MainActor
            """

        #expect(Self.realMailAddresses(in: text) == ["someone@gmail.com", "z@example.com.evil.net", "w@examples.com"])
    }

    @Test("the done file deleted before the ready file is written passes, and any other order or a missing step fails")
    func stopOrderIsRead() {
        let good = """
            if manager.fileExists(atPath: done.path) { try manager.removeItem(at: done) }
            try Data(udid.utf8).write(to: ready, options: .atomic)
            try manager.removeItem(at: ready)
            """
        let late = """
            try Data(udid.utf8).write(to: ready, options: .atomic)
            try manager.removeItem(at: done)
            """
        let commented = """
            // try manager.removeItem(at: done)
            try Data(udid.utf8).write(to: ready, options: .atomic)
            """
        let unwritten = "try manager.removeItem(at: done)\n"

        #expect(Self.stopOrderProblem(in: good) == nil)
        #expect(Self.stopOrderProblem(in: late) != nil)
        #expect(Self.stopOrderProblem(in: commented) != nil)
        #expect(Self.stopOrderProblem(in: unwritten) != nil)
    }

    @Test("the walk's section runs from its heading to the next heading of its level, outside fenced code")
    func sectionIsRead() {
        let markdown = """
            # CI
            ## The screen walk
            Run it.
            ```
            ## Not a heading
            ```
            ### Reading the result
            Look.
            ## Merging
            Other.
            """

        #expect(Self.walkSection(of: markdown) == "Run it.\n```\n## Not a heading\n```\n### Reading the result\nLook.")
        #expect(Self.walkSection(of: "# CI\nNo walk.\n").isEmpty)
    }
}
