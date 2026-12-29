import Foundation
import Testing

/// The app that signs the phrase bank makes no network request (ADR 0048, section 8). Foundation reads a site as easily
/// as a file, so these checks do not look for the ways to the network: they hold the names of others that the code uses
/// to closed lists, and what may read an address to one adapter. A name that is not on its list fails here, and is
/// added only when it cannot reach another device or run other code.
@Suite("The app that signs the phrase bank: no network")
struct SigningAppNetworkTests {
    typealias App = SigningAppTests

    // MARK: What the app links

    /// The local packages whose targets the app may link.
    static let packages = ["PhraseBankSigner/BankSigning", "TradeCVs"]

    /// The targets the app links, with those they depend on, and what no manifest says.
    static func linked() throws -> (targets: [PackageManifests.Target], unread: [String]) {
        let tracked = Set(try Repository.trackedFiles())
        let manifests = try PackageManifests(packages: packages, isFile: { tracked.contains($0) }, read: {
            try Repository.text($0 + "/Package.swift")
        })
        let start = ["BankSigning", "BankSigningPhone", "BankSigningPresentation"].map {
            PackageManifests.ProductReference(name: $0, package: packages[0])
        }
        let walk = manifests.reached(from: start)
        return (walk.targets, manifests.unreadable + walk.unresolved.map { "\($0.package)/\($0.name)" })
    }

    /// Every Swift file of the app and of the targets it links.
    static func sources() throws -> [(path: String, source: SwiftCode)] {
        let folders = [App.app] + (try linked().targets.map { $0.folder + "/" })
        let files = try Repository.trackedFiles().filter { path in folders.contains { path.hasPrefix($0) } }
        return try files.map { ($0, SwiftCode(try Repository.text($0))) }
    }

