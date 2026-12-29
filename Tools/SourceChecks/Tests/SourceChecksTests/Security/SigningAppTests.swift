import Foundation
import Testing

/// The app that signs the phrase bank holds the key that every update of the coach's lines depends on. It imports only
/// what ADR 0048 lists (section 10), makes no network request (`SigningAppNetworkTests`), runs no code from outside and
/// no script when it is built (`SigningAppProjectTests`), and is in no release workflow; one Face ID signs one payload
/// (section 8).
@Suite("The app that signs the phrase bank")
struct SigningAppTests {
    static let app = "PhraseBankSigner/App/"
    static let sources = "PhraseBankSigner/BankSigning/Sources/"
    static let keyFile = sources + "BankSigningPhone/SecureEnclaveKey.swift"
    static let recordFile = sources + "BankSigningPhone/KeychainKeyRecord.swift"
    static let manifest = "PhraseBankSigner/BankSigning/Package.swift"
    static let project = "PhraseBankSigner/PhraseBankSigner.xcodeproj/project.xcproj"
    static let scheme = "PhraseBankSigner/PhraseBankSigner.xcodeproj/xcshareddata/xcschemes/PhraseBankSigner.xcscheme"

    /// The Swift files that the app is built from, those of TradeCVs that it links too, with their code: no comments,
    /// strings kept.
    static func code() throws -> [(path: String, code: String)] {
        try SigningAppNetworkTests.sources().map { ($0.path, $0.source.code.joined(separator: "\n")) }
    }

