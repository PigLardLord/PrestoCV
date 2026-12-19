import Foundation
import Testing

// MARK: - Workflow Pins Tests

/// The GitHub Actions workflows run code from other repositories (`uses:`). A tag such as `@v4` can be moved to other code
/// by whoever controls that repository; a full commit hash cannot. The workflows also hold the repository's token. So every
/// action is pinned to a commit, the token is read-only at the top of every workflow (a job that needs more says so
/// itself), and a workflow starts only on the events listed here, none of which runs with the repository's secrets on code
/// or text that a fork controls. Each reader fails closed: a form it does not read is a failure, never a pass.
@Suite("The workflows")
struct WorkflowPinsTests {

    /// The value of each `uses:` key, with its line number.
    struct Use: Equatable, CustomStringConvertible {
        let line: Int
        let value: String

        var description: String { "line \(line): \(value.isEmpty ? "(no value on its line)" : value)" }
    }

    /// A line without its YAML comment, which starts at a `#` at the start of the line or after a space, outside quotes
    /// (a backslash escapes the next character inside double quotes). An apostrophe in a plain value opens a quote too,
    /// so a comment after it stays in the line: more is read, not less.
    static func withoutComment(_ line: Substring) -> Substring {
        var quote: Character?
        var escaped = false
        var previous: Character = " "
        for index in line.indices {
            let character = line[index]
            if escaped {
                escaped = false
            } else if let open = quote {
                if open == "\"" && character == "\\" { escaped = true } else if character == open { quote = nil }
            } else if character == "\"" || character == "'" {
                quote = character
            } else if character == "#", previous.isWhitespace {
                return line[..<index]
            }
            previous = character
        }
        return line
    }

    static func lines(of text: String) -> [Substring] {
        text.split(separator: "\n", omittingEmptySubsequences: false).map(withoutComment)
    }