    @Test("Every target that the app links is read, and holds Swift alone")
    func linkedTargets() throws {
        let linked = try Self.linked()
        #expect(linked.unread == [])
        #expect(linked.targets.map(\.folder) == [
            "PhraseBankSigner/BankSigning/Sources/BankSigning",
            "PhraseBankSigner/BankSigning/Sources/BankSigningPhone",
            "PhraseBankSigner/BankSigning/Sources/BankSigningPresentation",
            "TradeCVs/Sources/PhraseBankUpdates", "TradeCVs/Sources/TradeCVs",
        ])
        let files = try Self.sources().map(\.path)
        for target in linked.targets {
            #expect(files.contains { $0.hasPrefix(target.folder + "/") }, "\(target.folder) is not read")
        }
        #expect(files.filter { !$0.hasSuffix(".swift") } == [])
    }

    // MARK: The names of others

    /// The types and the constants of others that the code may name. None of them opens a connection, shows a page,
    /// opens another app or finds code by its name.
    private static let types: Set<String> = [
        "Any", "App", "Array", "Bool", "CFDictionary", "CFString", "CFTypeRef", "CancellationError",
        "CaseIterable", "Character", "ClosedRange", "CocoaError", "Codable", "CodingKey", "Context", "Data",
        "Date", "Decodable", "Decoder", "DecodingError", "Dictionary", "ECDSASignature", "EmptyView",
        "Encodable", "Encoder", "EncodingError", "Equatable", "Error", "FileHandle", "FileManager",
        "Hashable", "Int", "Int32", "JSONDecoder", "JSONEncoder", "Key", "KeyedDecodingContainer",
        "LAContext", "LAError", "MainActor", "NSError", "Never", "O_RDONLY", "Observable", "P256",
        "PrivateKey", "PublicKey", "RawRepresentable", "Result", "SHA256", "Scalar", "Scene",
        "SecAccessControlCreateWithFlags", "SecItemAdd", "SecItemCopyMatching", "SecItemUpdate",
        "SecureEnclave", "Self", "Sendable", "Sequence", "Set", "Signing", "State", "String", "Substring",
        "Task", "TimeInterval", "Type", "UInt32", "UInt64", "UInt8", "URL", "UTF8", "Unicode", "Void",
        "WindowGroup",
    ]

    /// The functions of others that the code may call by their bare name, and the words of the language that may stand
    /// before a parenthesis.
    private static let functions: Set<String> = [
        "contains", "decode", "fsync", "max", "repeatElement", "stride", "zip",
        "case", "for", "guard", "in", "init", "private", "return", "switch", "throws",
    ]

    /// What the code names and does not declare: its types, wherever they stand, and the functions called by their bare
    /// name, each with the file.
    static func namesOfOthers(
        in sources: [(path: String, source: SwiftCode)]
    ) -> (types: [String: String], functions: [String: String]) {
        let code = sources.map { source in
            // An import and its condition are the import check's.
            (path: source.path, text: source.source.skeleton.joined(separator: "\n")
                .replacing(/canImport\s*\(\s*\w+\s*\)/, with: "").replacing(/\bimport[ \t]+[\w. ]+/, with: ""))
        }
        func names(_ pattern: Regex<(Substring, Substring)>, in text: String) -> Set<String> {
            Set(text.matches(of: pattern.wordBoundaryKind(.simple)).map { String($0.1) })
        }
        let all = code.map(\.text).joined(separator: "\n")
        let ownTypes = names(
            /\b(?:struct|class|enum|protocol|actor|typealias|associatedtype)\s+([A-Z]\w*)/, in: all)
        let ownFunctions = names(/\bfunc\s+(\w+)/, in: all)
        var types: [String: String] = [:], functions: [String: String] = [:]
        for (path, text) in code {
            let generic = names(/<\s*([A-Z]\w*)\s*:/, in: text)
            for name in names(/\b([A-Z]\w*)/, in: text)
            where !ownTypes.contains(name) && !generic.contains(name) { types[name] = path }
            // A value of the file that is called, and a case that is declared or matched, are its own.
            let values = names(/\b(?:let|var|case)\s+(\w+)/, in: text)
                .union(names(
                    /(\w+)\s*:\s*(?:@\w+\s+)*\([^()]*\)\s*(?:async\s*)?(?:throws\s*(?:\([^()]*\)\s*)?)?->/,
                    in: text))
            for name in names(/(?:^|[^.\w@#])([a-z_]\w*)(?=\s*\()/, in: text)
            where !ownFunctions.contains(name) && !values.contains(name) { functions[name] = path }
        }
        return (types, functions)
    }

    // MARK: What reads an address

    /// The text of each place that opens a file, by the file it is in. The folder's addresses start from the two of
    /// `SignerComposition`; the picked file's comes from outside, so its adapter refuses one that is no file's.
    private static let openings = [
        App.sources + "BankSigningPhone/PickedFiles.swift": ["FileHandle(forReadingFrom: file)"],
        App.sources + "BankSigningPhone/SignedFileFolder.swift": [
            "FileHandle(forWritingTo: partial)", "FileHandle(forReadingFrom: url(name))",
        ],
    ]

    /// Where the code makes an address, and from what: only these two, which are folders of the phone.
    private static let addresses = [
        App.app + "SignerComposition.swift": ["URL.applicationSupportDirectory", "URL.temporaryDirectory"],
    ]

    /// Each place of a file that could read an address, but for the ones listed.
    static func readers(in text: String, of path: String) -> [String] {
        // By default `file.lines` is one word to a pattern.
        func all(_ pattern: Regex<Substring>) -> [String] {
            text.matches(of: pattern.wordBoundaryKind(.simple)).map { String($0.0) }
        }
        var problems: [String] = []
        let openings = all(/\bFileHandle\b(?:\s*\((?:[^()]|\([^()]*\))*\))?/)
        if openings != Self.openings[path] ?? [] { problems.append("opens \(openings)") }
        let addresses = all(/\bURL\s*(?:\.\s*\w+|\()/)
        if addresses != Self.addresses[path] ?? [] { problems.append("makes the addresses \(addresses)") }
        // `Data`, `String` and others read an address given as `contentsOf`; an array and a file handle take bytes so.
        problems += all(/[\w.]*\s*\(\s*contentsOf\s*:/).filter { !$0.contains(/\.(?:write|append)\s*\(/) }
        problems += all(/\.\s*resourceBytes\b|\bfor\s+(?:try\s+)?await\b|@_\w+/)
        // An address has `lines` too, read with `await`. The bank's own are read on values of these names.
        problems += all(/\b(?:await|async\s+let)\b(?:[^;{}\n]|\n\s*\.)*\.\s*lines\b(?!\s*\()/)
        for match in text.matches(of: /\.\s*lines\b(?!\s*\()/.wordBoundaryKind(.simple)) {
            let before = text[..<match.range.lowerBound].suffix(80)
            let isOwn = before.contains(
                /(?:(?:^|[^.\w])(?:file|trade|new\?|old\?)|\\\.trade|\\|:\s*|\bcase\s+)$/)
            if !isOwn { problems.append(String(before.suffix(30)) + ".lines") }
        }
        return problems
    }

    /// Everything that the checks have against these files.
    static func problems(in sources: [(path: String, source: SwiftCode)]) -> [String] {
        let found = namesOfOthers(in: sources)
        return found.types.filter { !types.contains($0.key) }.map { "\($0.value) names \($0.key)" }
            + found.functions.filter { !functions.contains($0.key) }.map { "\($0.value) calls \($0.key)" }
            + sources.flatMap { file in
                readers(in: file.source.skeleton.joined(separator: "\n"), of: file.path).map { "\(file.path): \($0)" }
            }
    }

    @Test("The app and what it links read no address but the files listed, and name nothing that is not on the lists")
    func noNetwork() throws {
        let sources = try Self.sources()
        #expect(Self.problems(in: sources) == [])
        // A name that nothing uses any more leaves its list.
        let found = Self.namesOfOthers(in: sources)
        #expect(Self.types.subtracting(found.types.keys) == [])
        #expect(Self.functions.subtracting(found.functions.keys) == [])
        #expect(Set(Self.openings.keys).union(Self.addresses.keys).isSubset(of: Set(sources.map(\.path))))
    }

    /// The same files with a function more in one of them.
    private static func planting(_ code: String, in path: String) throws -> [(path: String, source: SwiftCode)] {
        let sources = try sources()
        try #require(sources.contains { $0.path == path })
        let text = try Repository.text(path)
        return sources.map { source in
            source.path == path
                ? (path, SwiftCode(text + "\nfunc planted(_ u: URL, _ file: URL) async throws {\n\(code)\n}\n"))
                : source
        }
    }

    @Test("Each way to the network is found, in the app and in what it links", arguments: [
        "_ = try await URLSession.shared.data(from: u)", "_ = Foundation.URLSession.shared",
        "typealias Web = URLSession", "_ = try Data(contentsOf: u)", "_ = try String (contentsOf: u)",
        "let b: Data = try .init(contentsOf: u)", "_ = try Data(\n contentsOf: u)", "_ = u.resourceBytes",
        "for try await line in u.lines { _ = line }", "_ = try await file.lines.first { _ in true }",
        "async let a = file.lines.first { _ in true }", "let l = file.lines\nfor try await a in l { _ = a }",
        "_ = u\n    .lines", "_ = FileHandle(forReadingAtPath: a)", "_ = try FileHandle(forReadingFrom: u)",
        "_ = URL(string: a)", "_ = URL.init(string: a)", "_ = InputStream(url: u)", "_ = XMLParser(contentsOf: u)",
        "_ = socket(AF_INET, 1, 0)", "_ = Darwin.connect(a, b, c)", "_ = max(getaddrinfo(a, b, c, d), 0)",
        "_ = dlsym(a, b)", "_ = NSClassFromString(a)", "@_silgen_name(\"socket\") func s() -> Int32",
        "_ = AsyncImage(url: u)", "_ = Link(a, destination: u)", "await UIApplication.shared.open(u)",
        "@Environment(\\.openURL) var open",
    ])
    func networkIsFound(_ code: String) throws {
        for path in [App.sources + "BankSigning/SigningDesk.swift", "TradeCVs/Sources/TradeCVs/PhraseBank.swift"] {
            #expect(try !Self.problems(in: Self.planting(code, in: path)).isEmpty)
        }
    }

    @Test("What the app does with its own files and lines is no way to the network", arguments: [
        "try handle.write(contentsOf: bytes)", "all.append(contentsOf: more)", "_ = trade.lines.count",
        "_ = new?.lines ?? []", "_ = trades.flatMap(\\.lines)", "_ = publication.lines(with: words)",
        "// URLSession.shared", "_ = \"URLSession\"",
    ])
    func ownReading(_ code: String) throws {
        for path in [App.sources + "BankSigning/SigningDesk.swift", "TradeCVs/Sources/TradeCVs/PhraseBank.swift"] {
            #expect(try Self.problems(in: Self.planting(code, in: path)) == [])
        }
    }

    @Test("The adapter of picked files opens nothing but a file")
    func pickedFiles() throws {
        let source = SwiftCode(try Repository.text(App.sources + "BankSigningPhone/PickedFiles.swift"))
        let body = try #require(source.member(startingWith: "func bytes(of file: URL"))
        let code = source.code[body].joined(separator: "\n")
        let refusal = try #require(code.firstRange(of: "guard file.isFileURL else { throw "))
        let use = try #require(code.firstRange(of: /file\.(?!isFileURL)|FileHandle/))
        #expect(refusal.upperBound < use.lowerBound)
        #expect(source.code.joined().components(separatedBy: "FileHandle").count == 2)
    }
}