    @Test("The checks read the app's code")
    func readsTheCode() throws {
        let files = try Self.code().map(\.path)
        for file in [Self.keyFile, Self.recordFile, Self.app + "SignerComposition.swift",
                     Self.sources + "BankSigning/SigningDesk.swift", "TradeCVs/Sources/TradeCVs/PhraseBank.swift",
                     "TradeCVs/Sources/PhraseBankUpdates/SigningFile.swift"] {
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
    /// frameworks that reach the key in the adapters alone.
    static func allowed(in path: String) -> Set<String> {
        if path.hasPrefix("TradeCVs/Sources/TradeCVs/") { return ["Foundation"] }
        if path.hasPrefix("TradeCVs/") { return ["Foundation", "TradeCVs"] }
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

    @Test("The package depends on TradeCVs alone and runs nothing when it is built")
    func manifestIsClosed() throws {
        #expect(Self.problems(inManifest: try Repository.text(Self.manifest)) == [])
    }

    @Test("The app's folder holds only what these checks read")
    func noOtherFile() throws {
        let known = [Self.app, Self.sources, "PhraseBankSigner/BankSigning/Tests/"]
        let others = try Repository.trackedFiles().filter { path in
            path.hasPrefix("PhraseBankSigner/") && !(path.hasSuffix(".swift") && known.contains { path.hasPrefix($0) })
        }
        #expect(Set(others) == [
            Self.manifest, Self.project, Self.scheme, SigningAppProjectTests.workspace,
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

    @Test("Only the key's adapter reaches a private key")
    func oneAdapter() throws {
        for (path, code) in try Self.code() where path != Self.keyFile {
            #expect(Self.keyNames(in: code).isEmpty, "\(path)")
        }
    }

    // MARK: One signature, and an item that stays on the phone

    /// The names of the keychain that each file may use. No other file uses any.
    private static let keychainNames: [String: Set<String>] = [
        keyFile: ["kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly", "SecAccessControlCreateWithFlags"],
        recordFile: [
            "kSecClass", "kSecClassGenericPassword", "kSecAttrService", "kSecAttrAccount", "kSecAttrSynchronizable",
            "kSecUseDataProtectionKeychain", "kSecReturnData", "kSecMatchLimit", "kSecMatchLimitOne", "kSecValueData",
            "kSecAttrAccessible", "kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly", "errSecSuccess",
            "errSecItemNotFound", "SecItemCopyMatching", "SecItemUpdate", "SecItemAdd",
        ],
    ]

    /// What an expression in ICU's form finds, in order.
    private static func matches(of pattern: String, in code: String) throws -> [String] {
        let found = try NSRegularExpression(pattern: pattern)
        return found.matches(in: code, range: NSRange(code.startIndex..., in: code)).compactMap { match in
            Range(match.range, in: code).map { String(code[$0]) }
        }
    }

    /// Each use of what signs: the desk asks its custody once to make a key and once to sign, the key's adapter asks
    /// the Secure Enclave once, and one custody is made.
    private static let signingUses: [String: [String]] = [
        sources + "BankSigning/SigningDesk.swift": ["custody.makeKey(", "custody.signature("],
        keyFile: ["key.signature("], app + "SignerComposition.swift": ["SecureEnclaveKey("],
    ]

    /// What the files have against one item for this phone alone and one call that signs. An attribute of the keychain
    /// has a raw name too (`"sync"`), and a query takes any text, so the record's file holds no text but its own.
    static func problems(inKeychainAndSigning files: [(path: String, code: String)]) throws -> [String] {
        try files.flatMap { path, code in
            var problems: [String] = []
            let names = Set(code.matches(of: /\b(?:k|err)?Sec[A-Z]\w*/.wordBoundaryKind(.simple)).map { String($0.0) })
                .subtracting(["SecureEnclave", "SecureEnclaveKey", "Security"])
            if names != keychainNames[path] ?? [] {
                problems.append("keychain names \(names.symmetricDifference(keychainNames[path] ?? []).sorted())")
            }
            if path == recordFile {
                if code.matches(of: /kSecAttrSynchronizable/).count != 1
                    || !code.contains("kSecAttrSynchronizable: false,") {
                    problems.append("an item that may leave the phone")
                }
                if code.matches(of: /kSecAttrAccessible\b/.wordBoundaryKind(.simple)).count != 1
                    || !code.contains("[kSecAttrAccessible] = kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly\n") {
                    problems.append("an item there without a passcode")
                }
                let texts = code.matches(of: /"[^"\n]*"/).map { String($0.0) }
                if texts != [#""signing-key""#] { problems.append("texts \(texts)") }
            }
            // A call, and a custody or a signing function handed on without one.
            let uses = [
                #"\bcustody\s*\.\s*\w+\s*\(?|[\w)\]]+\s*\.\s*signature\s*\("#,
                #"\bSecureEnclaveKey\s*\(|\bkey\s*\.\s*signature\b"#,
            ].joined(separator: "|")
            let found = try matches(of: uses, in: code)
            if found != signingUses[path] ?? [] { problems.append("signs with \(found)") }
            return problems.map { "\(path): \($0)" }
        }
    }

    @Test("The item is on this phone alone, while it has a passcode, and one call of the app signs")
    func keychainAndSigning() throws {
        let problems = try Self.problems(inKeychainAndSigning: Self.code())
        #expect(problems == [])
    }

    private static let desk = sources + "BankSigning/SigningDesk.swift"
    private static let envelope = "let envelope = try message"
    private static let account = #"kSecAttrAccount: "signing-key","#
    private static let load = "query[kSecReturnData] = true"
    private static let start = "public init() {}"

    @Test("An item that may leave the phone, however written, and a second call that signs are found", arguments: [
        (recordFile, "kSecAttrSynchronizable: false,", "kSecAttrSynchronizable: true,"),
        (recordFile, "kSecAttrSynchronizable: false,", ""),
        (recordFile, load, load + "\nquery[kSecAttrSynchronizable] = true"),
        (recordFile, load, load + "\nquery[kSecAttrSynchronizable] = kCFBooleanTrue"),
        (recordFile, load, load + "\nquery.updateValue(true, forKey: kSecAttrSynchronizable)"),
        (recordFile, load, load + "\nquery[\"sync\" as CFString] = true"),
        (recordFile, load, load + "\nquery[kSecAttrAccessGroup] = group"),
        (recordFile, load, load + "\nquery[kSecAttrAccessible] = kSecAttrAccessibleAlways"),
        (recordFile, account, account + #" "sy\("nc")" as CFString: true,"#),
        (app + "PinnedRecoveryKey.swift", "return nil", "SecItemDelete([:] as CFDictionary)\nreturn nil"),
        (desk, envelope, "_ = try await custody.signature(of: a, by: b, reason: c)\n\(envelope)"),
        (desk, envelope, "let more = custody.signature\n\(envelope)"),
        (desk, envelope, "let more = self.custody\n_ = more.signature(of: a, by: b)\n\(envelope)"),
        (keyFile, start, "\(start)\nfunc more(_ key: K) throws { _ = try key.signature(for: a) }"),
        (keyFile, start, "\(start)\nfunc more(_ key: K) { let sign = key.signature }"),
        (app + "PinnedRecoveryKey.swift", "return nil", "_ = SecureEnclaveKey()\nreturn nil"),
    ] as [(String, String, String)])
    func keychainReader(_ path: String, _ old: String, _ new: String) throws {
        let text = try Repository.text(path)
        try #require(text.contains(old))
        let changed = SwiftCode(text.replacingOccurrences(of: old, with: new)).code.joined(separator: "\n")
        let files = try Self.code().map { $0.path == path ? (path, changed) : $0 }
        let problems = try Self.problems(inKeychainAndSigning: files)
        #expect(!problems.isEmpty)
    }
}
