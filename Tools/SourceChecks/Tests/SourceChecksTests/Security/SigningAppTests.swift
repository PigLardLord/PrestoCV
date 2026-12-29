import Foundation
import Testing

/// The app that signs the phrase bank holds the key that every update of the coach's lines depends on. It imports only
/// what ADR 0048 lists (section 10), makes no network request, runs no code from outside and no script when it is
/// built, and is in no release workflow; one Face ID signs one payload (section 8).
@Suite("The app that signs the phrase bank")
struct SigningAppTests {
    static let app = "PhraseBankSigner/App/"
    static let sources = "PhraseBankSigner/BankSigning/Sources/"
    static let keyFile = sources + "BankSigningPhone/SecureEnclaveKey.swift"
    static let recordFile = sources + "BankSigningPhone/KeychainKeyRecord.swift"
    static let manifest = "PhraseBankSigner/BankSigning/Package.swift"
    static let project = "PhraseBankSigner/PhraseBankSigner.xcodeproj/project.xcproj"
    static let scheme = "PhraseBankSigner/PhraseBankSigner.xcodeproj/xcshareddata/xcschemes/PhraseBankSigner.xcscheme"
    static let bundle = "com.PigLardLord.prestocv.phrasebanksigner"

    /// The Swift files that the app is built from, with their code: no comments, strings kept.
    static func code() throws -> [(path: String, code: String)] {
        let files = try Repository.trackedFiles().filter {
            $0.hasSuffix(".swift") && ($0.hasPrefix(app) || $0.hasPrefix(sources))
        }
        return try files.map { ($0, SwiftCode(try Repository.text($0)).code.joined(separator: "\n")) }
    }

    @Test("The checks read the app's code")
    func readsTheCode() throws {
        let files = try Self.code().map(\.path)
        for file in [Self.keyFile, Self.recordFile, Self.app + "SignerComposition.swift",
                     Self.sources + "BankSigning/SigningDesk.swift"] {
            #expect(files.contains(file), "\(file) is not read")
        }
    }

    // MARK: What it imports

    /// Every module that a file imports, whatever stands before or after the name.
    static func imports(in code: String) -> [String] {
        code.matches(of: /\bimport\s+(?:(?:struct|class|enum|protocol|func|var|let|typealias|actor)\s+)?([A-Za-z_]\w*)/)
            .map { String($0.1) }
    }

    /// What a file may import: the domains and Foundation everywhere, SwiftUI in the app's folder alone, and the
    /// frameworks that reach the key in the adapters alone. Security is not in the ADR's table, and section 8 needs it:
    /// the keychain and the access control of the key have no other API.
    static func allowed(in path: String) -> Set<String> {
        let domains: Set = ["Foundation", "TradeCVs", "PhraseBankUpdates", "BankSigning"]
        if path.hasPrefix(app) { return domains.union(["SwiftUI", "BankSigningPresentation", "BankSigningPhone"]) }
        if path.hasPrefix(sources + "BankSigningPhone/") {
            return domains.union(["CryptoKit", "LocalAuthentication", "Security"])
        }
        if path.hasPrefix(sources + "BankSigningPresentation/") { return domains.union(["Observation"]) }
        return domains.subtracting(["BankSigning"])
    }

    @Test("An import is read in each of its forms", arguments: [
        ("import Network", ["Network"]), ("@preconcurrency import WebKit", ["WebKit"]),
        ("internal import struct Foundation.URL", ["Foundation"]),
        ("import  CryptoKit; import Security", ["CryptoKit", "Security"]),
        ("let important = 1", []),
    ] as [(String, [String])])
    func importReader(_ code: String, _ modules: [String]) {
        #expect(Self.imports(in: code) == modules)
    }

    @Test("Every file imports only what its folder may")
    func importsAreAllowed() throws {
        #expect(!Self.allowed(in: Self.sources + "BankSigning/SigningDesk.swift").contains("CryptoKit"))
        for (path, code) in try Self.code() {
            let extra = Set(Self.imports(in: code)).subtracting(Self.allowed(in: path))
            #expect(extra.isEmpty, "\(path) imports \(extra.sorted())")
        }
    }

    // MARK: No network

    /// The names by which Foundation, SwiftUI or C reach the network, another app or the web, the readers of Foundation
    /// that take the address of a site as well as a file, and the ways to call what no name shows.
    private static let networkNames = [
        #"URLSession|URLRequest|URLConnection|URLProtocol|NWConnection|NetService|SocketPort|getaddrinfo"#,
        #"CFSocket|CFStream|CFReadStream|CFWriteStream|CFHTTP|getStreamsTo|InputStream|OutputStream|\bsocket\s*\("#,
        #"AsyncImage|openURL|\bLink\s*\(|\.open\s*\(|https?:"#,
        #"(?:Data|String|XMLParser|Dictionary|Array)\s*\(\s*contentsOf|\.(?:resourceBytes|lines)\b(?!\s*\()"#,
        #"dlopen|dlsym|NSClassFromString|@_silgen_name"#,
    ].joined(separator: "|")

