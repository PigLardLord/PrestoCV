import Foundation
import Testing

// MARK: - Workflow Pins Tests

/// The GitHub Actions workflows run code from other repositories (`uses:`). A tag such as `@v4` can be moved to other code
/// by whoever controls that repository; a full commit hash cannot. The workflows also hold the repository's token. So every
/// action is pinned to a commit, the token is read-only unless a job asks for more, and no workflow is started by an event
/// that a fork controls and that runs with the repository's secrets.
@Suite("The workflows")
struct WorkflowPinsTests {

    /// The value of each `uses:` line, with its line number.
    struct Use: Equatable, CustomStringConvertible {
        let line: Int
        let value: String

        var description: String { "line \(line): \(value)" }
    }

    static func uses(in text: String) -> [Use] {
        text.split(separator: "\n", omittingEmptySubsequences: false).enumerated().compactMap { index, line in
            guard let match = line.firstMatch(of: /^\s*(?:-\s+)?uses:\s*["']?([^"'\s#]+)/) else { return nil }
            return Use(line: index + 1, value: String(match.1))
        }
    }

    /// Whether a `uses:` value is pinned: an action of this repository (`./…`), or `owner/repo[/path]@<40 hex digits>`.
    static func isPinned(_ value: String) -> Bool {
        value.hasPrefix("./") || value.wholeMatch(of: /[A-Za-z0-9_.-]+\/[A-Za-z0-9_.\/-]+@[0-9a-f]{40}/) != nil
    }

    /// The triggers that run a workflow with the repository's token and secrets on code or text a fork controls.
    static let forkTriggers = ["pull_request_target", "workflow_run", "issue_comment"]

    static func triggers(in text: String) -> [String] {
        forkTriggers.filter { text.range(of: $0) != nil }
    }

    static func workflows() throws -> [String] {
        try Repository.trackedFiles().filter {
            $0.hasPrefix(".github/workflows/") && ($0.hasSuffix(".yml") || $0.hasSuffix(".yaml"))
        }
    }

    // MARK: Readers

    @Test("The reader takes every uses line, in a list item or not, quoted or not, without its comment")
    func readerTakesEveryUse() {
        let text = """
        steps:
          - uses: actions/checkout@v4
          - name: Cache
            uses: "actions/cache@0057852bfaa89a56745cba8c7296529d2fc39830" # v4.3.0
          - uses: ./local-action
        """
        #expect(Self.uses(in: text) == [
            Use(line: 2, value: "actions/checkout@v4"),
            Use(line: 4, value: "actions/cache@0057852bfaa89a56745cba8c7296529d2fc39830"),
            Use(line: 5, value: "./local-action"),
        ])
    }

    @Test("Only a full commit hash or a local action is pinned", arguments: [
        ("actions/checkout@11d5960a326750d5838078e36cf38b85af677262", true),
        ("github/codeql-action/init@11d5960a326750d5838078e36cf38b85af677262", true),
        ("./local-action", true),
        ("actions/checkout@v4", false),
        ("actions/checkout@v4.4.0", false),
        ("actions/checkout@main", false),
        ("actions/checkout@11d5960a", false),
        ("actions/checkout@11D5960A326750D5838078E36CF38B85AF677262", false),
        ("docker://alpine:3", false),
    ])
    func pinnedForms(value: String, expected: Bool) {
        #expect(Self.isPinned(value) == expected)
    }

    // MARK: The repository

    @Test("Every action of every workflow is pinned to a commit")
    func everyActionIsPinned() throws {
        let workflows = try Self.workflows()
        #expect(workflows.contains(".github/workflows/ci.yml"))
        var loose: [String] = []
        for workflow in workflows {
            let uses = Self.uses(in: try Repository.text(workflow))
            loose += uses.filter { !Self.isPinned($0.value) }.map { "\(workflow) \($0)" }
        }
        #expect(loose.isEmpty, "not pinned to a commit: \(loose)")
    }

    @Test("Every workflow gives its jobs a read-only token unless it says otherwise, at its top level")
    func everyWorkflowLimitsItsToken() throws {
        for workflow in try Self.workflows() {
            let text = try Repository.text(workflow)
            #expect(text.contains(/(?m)^permissions:\s*\n\s+contents:\s*read\s*$/), "\(workflow)")
        }
    }

    @Test("No workflow starts on an event that a fork controls")
    func noWorkflowRunsOnAForkEvent() throws {
        for workflow in try Self.workflows() {
            let found = Self.triggers(in: try Repository.text(workflow))
            #expect(found.isEmpty, "\(workflow) starts on \(found)")
        }
    }
}
