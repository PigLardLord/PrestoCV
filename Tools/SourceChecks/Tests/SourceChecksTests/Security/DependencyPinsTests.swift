import Foundation
import Testing

// MARK: - Dependency Pins Tests

/// Code from outside the repository runs in the build and, in the app, on every person's device. The app and its packages
/// depend on no package from outside; the developer tools depend on the few listed here, each pinned to one revision in a
/// `Package.resolved` that is in the repository. A new dependency, or a new version of one, changes this list: the change
/// is in the security areas (docs/maintainers/security-areas.txt), so it gets a security review before it merges.
@Suite("Dependencies from outside the repository")
struct DependencyPinsTests {

    /// A package from outside, the one version and revision the repository allows, and the manifests that may use it.
    struct Allowed: Equatable {
        let url: String
        let version: String
        let revision: String
        let manifests: Set<String>
    }

    static let allowed = [
        Allowed(
            url: "https://github.com/swiftlang/swift-syntax.git",
            version: "603.0.2",
            revision: "79e4b74a295b6eb74a8b585e3a39d29e70c1dbd1",
            manifests: ["Tools/ArchitectureCheck/Package.swift", "Prototypes/ADRValidation/checker/Package.swift"]
        ),
        // Apple's CryptoKit for Linux, with which the phrase bank's tool verifies and hashes (ADR 0048, section 8).
        Allowed(
            url: "https://github.com/apple/swift-crypto.git",
            version: "4.5.2",
            revision: "da9d28d69ebe3894b18376c8f2395c2f37b8448f",
            manifests: ["Tools/PhraseBankTool/Package.swift"]
        ),
        // swift-crypto's own dependency: no manifest of the repository names it.
        Allowed(
            url: "https://github.com/apple/swift-asn1.git",
            version: "1.7.2",
            revision: "d9a5b37470adc940d22c3bcd5ca6953a516b727f",
            manifests: []
        ),
    ]

    /// Whether a file is a package manifest: `Package.swift`, or one for a tools version, `Package@swift-6.0.swift`.
    static func isManifest(_ path: String) -> Bool {
        let name = path.split(separator: "/").last.map(String.init) ?? path
        return name == "Package.swift" || name.wholeMatch(of: /Package@swift-[0-9.]+\.swift/) != nil
    }

