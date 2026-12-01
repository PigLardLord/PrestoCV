import Foundation
import Testing

/// The two scripts that put the secret scan in front of every commit made with `git commit` (ADR 0041): `Tools/SourceChecks/pre-commit.sh`, which
/// builds and runs `secret-scan --staged`, and the drop-in `.githooks/pre-commit.d/secret-scan`, which the repository's
/// pre-commit hook calls.
@Suite("Secret scan hook")
struct SecretScanHookTests {
    private static let script = "Tools/SourceChecks/pre-commit.sh"
    private static let dropIn = ".githooks/pre-commit.d/secret-scan"

    @Test("both scripts are recorded in the repository as executable", arguments: [script, dropIn])
    func scriptIsExecutable(path: String) throws {
        let listing = try #require(TargetBranch.git(["ls-files", "--stage", "--", path], in: Repository.root))
        #expect(String(decoding: listing, as: UTF8.self).hasPrefix("100755 "), "\(path) is not tracked as executable")
    }

    // MARK: The drop-in

    /// A scratch repository holding a copy of the drop-in and, unless `script` is nil, a scan script with that text and
    /// the permissions `mode`.
    private static func repository(withScript script: String?, mode: Int16 = 0o755) throws -> ScratchRepository {
        let scratch = try ScratchRepository()
        try scratch.write(dropIn, try Data(contentsOf: Repository.root.appendingPathComponent(dropIn)))
        if let script {
            try scratch.write(Self.script, script)
            try FileManager.default.setAttributes(
                [.posixPermissions: NSNumber(value: mode)],
                ofItemAtPath: scratch.folder.appendingPathComponent(Self.script).path
            )
        }
        return scratch
    }

    @Test("on a branch without the scan, the drop-in skips it and lets the commit go on")
    func missingScriptIsSkipped() throws {
        let scratch = try Self.repository(withScript: nil)
        defer { scratch.remove() }

        let result = try scratch.run(["bash", Self.dropIn])
        #expect(result.status == 0)
        #expect(result.errors.contains("skipped"))
    }

    @Test("a scan script that cannot run refuses the commit and says the check did not run")
    func scriptWithoutExecuteBitFails() throws {
        let scratch = try Self.repository(withScript: "#!/usr/bin/env bash\nexit 0\n", mode: 0o644)
        defer { scratch.remove() }

        let result = try scratch.run(["bash", Self.dropIn])
        #expect(result.status == 1)
        #expect(result.errors.contains("did NOT run"))
    }

    @Test("the drop-in ends with the scan's status and passes on what it says")
    func scanStatusIsPassedOn() throws {
        let scratch = try Self.repository(withScript: "#!/usr/bin/env bash\necho \"scan says no\" >&2\nexit 7\n")
        defer { scratch.remove() }

        let result = try scratch.run(["bash", Self.dropIn])
        #expect(result.status == 7)
        #expect(result.errors == "scan says no\n")
    }

    // MARK: The scan script

    /// A scratch repository holding a copy of the scan script, and a folder beside it with a stand-in `swift` that prints
    /// that folder as the build's bin path and ends with `buildStatus` when asked to build, and a stand-in `secret-scan`
    /// that says it ran and ends with 7. The returned `PATH` puts the stand-ins first.
    private static func scriptRepository(buildStatus: Int32) throws -> (scratch: ScratchRepository, path: String) {
        let scratch = try ScratchRepository()
        try scratch.write(script, try Data(contentsOf: Repository.root.appendingPathComponent(script)))
        let stubs = scratch.outside("stubs")
        try FileManager.default.createDirectory(at: stubs, withIntermediateDirectories: true)
        let swift = """
            #!/usr/bin/env bash
            case " $* " in
              *" --show-bin-path "*) echo "\(stubs.path)" ;;
              *) [ \(buildStatus) -eq 0 ] || echo "the build failed" >&2; exit \(buildStatus) ;;
            esac

            """
        let scan = "#!/usr/bin/env bash\necho \"the scan ran\" >&2\nexit 7\n"
        for (name, text) in [("swift", swift), ("secret-scan", scan)] {
            let file = stubs.appendingPathComponent(name)
            try Data(text.utf8).write(to: file)
            try FileManager.default.setAttributes([.posixPermissions: NSNumber(value: Int16(0o755))], ofItemAtPath: file.path)
        }
        return (scratch, "\(stubs.path):\(scratch.environment["PATH"] ?? "/usr/bin:/bin")")
    }

    @Test("the scan script runs the scan it built and ends with its status")
    func scriptRunsTheBuiltScan() throws {
        let (scratch, path) = try Self.scriptRepository(buildStatus: 0)
        defer { scratch.remove() }

        let result = try scratch.run(["bash", Self.script], adding: ["PATH": path])
        #expect(result.status == 7)
        #expect(result.errors.contains("the scan ran"))
    }

    @Test("a failed build stops the scan script before any scan runs")
    func failedBuildStopsTheScript() throws {
        let (scratch, path) = try Self.scriptRepository(buildStatus: 1)
        defer { scratch.remove() }

        let result = try scratch.run(["bash", Self.script], adding: ["PATH": path])
        #expect(result.status != 0)
        #expect(result.errors.contains("the build failed"))
        #expect(!result.errors.contains("the scan ran"), "the script went on after the failed build")
    }
}
