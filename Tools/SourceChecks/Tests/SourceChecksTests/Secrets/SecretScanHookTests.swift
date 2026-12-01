import Foundation
import Testing

/// The two scripts that put the secret scan in front of every commit (ADR 0041): `Tools/SourceChecks/pre-commit.sh`, which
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
}