    /// Every `uses:` key, quoted or not, in a block or a flow mapping, read from the whole line: a commented-out step is
    /// read too, so no quoting or comment can hide one. A value this cannot read (on the next line, say) is empty, and an
    /// empty value is not pinned.
    static func uses(in text: String) -> [Use] {
        text.split(separator: "\n", omittingEmptySubsequences: false).enumerated().compactMap { index, line in
            guard let key = line.firstMatch(of: /(?:^|[\s\{,])(?:uses|"uses"|'uses')\s*:/) else { return nil }
            let value = line[key.range.upperBound...].firstMatch(of: /^\s*["']?([^"'\s,\}]+)/).map { String($0.1) }
            return Use(line: index + 1, value: value ?? "")
        }
    }

    /// Every reference to an action or a workflow of another repository anywhere in a file, whatever key, quotes or
    /// comment hold it: any word with a `/` before an `@`, and any `docker://` image. This is the safe side of reading
    /// YAML by hand: no way of writing the key can hide a reference, and one in a comment must be pinned too. Only web
    /// addresses (`http://`, `https://`) are left out, which `uses:` does not take; a reference written with escapes in
    /// its own text is not found, and the workflows are a security area, so a review reads them.
    static func references(in text: String) -> [Use] {
        text.split(separator: "\n", omittingEmptySubsequences: false).enumerated().flatMap { index, line in
            line.matches(of: /[^\s"',{}\[\]@]*\/[^\s"',{}\[\]@]*@[^\s"',{}\[\]]*|docker:\/\/[^\s"',{}\[\]]*/)
                .map { String($0.0) }
                .filter { !$0.hasPrefix("https://") && !$0.hasPrefix("http://") }
                .map { Use(line: index + 1, value: $0) }
        }
    }

    /// Whether a `uses:` value is pinned: an action of this repository under `.github/` (`./.github/…`, whose own `uses:`
    /// this check reads too), or `owner/repo[/path]@<40 hex digits>`.
    static func isPinned(_ value: String) -> Bool {
        (value.hasPrefix("./.github/") && !value.contains("..")) || value.wholeMatch(of: /[A-Za-z0-9_.-]+\/[A-Za-z0-9_.\/-]+@[0-9a-f]{40}/) != nil
    }

    /// The scopes of a workflow's top-level `permissions:` and their levels (`*` for `read-all` and `write-all`); nil when
    /// it has none, or a form this does not read.
    static func topLevelPermissions(in text: String) -> [String: String]? {
        let lines = Self.lines(of: text)
        guard let start = lines.firstIndex(where: { $0.hasPrefix("permissions:") }) else { return nil }
        switch lines[start].dropFirst("permissions:".count).trimmingCharacters(in: .whitespaces) {
        case "": break
        case "{}": return [:]
        case "read-all": return ["*": "read"]
        case "write-all": return ["*": "write"]
        default: return nil
        }
        var scopes: [String: String] = [:]
        for line in lines[(start + 1)...] where !line.allSatisfy(\.isWhitespace) {
            guard line.first == " " else { break }
            guard let match = line.wholeMatch(of: /\s+([a-z-]+):\s*([a-z-]+)\s*/) else { return nil }
            scopes[String(match.1)] = String(match.2)
        }
        return scopes
    }

    /// The events a workflow may start on. A `pull_request` from a fork runs with a read-only token and no secrets; the
    /// events left out (`pull_request_target`, `workflow_run`, `issue_comment`, `issues`, `discussion` and the rest) run
    /// with the repository's token and secrets on code or text that anyone can write. Another event needs a review and a
    /// place here.
    static let allowedEvents: Set<String> = ["push", "pull_request", "workflow_dispatch", "schedule", "merge_group"]

    /// The events of a workflow's top-level `on:` (a name, a list, or a block of keys or list items); nil when it has
    /// none, or a form this does not read.
    static func events(in text: String) -> Set<String>? {
        let lines = Self.lines(of: text)
        let keys = ["on:", "\"on\":", "'on':"]
        guard let start = lines.firstIndex(where: { line in keys.contains { line.hasPrefix($0) } }),
              let colon = lines[start].firstIndex(of: ":")
        else { return nil }
        let inline = lines[start][lines[start].index(after: colon)...].trimmingCharacters(in: .whitespaces)
        if !inline.isEmpty {
            let list = inline.hasPrefix("[") && inline.hasSuffix("]") ? String(inline.dropFirst().dropLast()) : inline
            let names = list.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard names.allSatisfy({ $0.wholeMatch(of: /[a-z_]+/) != nil }) else { return nil }
            return Set(names)
        }
        var events: Set<String> = []
        var depth: Int?
        for line in lines[(start + 1)...] where !line.allSatisfy(\.isWhitespace) {
            guard line.first == " " else { break }
            let indent = line.prefix(while: { $0 == " " }).count
            if depth == nil { depth = indent }
            guard indent == depth else { continue }  // an event's own options
            guard let match = line.wholeMatch(of: /\s*(?:-\s*)?([a-z_]+)\s*(?::.*)?/) else { return nil }
            events.insert(String(match.1))
        }
        return events.isEmpty ? nil : events
    }

    /// The workflows, which hold `permissions:` and `on:`.
    static func workflows() throws -> [String] {
        try Repository.trackedFiles().filter {
            $0.hasPrefix(".github/workflows/") && ($0.hasSuffix(".yml") || $0.hasSuffix(".yaml"))
        }
    }

    /// Every file that can hold `uses:`: the workflows and any action of the repository under `.github/`.
    static func actionFiles() throws -> [String] {
        try Repository.trackedFiles().filter {
            $0.hasPrefix(".github/") && ($0.hasSuffix(".yml") || $0.hasSuffix(".yaml"))
        }
    }

    // MARK: Readers

    @Test("The reader takes every uses key, quoted or not, in a list item, a flow mapping or a comment")
    func readerTakesEveryUse() {
        let text = """
        steps:
          - uses: actions/checkout@v4
          - name: Cache
            uses: "actions/cache@0057852bfaa89a56745cba8c7296529d2fc39830" # v4.3.0
          - uses: ./.github/actions/build
          - {name: Flow, uses: actions/setup@v1, with: {x: 1}}
          # uses: actions/commented@v1
          - uses:
              actions/next-line@v1
          - "uses": actions/double@v1
          - {'uses': actions/single@v1}
          - {name: "Build #1", uses: actions/hash@v1} # a comment
          - {name: "a \\" # b", uses: actions/escaped@v1}
        """
        #expect(Self.uses(in: text) == [
            Use(line: 2, value: "actions/checkout@v4"),
            Use(line: 4, value: "actions/cache@0057852bfaa89a56745cba8c7296529d2fc39830"),
            Use(line: 5, value: "./.github/actions/build"),
            Use(line: 6, value: "actions/setup@v1"),
            Use(line: 7, value: "actions/commented@v1"),
            Use(line: 8, value: ""),
            Use(line: 10, value: "actions/double@v1"),
            Use(line: 11, value: "actions/single@v1"),
            Use(line: 12, value: "actions/hash@v1"),
            Use(line: 13, value: "actions/escaped@v1"),
        ])
    }

    @Test("Every reference to another repository's action is found, whatever key, quotes or comment hold it")
    func referencesAreFoundAnywhere() {
        let text = #"""
        steps: [uses: actions/flow@v1]
          - {"u\x73es": actions/escaped-key@v2}
          - uses: actions/checkout@11d5960a326750d5838078e36cf38b85af677262 # v4.4.0
          # was owner/old-action@main
          - run: echo "see https://example.com/a@b and git@github.com:x/y"
          - {"u\x73es": owner/repo/a+b@main}
          - {"u\x73es": owner/repo@+main}
          - uses: //owner/repo@v1
          - {"u\x73es": docker://alpine:3}
        """#
        #expect(Self.references(in: text) == [
            Use(line: 1, value: "actions/flow@v1"),
            Use(line: 2, value: "actions/escaped-key@v2"),
            Use(line: 3, value: "actions/checkout@11d5960a326750d5838078e36cf38b85af677262"),
            Use(line: 4, value: "owner/old-action@main"),
            Use(line: 6, value: "owner/repo/a+b@main"),
            Use(line: 7, value: "owner/repo@+main"),
            Use(line: 8, value: "//owner/repo@v1"),
            Use(line: 9, value: "docker://alpine:3"),
        ])
    }

    @Test("A comment starts at a # after a space and outside quotes, escapes included", arguments: [
        ("# all of it", ""),
        ("key: value # a comment", "key: value "),
        ("key: a#b", "key: a#b"),
        (#"name: "Build #1" # c"#, #"name: "Build #1" "#),
        (#"name: "a \" # b" # c"#, #"name: "a \" # b" "#),
        ("name: 'it''s # here' # c", "name: 'it''s # here' "),
    ])
    func commentStripping(line: String, expected: String) {
        #expect(String(Self.withoutComment(line[...])) == expected)
    }

    @Test("Only a full commit hash or a local action under .github is pinned", arguments: [
        ("actions/checkout@11d5960a326750d5838078e36cf38b85af677262", true),
        ("github/codeql-action/init@11d5960a326750d5838078e36cf38b85af677262", true),
        ("./.github/actions/build", true),
        ("./Tools/action", false),
        ("./.github/../Tools/action", false),
        ("./local-action", false),
        ("actions/checkout@v4", false),
        ("actions/checkout@v4.4.0", false),
        ("actions/checkout@main", false),
        ("actions/checkout@11d5960a", false),
        ("actions/checkout@11D5960A326750D5838078E36CF38B85AF677262", false),
        ("docker://alpine:3", false),
        ("", false),
    ])
    func pinnedForms(value: String, expected: Bool) {
        #expect(Self.isPinned(value) == expected)
    }

    @Test("The permissions reader takes the top-level block and its shorthands, and nothing else", arguments: [
        ("permissions:\n  contents: read # the checkout\njobs:\n  a:\n    permissions:\n      contents: write\n", ["contents": "read"]),
        ("permissions:\n  contents: read\n  pull-requests: write\njobs: {}\n", ["contents": "read", "pull-requests": "write"]),
        ("permissions: read-all\n", ["*": "read"]),
        ("permissions: write-all\n", ["*": "write"]),
        ("permissions: {}\n", [:]),
        ("permissions: {contents: write}\n", nil),
        ("jobs:\n  a:\n    permissions:\n      contents: read\n", nil),
    ] as [(String, [String: String]?)])
    func permissionsReader(text: String, expected: [String: String]?) {
        #expect(Self.topLevelPermissions(in: text) == expected)
    }

    @Test("The events reader takes a name, a list, a block of keys or of items, and not the words elsewhere", arguments: [
        ("on: push\n", ["push"]),
        ("on: [push, pull_request_target]\n", ["push", "pull_request_target"]),
        ("on:\n  workflow_dispatch:\n    inputs:\n      issues:\n        required: false\n  push:\n", ["workflow_dispatch", "push"]),
        ("on:\n  - push\n  - workflow_run\n", ["push", "workflow_run"]),
        ("# never pull_request_target\non:\n  push: # not issue_comment\njobs:\n  issue_comment:\n", ["push"]),
        ("\"on\": schedule\n", ["schedule"]),
        ("on: ${{ x }}\n", nil),
        ("jobs:\n  a:\n", nil),
    ] as [(String, Set<String>?)])
    func eventsReader(text: String, expected: Set<String>?) {
        #expect(Self.events(in: text) == expected)
    }

    // MARK: The repository

    @Test("Every action of every workflow and of every action file is pinned to a commit")
    func everyActionIsPinned() throws {
        let files = try Self.actionFiles()
        #expect(files.contains(".github/workflows/ci.yml"))
        var loose: [String] = []
        for file in files {
            let uses = Self.uses(in: try Repository.text(file))
            loose += uses.filter { !Self.isPinned($0.value) }.map { "\(file) \($0)" }
        }
        #expect(loose.isEmpty, "not pinned to a commit: \(loose)")
    }

    @Test("Every reference to another repository's action, anywhere in an action file, is pinned to a commit")
    func everyReferenceIsPinned() throws {
        var loose: [String] = []
        for file in try Self.actionFiles() {
            let references = Self.references(in: try Repository.text(file))
            loose += references.filter { !Self.isPinned($0.value) }.map { "\(file) \($0)" }
        }
        #expect(loose.isEmpty, "not pinned to a commit: \(loose)")
    }

    @Test("Every workflow gives its jobs a read-only token at its top level; a job that needs more says so itself")
    func everyWorkflowLimitsItsToken() throws {
        for workflow in try Self.workflows() {
            let scopes = Self.topLevelPermissions(in: try Repository.text(workflow))
            #expect(scopes != nil, "\(workflow) has no top-level permissions block this check reads")
            let wider = (scopes ?? [:]).filter { !["read", "none"].contains($0.value) }
            #expect(wider.isEmpty, "\(workflow) gives every job \(wider)")
        }
    }

    @Test("Every workflow starts only on the allowed events")
    func everyWorkflowStartsOnAllowedEvents() throws {
        for workflow in try Self.workflows() {
            let events = Self.events(in: try Repository.text(workflow))
            #expect(events != nil, "\(workflow) has no top-level on: this check reads")
            let other = (events ?? []).subtracting(Self.allowedEvents)
            #expect(other.isEmpty, "\(workflow) starts on \(other.sorted())")
        }
    }
}