    static func network(in code: String) throws -> [String] {
        let names = try NSRegularExpression(pattern: networkNames)
        return names.matches(in: code, range: NSRange(code.startIndex..., in: code)).compactMap { match in
            Range(match.range, in: code).map { String(code[$0]) }
        }
    }

    @Test("Each way to the network is found, and the app's own reading of files is none", arguments: [
        ("URLSession.shared.data(from: u)", true), ("Data(contentsOf: file)", true), ("String (contentsOf: u)", true),
        ("for try await line in url.lines {", true), ("let b = url.resourceBytes", true), ("AsyncImage(url: u)", true),
        ("Link(\"a\", destination: u)", true), ("UIApplication.shared.open(u)", true), ("socket(AF_INET, 1, 0)", true),
        ("Stream.getStreamsToHost(withName: h)", true), ("URL(string: \"https://a.it\")", true),
        ("dlsym(handle, name)", true), ("InputStream(url: u)", true),
        ("FileHandle(forReadingFrom: file)", false), ("try handle.write(contentsOf: bytes)", false),
        ("files.bytes(of: name, limit: 1)", false), ("changes.lines(with: words)", false),
    ])
    func networkReader(_ code: String, _ isFound: Bool) throws {
        let found = try Self.network(in: code)
        #expect(!found.isEmpty == isFound)
    }

    @Test("No file reaches the network")
    func noNetwork() throws {
        for (path, code) in try Self.code() {
            // The lines of a file of the bank, and of what it changes, are values of the app.
            let own = code.replacing(/\b(?:file|new)\??\.lines\b/.wordBoundaryKind(.simple), with: "")
            let found = try Self.network(in: own)
            #expect(found.isEmpty, "\(path): \(found)")
        }
    }

    // MARK: How it is built

