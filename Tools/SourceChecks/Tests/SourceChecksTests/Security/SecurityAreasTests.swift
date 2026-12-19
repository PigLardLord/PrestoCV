import Foundation
import Testing

// MARK: - Security Areas Tests

/// `docs/maintainers/security-areas.txt` lists the paths whose changes get a security review before they merge
/// (docs/maintainers/reviews.md, "Security check before every merge"). The maintainer's merge step reads it from main.
/// These tests keep the list from going stale: a pattern that no longer matches any file would let a moved module merge
/// without the review, in silence.
@Suite("The security areas")
struct SecurityAreasTests {

    static let listPath = "docs/maintainers/security-areas.txt"

    /// The patterns of a list: one per line, blank lines and `#` comments left out, surrounding spaces trimmed.
    static func patterns(in text: String) -> [String] {
        text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
    }

    /// Whether a pattern matches a path: `*` stands for any characters, `/` included; every other character stands for
    /// itself. The merge step matches the same way.
    static func matches(_ pattern: String, _ path: String) -> Bool {
        let parts = pattern.split(separator: "*", omittingEmptySubsequences: false).map(String.init)
        guard parts.count > 1 else { return pattern == path }
        guard path.hasPrefix(parts[0]), path.hasSuffix(parts[parts.count - 1]),
              path.count >= parts[0].count + parts[parts.count - 1].count else { return false }
        var rest = path.dropFirst(parts[0].count).dropLast(parts[parts.count - 1].count)
        for part in parts.dropFirst().dropLast() where !part.isEmpty {
            guard let found = rest.range(of: part) else { return false }
            rest = rest[found.upperBound...]
        }
        return true
    }

    // MARK: Matching

    @Test("A star stands for any characters, slashes included, and the rest stands for itself", arguments: [
        ("PrestoCVCore/Sources/BoundedZip/*", "PrestoCVCore/Sources/BoundedZip/Inflater.swift", true),
        ("PrestoCVCore/Sources/BoundedZip/*", "PrestoCVCore/Sources/BoundedZip/Deep/Inner.swift", true),
        ("PrestoCVCore/Sources/BoundedZip/*", "PrestoCVCore/Sources/BoundedZipTestSupport/A.swift", false),
        ("*Package.swift", "Package.swift", true),
        ("*Package.swift", "Tools/SourceChecks/Package.swift", true),
        ("*Package.swift", "Tools/SourceChecks/Package.swift.orig", false),
        ("PrestoCVNext/Platform/*FileImporter.swift", "PrestoCVNext/Platform/PDFFileImporter.swift", true),
        ("PrestoCVNext/Platform/*FileImporter.swift", "PrestoCVNext/Platform/PDFFileImporterTests.swift", false),
        ("docs/architecture/adr/0041-*", "docs/architecture/adr/0041-keep-secrets-out-of-the-repository.md", true),
        ("SECURITY.md", "SECURITY.md", true),
        ("SECURITY.md", "docs/SECURITY.md", false),
        ("a*b*c", "abc", true),
        ("a*b*c", "ac", false),
        ("a*a", "a", false),
    ])
    func starMatching(pattern: String, path: String, expected: Bool) {
        #expect(Self.matches(pattern, path) == expected)
    }

    @Test("Blank lines and comments are no patterns")
    func readerSkipsCommentsAndBlankLines() {
        let text = "# a comment\n\nA/*\n  B.swift  \n# another\n"
        #expect(Self.patterns(in: text) == ["A/*", "B.swift"])
    }

    // MARK: The repository's list

    @Test("Every pattern of the list matches at least one file of the repository")
    func everyPatternMatchesAFile() throws {
        let files = try Repository.trackedFiles()
        let patterns = Self.patterns(in: try Repository.text(Self.listPath))
        #expect(!patterns.isEmpty)
        let stale = patterns.filter { pattern in !files.contains { Self.matches(pattern, $0) } }
        #expect(stale.isEmpty, "these patterns match no file: \(stale)")
    }

    @Test("The list covers itself, the review policy, the dependencies, the workflows, the hooks, these tests and their file reader", arguments: [
        listPath,
        "docs/maintainers/reviews.md",
        "SECURITY.md",
        "PrestoCVApp/Package.swift",
        "Tools/ArchitectureCheck/Package.resolved",
        ".github/workflows/ci.yml",
        ".githooks/pre-push.d/gitleaks",
        "Tools/SourceChecks/Tests/SourceChecksTests/Security/SecurityAreasTests.swift",
        "Tools/SourceChecks/Tests/SourceChecksTests/Repository.swift",
    ])
    func listCoversItsOwnGuards(path: String) throws {
        let patterns = Self.patterns(in: try Repository.text(Self.listPath))
        #expect(patterns.contains { Self.matches($0, path) }, "\(path) is in no security area")
    }

    @Test("Every manifest, Package.resolved, workflow, hook, checker file and security check is in an area")
    func everyGuardFileIsCovered() throws {
        let patterns = Self.patterns(in: try Repository.text(Self.listPath))
        let guarded = try Repository.trackedFiles().filter { path in
            DependencyPinsTests.isManifest(path) || path.hasSuffix("/Package.resolved") || path == "Package.resolved"
                || path.hasPrefix(".github/") || path.hasPrefix(".githooks/") || path.hasPrefix("Tools/ArchitectureCheck/")
                || path.hasPrefix("Tools/SourceChecks/Tests/SourceChecksTests/Security/")
        }
        #expect(guarded.contains("PrestoCVApp/Package.swift") && guarded.contains(".github/workflows/ci.yml"))
        let uncovered = guarded.filter { path in !patterns.contains { Self.matches($0, path) } }
        #expect(uncovered.isEmpty, "in no security area: \(uncovered)")
    }

    @Test("The review policy names the list")
    func reviewPolicyNamesTheList() throws {
        let policy = try Repository.text("docs/maintainers/reviews.md")
        #expect(policy.contains("security-areas.txt"))
    }
}
