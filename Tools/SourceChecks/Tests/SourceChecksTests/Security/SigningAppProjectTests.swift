import Foundation
import Testing

/// How the app that signs the phrase bank is built (ADR 0048, section 8): from its own folder and its own package, with
/// no script, no flag, no property list or entitlements of its own, under one team and one bundle id. The project, its
/// scheme and its workspace hold only the keys and the values given here: a new one fails, and is added only when it
/// runs nothing and gives the app no more than it has.
@Suite("The app that signs the phrase bank: its project")
struct SigningAppProjectTests {
    static let project = SigningAppTests.project
    static let scheme = SigningAppTests.scheme
    static let workspace = "PhraseBankSigner/PhraseBankSigner.xcodeproj/project.xcworkspace/contents.xcworkspacedata"
    static let bundle = "com.PigLardLord.prestocv.phrasebanksigner"

    // MARK: The project file

    /// A value of the project file.
    enum Value: Decodable, Equatable, ExpressibleByStringLiteral, ExpressibleByBooleanLiteral,
        ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral {
        case text(String), flag(Bool), list([Value]), table([String: Value])

        init(stringLiteral value: String) { self = .text(value) }
        init(booleanLiteral value: Bool) { self = .flag(value) }
        init(arrayLiteral elements: Value...) { self = .list(elements) }
        init(dictionaryLiteral elements: (String, Value)...) {
            self = .table(Dictionary(elements, uniquingKeysWith: { $1 }))
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            do { self = .text(try container.decode(String.self)) } catch {
                do { self = .flag(try container.decode(Bool.self)) } catch {
                    do { self = .list(try container.decode([Value].self)) } catch {
                        self = .table(try container.decode([String: Value].self))
                    }
                }
            }
        }

        var keyCount: Int {
            switch self {
            case .text, .flag: 0
            case .list(let values): values.map(\.keyCount).reduce(0, +)
            case .table(let values): values.count + values.values.map(\.keyCount).reduce(0, +)
            }
        }

        subscript(_ key: String) -> Value? { if case .table(let values) = self { values[key] } else { nil } }
    }

    /// The whole project but its settings, and the two versions of Xcode that a new Xcode writes.
    private static let shape: [String: Value] = [
        "default-configuration": "Release",
        "configurations": ["Debug", "Release"],
        "localizations": ["development": "it", "supported": ["Base", "it"]],
        "packages": [["kind": "local", "path": "BankSigning"]],
        "files": [
            ["path": "BankSigning"],
            ["kind": "folder", "path": "App", "target-membership": ["PhraseBankSigner"]],
            ["path": "<PRODUCTS>/PhraseBankSigner.app", "id": "5B1E60D2A94F4C7E8D3A1F06",
             "type": "wrapper.application", "index": false],
        ],
        "products-group": [],
    ]

    private static func member(_ product: String) -> Value {
        ["product-name": .text(product), "build-phase": ["build-phase": "frameworks"]]
    }

    /// The one target but its settings.
    private static let target: [String: Value] = [
        "name": "PhraseBankSigner", "id": "5B1E60D2A94F4C7E8D3A1F01", "product": "PhraseBankSigner.app",
        "product-type": "application", "build-phases": ["compile-sources", "frameworks", "resources"],
        "package-product-members": [
            member("BankSigning"), member("BankSigningPhone"), member("BankSigningPresentation"),
        ],
    ]