    /// What a manifest has that this package may not: a dependency other than TradeCVs, a plugin, a macro, a binary, a
    /// flag, or a file read or a variable of the machine.
    static func problems(inManifest text: String) -> [String] {
        let code = SwiftCode(text).code.joined(separator: "\n")
        let calls = DependencyPinsTests.packageCalls(in: code)
        var problems = calls == [#"path: "../../TradeCVs""#] ? [] : ["depends on \(calls)"]
        problems += code.matches(of: /plugin|macro|binaryTarget|systemLibrary|unsafeFlags|(?:linker|swift|c)Settings/)
            .map { String($0.0) }
        problems += code.matches(of: /Context\.|import\s+(?!PackageDescription\b)\w+/).map { String($0.0) }
        return problems
    }

    @Test("A manifest with anything from outside, or that runs something, is found", arguments: [
        #".package(path: "../../TradeCVs"), .package(url: "https://a.it/b.git", exact: "1.0.0")"#,
        #".package(path: "../../TradeCVs"), .package(path: "../../CVPDFExporter")"#,
        #".package(path: "../../TradeCVs"), plugins: [.plugin(name: "a")]"#,
        #".package(path: "../../TradeCVs"), .binaryTarget(name: "a", path: "a")"#,
        "import Foundation\n.package(path: \"../../TradeCVs\")", "",
    ])
    func manifestReader(_ text: String) {
        #expect(!Self.problems(inManifest: text).isEmpty)
    }

    /// The parts of the project file that say how the app is built.
    private struct Project: Decodable {
        struct Package: Decodable, Equatable { let kind: String, path: String? }
        struct File: Decodable { let kind: String?, path: String }
        struct Target: Decodable {
            let name: String
            /// Only phases given by name: one with settings of its own, as a script has, does not decode.
            let buildPhases: [String]
            let dependencies: [String]?

            enum CodingKeys: String, CodingKey {
                case name, dependencies, buildPhases = "build-phases"
            }
        }

        let packages: [Package]
        let files: [File]
        let targets: [Target]
    }

    static func problems(inProject text: String) -> [String] {
        let decoder = JSONDecoder()
        decoder.allowsJSON5 = true
        let project: Project
        do {
            project = try decoder.decode(Project.self, from: Data(text.utf8))
        } catch {
            return ["does not read: \(error)"]
        }
        var problems: [String] = []
        if project.packages != [Project.Package(kind: "local", path: "BankSigning")] {
            problems.append("packages \(project.packages)")
        }
        if project.files.map(\.path) != ["BankSigning", "App", "<PRODUCTS>/PhraseBankSigner.app"] {
            problems.append("files \(project.files.map(\.path))")
        }
        if project.targets.map(\.name) != ["PhraseBankSigner"] {
            problems.append("targets \(project.targets.map(\.name))")
        }
        for target in project.targets {
            let extra = Set(target.buildPhases).subtracting(["compile-sources", "frameworks", "resources"])
            if !extra.isEmpty || target.dependencies != nil { problems.append("\(target.name) runs \(extra.sorted())") }
        }
        problems += text.matches(of: /build-rule|plugin|\.xcconfig|OTHER_[A-Z_]*FLAGS|-load/.ignoresCase())
            .map { String($0.0) }
        // The one setting that names scripts is the one that shuts them in.
        if text.matches(of: /script(?!ion)/.ignoresCase()).count != 1
            || !text.contains(#""ENABLE_USER_SCRIPT_SANDBOXING": "YES""#) {
            problems.append("a script")
        }
        if text.matches(of: /"PRODUCT_BUNDLE_IDENTIFIER[^"]*": "([^"]*)"/).map({ String($0.1) }) != [bundle] {
            problems.append("bundle id")
        }
        return problems
    }

    @Test("The project builds the app's folder and its package, with no script and a bundle id of its own")
    func projectIsClosed() throws {
        let text = try Repository.text(Self.project)
        #expect(Self.problems(inProject: text) == [])
        #expect(Self.problems(inManifest: try Repository.text(Self.manifest)) == [])
        #expect(try !Repository.text("PrestoCV.xcodeproj/project.xcproj").contains(Self.bundle))
    }

    @Test("A project with a script, a package or a file from elsewhere, or PrestoCV's bundle id, is found", arguments: [
        ("\"compile-sources\",", "\"compile-sources\", { \"kind\": \"shell-script\", \"script\": \"id\" },"),
        ("\"compile-sources\",", "\"compile-sources\", \"run\","),
        ("\"path\": \"BankSigning\",\n    },",
         "\"path\": \"BankSigning\",\n    }, { \"kind\": \"local\", \"path\": \"../PrestoCVApp\" },"),
        ("{ \"path\": \"BankSigning\" },", "{ \"path\": \"BankSigning\" }, { \"path\": \"../PrestoCV/Info.plist\" },"),
        (".phrasebanksigner\"", "\""),
        ("\"ENABLE_USER_SCRIPT_SANDBOXING\": \"YES\"", "\"ENABLE_USER_SCRIPT_SANDBOXING\": \"NO\""),
        ("\"SWIFT_VERSION\"", "\"OTHER_SWIFT_FLAGS\": \"-load-plugin\", \"SWIFT_VERSION\""),
    ])
    func projectReader(_ old: String, _ new: String) throws {
        let text = try Repository.text(Self.project)
        #expect(text.contains(old))
        #expect(!Self.problems(inProject: text.replacingOccurrences(of: old, with: new)).isEmpty)
    }

    @Test("The scheme runs nothing before or after a step")
    func schemeRunsNothing() throws {
        let scheme = try Repository.text(Self.scheme)
        #expect(scheme.contains("PhraseBankSigner.app"))
        #expect(scheme.firstMatch(of: /PreActions|PostActions|ExecutionAction|ActionContent|TestPlan/) == nil)
    }

    @Test("The app's folder holds only what these checks read")
    func noOtherFile() throws {
        let known = [Self.app, Self.sources, "PhraseBankSigner/BankSigning/Tests/"]
        let others = try Repository.trackedFiles().filter { path in
            path.hasPrefix("PhraseBankSigner/") && !(path.hasSuffix(".swift") && known.contains { path.hasPrefix($0) })
        }
        #expect(Set(others) == [
            Self.manifest, Self.project, Self.scheme,
            "PhraseBankSigner/PhraseBankSigner.xcodeproj/project.xcworkspace/contents.xcworkspacedata",
        ])
    }

    @Test("No release workflow, test plan or project of PrestoCV names it")
    func notReleased() throws {
        let folders = [
            "ci_scripts/", ".github/", "TestPlans/", "PrestoCV.xcodeproj/", "Tools/Release/", "PrestoCVApp/",
            "TradeCVs/",
        ]
        let kinds = ["sh", "yml", "yaml", "xctestplan", "xcproj", "xcscheme", "swift", "json"]
        let files = try Repository.trackedFiles().filter { path in
            folders.contains { path.hasPrefix($0) } && kinds.contains((path as NSString).pathExtension)
        }
        #expect(files.contains("ci_scripts/ci_post_xcodebuild.sh"))
        #expect(files.contains("PrestoCV.xcodeproj/project.xcproj"))
        for file in files {
            let text = try Repository.text(file)
            #expect(!text.contains(/PhraseBankSigner|phrasebanksigner|BankSigning/), "\(file) names it")
        }
    }