    /// The argument text of each `.package(` call of a manifest, up to its closing parenthesis. `PackageManifests` reads
    /// the manifests of the packages the apps link and refuses every remote form; this reader takes every manifest of the
    /// repository, the developer tools' too, and keeps the URL that the allowed list is checked against. A `.package(` in
    /// a comment or a string is read as a call, and a call that holds another (an unclosed one in a comment) is refused:
    /// a false failure, never a pass.
    static func packageCalls(in text: String) -> [String] {
        var calls: [String] = []
        var rest = text[...]
        while let start = rest.firstMatch(of: /\.package\s*\(/)?.range {
            var depth = 1
            var index = start.upperBound
            while index < rest.endIndex, depth > 0 {
                if rest[index] == "(" { depth += 1 } else if rest[index] == ")" { depth -= 1 }
                index = rest.index(after: index)
            }
            calls.append(String(rest[start.upperBound..<rest.index(before: index)]))
            rest = rest[index...]
        }
        return calls
    }

    /// What one `.package(` call depends on: a folder of the repository, or a URL; nil for any other form (a registry
    /// identifier, a URL built at run time), which the test refuses.
    enum Source: Equatable {
        case path
        case url(String)
    }

    static func source(of call: String) -> Source? {
        if call.contains(/\.package\s*\(/) { return nil }
        if call.contains(/^\s*(name:\s*"[^"]*",\s*)?path:\s*"/) { return .path }
        if let match = call.firstMatch(of: /^\s*(?:name:\s*"[^"]*",\s*)?url:\s*"([^"\\]+)"/) { return .url(String(match.1)) }
        return nil
    }

    /// A pin of a `Package.resolved`: where it comes from, its version and its revision.
    struct Pin: Equatable {
        let location: String
        let version: String?
        let revision: String?
    }

    static func pins(in data: Data) throws -> [Pin] {
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let pins = try #require(root["pins"] as? [[String: Any]])
        return pins.map { pin in
            let state = pin["state"] as? [String: Any] ?? [:]
            return Pin(
                location: pin["location"] as? String ?? "",
                version: state["version"] as? String,
                revision: state["revision"] as? String
            )
        }
    }

    // MARK: Readers

    @Test("The reader takes each package call whole, nested parentheses included")
    func readerTakesEachCall() {
        let text = """
        dependencies: [
            .package(path: "../DiagnosticLogging"),
            .package(url: "https://example.com/a.git", .upToNextMajor(from: "1.0.0")),
            .package (url: "https://example.com/b.git", from: "2.0.0"),
        ],
        """
        #expect(Self.packageCalls(in: text) == [
            #"path: "../DiagnosticLogging""#,
            #"url: "https://example.com/a.git", .upToNextMajor(from: "1.0.0")"#,
            #"url: "https://example.com/b.git", from: "2.0.0""#,
        ])
    }

    @Test("A manifest is Package.swift or one for a tools version, anywhere in the repository", arguments: [
        ("Package.swift", true),
        ("Tools/SourceChecks/Package.swift", true),
        ("PrestoCVApp/Package@swift-6.0.swift", true),
        ("Package@swift-5.swift", true),
        ("PrestoCVApp/Package.resolved", false),
        ("Docs/MyPackage.swift", false),
    ])
    func manifestNames(path: String, expected: Bool) {
        #expect(Self.isManifest(path) == expected)
    }

    @Test("A folder, a URL, and any other form, which is refused", arguments: [
        (#"path: "../DiagnosticLogging""#, Source.path),
        (#"name: "Core", path: "../PrestoCVCore""#, Source.path),
        (#"url: "https://example.com/a.git", from: "1.0.0""#, Source.url("https://example.com/a.git")),
        (#"name: "A", url: "https://example.com/a.git", exact: "1.0.0""#, Source.url("https://example.com/a.git")),
        (#"id: "scope.name", from: "1.0.0""#, nil),
        (#"url: base + "/a.git", from: "1.0.0""#, nil),
        ("path: \"../Old\"\n        .package(url: \"https://example.com/b.git\", from: \"1.0.0\"", nil),
    ] as [(String, Source?)])
    func sourceOfACall(call: String, expected: Source?) {
        #expect(Self.source(of: call) == expected)
    }

    // MARK: The repository

    @Test("Every package from outside is an allowed one, in a manifest allowed to use it")
    func everyRemotePackageIsAllowed() throws {
        let manifests = try Repository.trackedFiles().filter(Self.isManifest)
        #expect(manifests.contains("PrestoCVApp/Package.swift"))
        var problems: [String] = []
        for manifest in manifests {
            for call in Self.packageCalls(in: try Repository.text(manifest)) {
                switch Self.source(of: call) {
                case .path:
                    continue
                case .url(let url):
                    let allowed = Self.allowed.first { $0.url == url }
                    if allowed?.manifests.contains(manifest) != true {
                        problems.append("\(manifest): \(url) is not an allowed dependency of this manifest")
                    }
                case nil:
                    problems.append("\(manifest): a dependency the check cannot read: .package(\(call))")
                }
            }
        }
        #expect(problems.isEmpty, "\(problems)")
    }

    @Test("Every manifest that uses a package from outside has its Package.resolved in the repository")
    func remotePackagesArePinnedInTheRepository() throws {
        let files = Set(try Repository.trackedFiles())
        let users = Set(Self.allowed.flatMap(\.manifests))
        let missing = users.filter { files.contains($0) }.filter { manifest in
            !files.contains(String(manifest.dropLast("Package.swift".count)) + "Package.resolved")
        }
        #expect(missing.isEmpty, "no Package.resolved beside \(missing.sorted())")
    }

    @Test("Every pin of every Package.resolved is the allowed version at the allowed revision")
    func everyPinIsTheAllowedRevision() throws {
        let resolved = try Repository.trackedFiles().filter { $0 == "Package.resolved" || $0.hasSuffix("/Package.resolved") }
        #expect(!resolved.isEmpty)
        var problems: [String] = []
        for file in resolved {
            for pin in try Self.pins(in: Data(try Repository.text(file).utf8)) {
                guard let allowed = Self.allowed.first(where: { $0.url == pin.location }) else {
                    problems.append("\(file): \(pin.location) is not an allowed dependency")
                    continue
                }
                if pin.version != allowed.version || pin.revision != allowed.revision {
                    problems.append("\(file): \(pin.location) is at \(pin.version ?? "-") \(pin.revision ?? "-")")
                }
            }
        }
        #expect(problems.isEmpty, "\(problems)")
    }

    @Test("Each allowed revision is a full commit hash, and each allowed manifest exists")
    func allowedEntriesAreWellFormed() throws {
        let files = Set(try Repository.trackedFiles())
        for entry in Self.allowed {
            #expect(entry.revision.wholeMatch(of: /[0-9a-f]{40}/) != nil, "\(entry.url)")
            #expect(entry.url.hasPrefix("https://"), "\(entry.url)")
            #expect(entry.manifests.isSubset(of: files), "\(entry.manifests.subtracting(files))")
        }
    }

    @Test("The app's project file names no address outside the repository, so it can reference no package from there")
    func projectFileHasNoRemotePackage() throws {
        let project = try Repository.text("PrestoCV.xcodeproj/project.xcproj")
        for word in ["XCRemoteSwiftPackageReference", "repositoryURL", "https://", "http://", "git@"] {
            #expect(!project.contains(word), "the project file holds \(word): a package from outside needs a review and this check")
        }
    }
}