    private static let targetSettings: [String: Value] = [
        "CODE_SIGN_STYLE": "Automatic", "GENERATE_INFOPLIST_FILE": "YES",
        "INFOPLIST_KEY_UIApplicationSceneManifest_Generation": "YES",
        "INFOPLIST_KEY_UILaunchScreen_Generation": "YES",
        "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone":
            "UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight",
        "IPHONEOS_DEPLOYMENT_TARGET": "26.5",
        "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks"],
        "PRODUCT_BUNDLE_IDENTIFIER": .text(bundle), "PRODUCT_NAME": "$(TARGET_NAME)", "SDKROOT": "iphoneos",
        "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator", "SUPPORTS_MACCATALYST": "NO",
        "SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD": "NO", "SUPPORTS_XR_DESIGNED_FOR_IPHONE_IPAD": "NO",
        "SWIFT_VERSION": "6.0", "TARGETED_DEVICE_FAMILY": "1",
    ]

    /// The settings of the target whose words may change: its versions, its name and what the face check is for.
    private static let targetTexts: Set = [
        "CURRENT_PROJECT_VERSION", "MARKETING_VERSION", "INFOPLIST_KEY_CFBundleDisplayName",
        "INFOPLIST_KEY_NSFaceIDUsageDescription",
    ]

    private static let projectSettings: [String: Value] = [
        "ALWAYS_SEARCH_USER_PATHS": "NO", "CLANG_CXX_LANGUAGE_STANDARD": "gnu++17", "CLANG_CXX_LIBRARY": "libc++",
        "CLANG_ENABLE_MODULES": "YES", "CLANG_ENABLE_OBJC_ARC": "YES", "CLANG_ENABLE_OBJC_WEAK": "YES",
        "COPY_PHASE_STRIP": "NO", "DEBUG_INFORMATION_FORMAT[config=Debug]": "dwarf",
        "DEBUG_INFORMATION_FORMAT[config=Release]": "dwarf-with-dsym", "DEVELOPMENT_TEAM": "TR4PC56K8G",
        "ENABLE_NS_ASSERTIONS[config=Release]": "NO", "ENABLE_STRICT_OBJC_MSGSEND": "YES",
        "ENABLE_TESTABILITY[config=Debug]": "YES", "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
        "GCC_C_LANGUAGE_STANDARD": "gnu11", "GCC_DYNAMIC_NO_PIC[config=Debug]": "NO", "GCC_NO_COMMON_BLOCKS": "YES",
        "GCC_OPTIMIZATION_LEVEL[config=Debug]": "0",
        "GCC_PREPROCESSOR_DEFINITIONS[config=Debug]": ["DEBUG=1", "$(inherited)"],
        "IPHONEOS_DEPLOYMENT_TARGET": "26.5", "MTL_ENABLE_DEBUG_INFO[config=Debug]": "INCLUDE_SOURCE",
        "MTL_ENABLE_DEBUG_INFO[config=Release]": "NO", "MTL_FAST_MATH": "YES",
        "ONLY_ACTIVE_ARCH[config=Debug]": "YES", "SDKROOT": "iphoneos",
        "SWIFT_ACTIVE_COMPILATION_CONDITIONS[config=Debug]": "DEBUG",
        "SWIFT_COMPILATION_MODE[config=Release]": "wholemodule",
        "SWIFT_OPTIMIZATION_LEVEL[config=Debug]": "-Onone", "SWIFT_OPTIMIZATION_LEVEL[config=Release]": "-O",
        "VALIDATE_PRODUCT[config=Release]": "YES",
    ]

    /// Every key of `given` that is not in `allowed` with its value, and every one that is missing.
    private static func differences(_ given: Value?, from allowed: [String: Value], in place: String) -> [String] {
        guard case .table(let values)? = given else { return ["\(place) is not there"] }
        return Set(values.keys).union(allowed.keys).sorted().filter { values[$0] != allowed[$0] }
            .map { "\(place): \($0)" }
    }

    /// Without its texts: they may say anything but the value of another setting.
    private static func settings(_ given: Value?, without texts: Set<String>) -> Value? {
        guard case .table(let values)? = given else { return nil }
        return .table(values.filter { key, value in
            guard texts.contains(key), case .text(let text) = value else { return true }
            return text.contains("$")
        })
    }

    /// Without the warnings: a compiler's warning changes nothing that is built.
    private static func settingsWithoutWarnings(_ given: Value?) -> Value? {
        guard case .table(let values)? = given else { return nil }
        let levels: [Value] = ["YES", "NO", "YES_ERROR", "YES_AGGRESSIVE"]
        return .table(values.filter { key, value in
            key.wholeMatch(of: /(?:CLANG_WARN|GCC_WARN|CLANG_ANALYZER)_\w+/) == nil || !levels.contains(value)
        })
    }

    static func problems(inProject text: String) -> [String] {
        let decoder = JSONDecoder()
        decoder.allowsJSON5 = true
        let project: Value
        do {
            project = try decoder.decode(Value.self, from: Data(text.utf8))
        } catch {
            return ["does not read: \(error)"]
        }
        // Outside the strings only marks and flags, so that no comment and no key in another form hides from the count.
        let marks = text.replacing(/"[^"\\]*"/, with: "")
        guard marks.wholeMatch(of: /(?:[\s{}\[\],:]|true|false)*/) != nil else { return ["another form"] }
        guard marks.count(where: { $0 == ":" }) == project.keyCount else { return ["a key is given twice"] }
        guard case .table(var top) = project, case .list(let targets)? = top.removeValue(forKey: "targets"),
              case .table(var target)? = targets.first, targets.count == 1
        else { return ["not one target"] }
        for version in ["last-upgrade", "last-swift-update"] { top[version] = nil }
        let shared = settingsWithoutWarnings(top.removeValue(forKey: "build-settings"))
        let own = settings(target.removeValue(forKey: "build-settings"), without: targetTexts)
        return differences(.table(top), from: shape, in: "project")
            + differences(.table(target), from: Self.target, in: "target")
            + differences(shared, from: projectSettings, in: "project's settings")
            + differences(own, from: targetSettings, in: "target's settings")
    }

    @Test("The project holds only the keys and the values listed here")
    func projectIsClosed() throws {
        #expect(Self.problems(inProject: try Repository.text(Self.project)) == [])
        #expect(try !Repository.text("PrestoCV.xcodeproj/project.xcproj").contains(Self.bundle))
    }

    /// An addition to the project file, after some text of it.
    struct Addition: Sendable {
        let anchor: String
        let added: String

        init(_ added: String, after anchor: String) {
            self.added = added
            self.anchor = anchor
        }
    }

    private static let phase = #""compile-sources","#
    private static let setting = #""SWIFT_VERSION": "6.0","#
    private static let product = #""product": "PhraseBankSigner.app","#
    private static let packagePath = "\"path\": \"BankSigning\",\n    },"

    static let additions: [Addition] = [
        // A script, a rule, a target that is run
        Addition(#"{ "kind": "shell-script", "script": "id" },"#, after: phase), Addition(#""run","#, after: phase),
        Addition(#""build-rules": [ { "script": "id" } ],"#, after: product),
        Addition(#""dependencies": [ "Other" ],"#, after: product),
        Addition(#""plugins": [ "Other" ],"#, after: product),
        Addition(#""scripts": [ "id" ],"#, after: #""default-configuration": "Release","#),
        // A package or a file from elsewhere
        Addition(#"{ "kind": "local", "path": "../PrestoCVApp" },"#, after: packagePath),
        Addition(#"{ "kind": "remote", "url": "https://a.it/b.git" },"#, after: packagePath),
        Addition(#"{ "path": "../PrestoCV/Info.plist" },"#, after: #"{ "path": "BankSigning" },"#),
        Addition(#""configuration-files": { "Release": "a.xcconfig" },"#, after: product),
        // Settings
        Addition(#""CODE_SIGN_ENTITLEMENTS": "App/a.entitlements","#, after: setting),
        Addition(#""INFOPLIST_FILE": "App/Info.plist","#, after: setting),
        Addition(#""INFOPLIST_KEY_UIFileSharingEnabled": "YES","#, after: setting),
        Addition(#""DEVELOPMENT_TEAM": "AAAAAAAAAA","#, after: setting),
        Addition(#""PRODUCT_BUNDLE_IDENTIFIER[sdk=iphoneos*]": "a.b","#, after: setting),
        Addition(#""OTHER_SWIFT_FLAGS": "-load-plugin","#, after: setting),
        Addition(#""OTHER_LDFLAGS": "-l","#, after: setting), Addition(#""LDPLUSPLUS": "/tmp/ld","#, after: setting),
        Addition(#""SWIFT_EXEC": "/tmp/swiftc","#, after: setting),
        // A key given twice, whose last value would win unseen, a comment, and a key in another form
        Addition(#""SWIFT_VERSION": "6.0","#, after: setting), Addition("/* a */", after: setting),
        Addition(#"OTHER_LDFLAGS: "-l","#, after: setting), Addition(#"'OTHER_LDFLAGS': "-l","#, after: setting),
    ]

    @Test("A project that runs, takes or claims anything more is found", arguments: additions)
    func additionIsFound(_ addition: Addition) throws {
        let text = try Repository.text(Self.project)
        try #require(text.contains(addition.anchor))
        let changed = text.replacingOccurrences(of: addition.anchor, with: addition.anchor + addition.added)
        #expect(!Self.problems(inProject: changed).isEmpty)
    }

    @Test("A project with another value where one is listed is found", arguments: [
        (#""SWIFT_VERSION": "6.0","#, ""), ("\"TR4PC56K8G\"", "\"AAAAAAAAAA\""), (".phrasebanksigner\"", "\""),
        (#""product-name": "BankSigning","#, #""product-name": "PhraseBankSite","#),
        (#""ENABLE_USER_SCRIPT_SANDBOXING": "YES""#, #""ENABLE_USER_SCRIPT_SANDBOXING": "NO""#),
        (#""GENERATE_INFOPLIST_FILE": "YES""#, #""GENERATE_INFOPLIST_FILE": "NO""#),
        (#""MARKETING_VERSION": "1.0""#, #""MARKETING_VERSION": "$(OTHER)""#),
        (#""CLANG_WARN_COMMA": "YES""#, #""CLANG_WARN_COMMA": "$(OTHER)""#),
    ] as [(String, String)])
    func changeIsFound(_ old: String, _ new: String) throws {
        let text = try Repository.text(Self.project)
        try #require(text.contains(old))
        #expect(!Self.problems(inProject: text.replacingOccurrences(of: old, with: new)).isEmpty)
    }

    @Test("The versions and the words of the app may change")
    func freeTexts() throws {
        let text = try Repository.text(Self.project)
            .replacingOccurrences(of: #""MARKETING_VERSION": "1.0""#, with: #""MARKETING_VERSION": "1.1""#)
            .replacingOccurrences(of: "Firma PrestoCV", with: "Firma")
        #expect(Self.problems(inProject: text) == [])
    }

    // MARK: The scheme and the workspace

    /// The elements of a scheme that builds and starts the app. None is an action before or after a step, an argument,
    /// a variable or a test plan.
    private static let schemeElements: Set = [
        "Scheme", "BuildAction", "BuildActionEntries", "BuildActionEntry", "BuildableReference", "TestAction",
        "LaunchAction", "BuildableProductRunnable", "ProfileAction", "AnalyzeAction", "ArchiveAction",
    ]

    private static let schemeAttributes: [String: Set<String>] = [
        "LastUpgradeVersion": ["2700"], "version": ["1.7"], "parallelizeBuildables": ["YES"],
        "buildImplicitDependencies": ["YES"], "buildArchitectures": ["Automatic"], "buildForTesting": ["YES"],
        "buildForRunning": ["YES"], "buildForProfiling": ["YES"], "buildForArchiving": ["YES"],
        "buildForAnalyzing": ["YES"], "BuildableIdentifier": ["primary"],
        "BlueprintIdentifier": ["5B1E60D2A94F4C7E8D3A1F01"], "BuildableName": ["PhraseBankSigner.app"],
        "BlueprintName": ["PhraseBankSigner"], "ReferencedContainer": ["container:PhraseBankSigner.xcodeproj"],
        "buildConfiguration": ["Debug", "Release"],
        "selectedDebuggerIdentifier": ["Xcode.DebuggerFoundation.Debugger.LLDB"],
        "selectedLauncherIdentifier": ["Xcode.DebuggerFoundation.Launcher.LLDB"],
        "shouldUseLaunchSchemeArgsEnv": ["YES"], "launchStyle": ["0"], "useCustomWorkingDirectory": ["NO"],
        "ignoresPersistentStateOnLaunch": ["NO"], "debugDocumentVersioning": ["YES"],
        "debugServiceExtension": ["internal"], "allowLocationSimulation": ["YES"], "runnableDebuggingMode": ["0"],
        "savedToolIdentifier": [""], "revealArchiveInOrganizer": ["YES"],
    ]

    /// Every element and attribute that is not listed, and any text that is neither.
    static func problems(
        inXML text: String, elements: Set<String>, attributes: [String: Set<String>]
    ) -> [String] {
        let body = text.replacing(/^<\?xml version="1\.0" encoding="UTF-8"\?>/, with: "")
        let tag = /<\/?(\w+)((?:\s+\w+\s*=\s*"[^"<]*")*)\s*\/?>/
        var problems: [String] = []
        for match in body.matches(of: tag) {
            if !elements.contains(String(match.1)) { problems.append("<\(match.1)>") }
            for pair in match.2.matches(of: /(\w+)\s*=\s*"([^"]*)"/)
            where attributes[String(pair.1)]?.contains(String(pair.2)) != true { problems.append(String(pair.0)) }
        }
        if !body.replacing(tag, with: "").allSatisfy(\.isWhitespace) { problems.append("something that is no element") }
        return problems
    }

    static func problems(inScheme text: String) -> [String] {
        let isOne = text.components(separatedBy: "<BuildActionEntry\n").count == 2
        return problems(inXML: text, elements: schemeElements, attributes: schemeAttributes)
            + (isOne ? [] : ["not one product is built"])
    }

    @Test("The scheme builds the app alone and runs nothing before or after a step, and the workspace is the project")
    func schemeAndWorkspace() throws {
        #expect(Self.problems(inScheme: try Repository.text(Self.scheme)) == [])
        let workspace = Self.problems(
            inXML: try Repository.text(Self.workspace), elements: ["Workspace", "FileRef"],
            attributes: ["version": ["1.0"], "location": ["self:"]])
        #expect(workspace == [])
    }

    @Test("A scheme that runs something, or builds something else, is found", arguments: [
        ("      <BuildActionEntries>", "<PreActions><ExecutionAction/></PreActions><BuildActionEntries>"),
        ("      </BuildActionEntries>", "</BuildActionEntries><PostActions></PostActions>"),
        ("   </LaunchAction>", "<EnvironmentVariables></EnvironmentVariables></LaunchAction>"),
        ("   </LaunchAction>", "<CommandLineArguments></CommandLineArguments></LaunchAction>"),
        ("   </TestAction>", "<TestPlans></TestPlans></TestAction>"),
        (#"launchStyle = "0""#, #"launchStyle = "0" customLLDBInitFile = "/tmp/a""#),
        ("container:PhraseBankSigner.xcodeproj", "container:../PrestoCV.xcodeproj"),
        ("   </BuildAction>", "</BuildAction><!-- a -->"), ("   </BuildAction>", "</BuildAction><![CDATA[a]]>"),
        ("         </BuildActionEntry>", "</BuildActionEntry><BuildActionEntry\n></BuildActionEntry>"),
    ] as [(String, String)])
    func schemeReader(_ old: String, _ new: String) throws {
        let text = try Repository.text(Self.scheme)
        try #require(text.contains(old))
        #expect(!Self.problems(inScheme: text.replacingOccurrences(of: old, with: new)).isEmpty)
    }
}
