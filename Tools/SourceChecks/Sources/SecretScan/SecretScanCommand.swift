import Foundation

/// `secret-scan --staged`: the check the pre-commit hook runs on the files a commit would record ([ADR 0041]).
///
/// It exits 0 when they hold no secret, 1 when one does, and 2 when it is called wrongly or cannot read git, because a
/// check that cannot run must not pass in silence.
///
/// [ADR 0041]: docs/architecture/adr/0041-keep-secrets-out-of-the-repository.md
public enum SecretScanCommand {
    public struct Report: Equatable, Sendable {
        public let status: Int32
        /// Lines for the standard error: the hook shows them when it refuses a commit.
        public let lines: [String]
    }

    public static func report(
        arguments: [String],
        in directory: URL,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Report {
        guard arguments == ["--staged"] else {
            return Report(status: 2, lines: ["usage: secret-scan --staged (run from the repository, as the pre-commit hook does)"])
        }
        let files: [StagedFile]
        do {
            files = try StagedChanges.files(in: directory, environment: environment)
        } catch {
            return Report(status: 2, lines: ["secret-scan: cannot read the staged changes, so the check did NOT run: \(error)"])
        }
        let findings = files.flatMap { SecretScan.findings(path: $0.path, contents: $0.contents) }
        guard !findings.isEmpty else { return Report(status: 0, lines: []) }
        return Report(
            status: 1,
            lines: findings.map { "secret-scan: \($0)" } + [
                "secret-scan: the repository is public, so this commit is refused (ADR 0041).",
                "secret-scan: take each file above out of the commit with `git restore --staged -- <path>`,",
                "secret-scan: keep the value outside the repository (a secret store, an environment variable of the build),",
                "secret-scan: and commit again.",
            ]
        )
    }
}