    // MARK: The key and the approval

    /// What the key's adapter has against section 8: one Face ID signs one payload, and only the face enrolled when the
    /// key was made signs.
    static func problems(inKeyAdapter text: String) -> [String] {
        let source = SwiftCode(text), code = source.code.joined(separator: "\n")
        var problems: [String] = []
        func body(_ header: String) -> String {
            source.member(startingWith: header).map { source.code[$0].joined(separator: "\n") } ?? ""
        }
        let make = body("func makeKey("), sign = body("func signature(")
        let context = "let context = LAContext()"
        let used = [context, "authenticationContext: context", "context.invalidate()"]
        if !used.allSatisfy({ sign.contains($0) }) {
            problems.append("a signature without a context of its own")
        }
        let made = (make + sign).matches(of: /LAContext\(\)/).count
        if code.matches(of: /LAContext/).count != made {
            problems.append("a context kept outside a call")
        }
        if sign.matches(of: /\.signature\s*\(/).count != 1 { problems.append("not one signature for a call") }
        if !make.contains("[.privateKeyUsage, .biometryCurrentSet]") || !make.contains("accessControl: access") {
            problems.append("the key's access")
        }
        problems += code
            .matches(of: /AllowableReuseDuration|interactionNotAllowed|devicePasscode|userPresence|biometryAny|\.or\b/)
            .map { String($0.0) }
        problems += code.replacingOccurrences(of: "SecureEnclave.P256", with: "")
            .matches(of: /deviceOwnerAuthentication\b|P256\.Signing\.PrivateKey/).map { String($0.0) }
        return problems
    }

    @Test("The key's adapter makes a context for each signature, and a key that only the enrolled face uses")
    func keyAdapter() throws {
        #expect(Self.problems(inKeyAdapter: try Repository.text(Self.keyFile)) == [])
    }

    @Test("An adapter that would let one face sign twice, or something else than the face sign, is found", arguments: [
        ("public init() {}", "public init() {}\n    private static let shared = LAContext()"),
        ("context.localizedReason = reason", "context.touchIDAuthenticationAllowableReuseDuration = 60"),
        ("authenticationContext: context", "authenticationContext: Self.shared"),
        (".biometryCurrentSet", ".biometryAny"), (".biometryCurrentSet", ".userPresence"),
        (", .biometryCurrentSet", ""), ("accessControl: access", "compactRepresentable: true"),
        ("return try key.signature(for: message)",
         "_ = try key.signature(for: message)\n return try key.signature(for: message)"),
        ("try SecureEnclave.P256.Signing.PrivateKey(accessControl: access)", "P256.Signing.PrivateKey()"),
    ])
    func keyAdapterReader(_ old: String, _ new: String) throws {
        let text = try Repository.text(Self.keyFile)
        #expect(text.contains(old))
        #expect(!Self.problems(inKeyAdapter: text.replacingOccurrences(of: old, with: new)).isEmpty)
    }

    /// The names by which code reaches a private key or a face check: only the key's adapter has them.
    static func keyNames(in code: String) -> [String] {
        code.matches(of: /PrivateKey\s*\(|SecureEnclave\.|LAContext|SecKey|SecAccessControl/).map { String($0.0) }
    }

    @Test("Each way to a private key is found, and the app's own names are none", arguments: [
        ("P256.Signing.PrivateKey()", true), ("SecureEnclave.isAvailable", true), ("LAContext()", true),
        ("SecKeyCreateRandomKey(a, nil)", true), ("MadeKey(privateKey: a, publicKey: b)", false),
        ("SecureEnclaveKey()", false),
    ])
    func keyNamesReader(_ code: String, _ isFound: Bool) {
        #expect(!Self.keyNames(in: code).isEmpty == isFound)
    }

    @Test("Only the key's adapter reaches a private key, and every item and key is for this phone with a passcode")
    func oneAdapter() throws {
        for (path, code) in try Self.code() where path != Self.keyFile {
            #expect(Self.keyNames(in: code).isEmpty, "\(path)")
        }
        for (path, code) in try Self.code() {
            let classes = Set(code.matches(of: /kSecAttrAccessible[A-Z]\w*/).map { String($0.0) })
            let isStore = path == Self.keyFile || path == Self.recordFile
            #expect(classes == (isStore ? ["kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly"] : []), "\(path)")
            #expect(!code.contains(/kSecAttrSynchronizable:(?!\s*false\b)/), "\(path)")
        }
        let record = SwiftCode(try Repository.text(Self.recordFile)).code.joined(separator: "\n")
        #expect(record.contains("kSecAttrSynchronizable: false"))
    }
}
