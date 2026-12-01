import Foundation
@testable import SecretScan
import Testing

/// What `secret-scan --staged` reads from git, and what it reports, in throwaway repositories.
@Suite("Secret scan of the staged changes")
struct StagedChangesTests {
    private static func secret(_ rule: SecretRule) throws -> String {
        try #require(SecretSamples.secrets.first { $0.rule == rule }).text
    }

    private static func staged(_ scratch: ScratchRepository, adding extra: [String: String] = [:]) throws -> [StagedFile] {
        try StagedChanges.files(in: scratch.folder, environment: scratch.environment.merging(extra) { $1 })
    }

    // MARK: What is read

    @Test("the contents in the index are read, not the file in the working tree")
    func readsTheIndex() throws {
        let scratch = try ScratchRepository()
        defer { scratch.remove() }
        let key = try Self.secret(.gitHubToken)
        try scratch.write("Config.swift", key)
        try scratch.git("add", "Config.swift")
        try scratch.write("Config.swift", "let token = ProcessInfo.processInfo.environment[\"TOKEN\"]")

        #expect(try Self.staged(scratch) == [StagedFile(path: "Config.swift", contents: Data(key.utf8))])
    }

    @Test("a secret only in the working tree is not read")
    func ignoresTheWorkingTree() throws {
        let scratch = try ScratchRepository()
        defer { scratch.remove() }
        try scratch.write("Config.swift", "let token = \"\"")
        try scratch.git("add", "Config.swift")
        try scratch.write("Config.swift", try Self.secret(.gitHubToken))

        #expect(try Self.staged(scratch) == [StagedFile(path: "Config.swift", contents: Data("let token = \"\"".utf8))])
    }

    @Test("the index named in GIT_INDEX_FILE is read, as in `git commit <paths>`")
    func readsTheIndexGitNames() throws {
        let scratch = try ScratchRepository()
        defer { scratch.remove() }
        let other = scratch.outside("other-index").path
        try scratch.write("a.txt", "a")
        try scratch.git("add", "a.txt", adding: ["GIT_INDEX_FILE": other])

        #expect(try Self.staged(scratch).isEmpty)
        #expect(try Self.staged(scratch, adding: ["GIT_INDEX_FILE": other]).map(\.path) == ["a.txt"])
    }

    @Test("after a commit only the added and changed files are read, not a deleted one")
    func readsAddedAndChangedFiles() throws {
        let scratch = try ScratchRepository()
        defer { scratch.remove() }
        for name in ["kept.txt", "changed.txt", "deleted.txt"] { try scratch.write(name, "first") }
        try scratch.git("add", ".")
        try scratch.git("commit", "-q", "-m", "First")
        try scratch.write("changed.txt", "second")
        try scratch.write("added.txt", "new")
        try scratch.git("add", "changed.txt", "added.txt")
        try scratch.git("rm", "-q", "deleted.txt")

        #expect(try Self.staged(scratch) == [
            StagedFile(path: "added.txt", contents: Data("new".utf8)),
            StagedFile(path: "changed.txt", contents: Data("second".utf8)),
        ])
    }

    @Test("a renamed file is read under its new path")
    func readsARenamedFile() throws {
        let scratch = try ScratchRepository()
        defer { scratch.remove() }
        try scratch.write("before.txt", "text")
        try scratch.git("add", ".")
        try scratch.git("commit", "-q", "-m", "First")
        try scratch.git("mv", "before.txt", "after.env")

        #expect(try Self.staged(scratch).map(\.path) == ["after.env"])
    }

    @Test("a path with spaces and letters outside ASCII is read as it is")
    func keepsUnusualPaths() throws {
        let scratch = try ScratchRepository()
        defer { scratch.remove() }
        let path = "Mappa con spazi/città ü\tñ.txt"
        try scratch.write(path, "text")
        try scratch.git("add", ".")

        #expect(try Self.staged(scratch) == [StagedFile(path: path, contents: Data("text".utf8))])
    }

    @Test("an empty file is read with no contents, and a submodule is left out")
    func readsEmptyFilesAndSkipsSubmodules() throws {
        let scratch = try ScratchRepository()
        defer { scratch.remove() }
        try scratch.write("empty.txt", Data())
        try scratch.git("add", "empty.txt")
        try scratch.git("update-index", "--add", "--cacheinfo", "160000,\(String(repeating: "1", count: 40)),module")

        #expect(try scratch.git("ls-files", "--stage", "module").hasPrefix("160000 "))
        #expect(try Self.staged(scratch) == [StagedFile(path: "empty.txt", contents: Data())])
    }

    @Test("nothing staged reads nothing")
    func readsNothing() throws {
        let scratch = try ScratchRepository()
        defer { scratch.remove() }
        try scratch.write("untracked.txt", try Self.secret(.slackToken))

        #expect(try Self.staged(scratch).isEmpty)
    }

    // MARK: The report

    @Test("staged changes with no secret pass in silence")
    func cleanChangesPass() throws {
        let scratch = try ScratchRepository()
        defer { scratch.remove() }
        try scratch.write("README.md", "Keep keys in the secret store: secret://store/key")
        try scratch.git("add", ".")

        let report = SecretScanCommand.report(arguments: ["--staged"], in: scratch.folder, environment: scratch.environment)
        #expect(report == SecretScanCommand.Report(status: 0, lines: []))
    }

    @Test("a staged secret refuses the commit, names the file and the kind, and says what to do")
    func secretRefusesTheCommit() throws {
        let scratch = try ScratchRepository()
        defer { scratch.remove() }
        let key = try Self.secret(.awsAccessKey)
        try scratch.write("Sources/Upload.swift", key)
        try scratch.write(".env", "MODE=debug")
        try scratch.git("add", ".")

        let report = SecretScanCommand.report(arguments: ["--staged"], in: scratch.folder, environment: scratch.environment)
        #expect(report.status == 1)
        #expect(Array(report.lines.prefix(2)) == [
            "secret-scan: .env: \(SecretRule.environmentFile.summary)",
            "secret-scan: Sources/Upload.swift: \(SecretRule.awsAccessKey.summary)",
        ])
        #expect(report.lines.count == 6)
        #expect(report.lines[2].contains("ADR 0041"))
        #expect(report.lines.contains { $0.contains("git restore --staged -- <path>") })
        #expect(!report.lines.contains { $0.contains(key) })
    }

    @Test("a call with other arguments is refused with the usage", arguments: [[], ["--staged", "x"], ["--all"]])
    func otherArgumentsAreRefused(arguments: [String]) throws {
        let scratch = try ScratchRepository()
        defer { scratch.remove() }

        let report = SecretScanCommand.report(arguments: arguments, in: scratch.folder, environment: scratch.environment)
        #expect(report.status == 2)
        #expect(report.lines.count == 1)
        #expect(report.lines.first?.hasPrefix("usage: secret-scan --staged") == true)
    }

    @Test("outside a repository the check fails and says it did not run")
    func outsideARepositoryFails() throws {
        let scratch = try ScratchRepository(initialized: false)
        defer { scratch.remove() }

        let report = SecretScanCommand.report(arguments: ["--staged"], in: scratch.folder, environment: scratch.environment)
        #expect(report.status == 2)
        #expect(report.lines.count == 1)
        #expect(report.lines.first?.contains("the check did NOT run") == true)
    }
}
