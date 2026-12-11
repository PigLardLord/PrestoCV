import Foundation
import SwiftParser
import SwiftSyntax

// Tools/ArchitectureCheck prototype (ADR 0006).
//
//   ArchitectureCheck <root> --rules rules.json --baseline baseline.json
//                     [--against base-baseline.json] [--modules modules.md] [--adr-dir dir]
//                     [--packages dirA,dirB] [--write-baseline]
//
// 1. Inventory: every .swift file under <root> (except .build/.git) belongs to exactly one target;
//    symbolic links in the source tree are refused (SwiftPM follows them, a scanner might not).
// 2. Each file is parsed with SwiftSyntax. Detectors report constructs; rules map to detectors.
// 3. Findings are occurrences: file | rule | detector | fingerprint#ordinal, fingerprint = hash of the
//    construct's text without trivia. The baseline must match exactly; --against forbids growth.
// 4. Exceptions are permanent, justified by an existing ADR; baseline entries are temporary.
// 5. --modules: rules.json and modules.md must agree in both directions; rules may be stricter.
// 6. --packages: each package's declared target dependencies must be allowed imports.
// 7. Test plans: every test target an .xctestplan runs has the rule with the sourceTreePath detector (R16), because
//    the machines that run a plan have only the built products. Legacy targets are checked for the rules listed for them.
// 8. Views and default arguments: a view holds no service and makes no view model, a view model imports no UI framework
//    (R5), and a default argument makes no dependency and reads no ambient state (R17). The views of a target are
//    collected from all its files first, so that an extension of a view in another file is part of the view.
// 9. Warnings: a detector listed in warningDetectors reports without failing, and never enters the baseline (R18: an API
//    that needs the full Foundation).
// 10. Composition only (compositionOnly): only the files listed may import the listed modules or make the listed types, in
//    every target that ships, legacy ones included; a breach is a problem and never enters the baseline (ADR 0032).

struct Config: Decodable {
    struct Target: Decodable {
        let name: String, path: String
        let kind: String?                 // production (default), test, tool, manifest, legacy, excluded
        let docName: String?              // row name in modules.md, when it differs (app folders)
        let allowedImports: [String]
        let rules: [String]
        /// module → "internal": the import must be `internal`, `fileprivate` or `private` (R5: no domain
        /// type in a public API). A plain `import` is public in the Swift 6 language mode, so it fails too.
        let requiredImportAccess: [String: String]?
    }
    struct Exception: Decodable { let path: String; let detector: String; let adr: String; let reason: String }
    let targets: [Target]
    let rules: [String: [String]]         // rule → detectors
    let infrastructureTypes: [String]
    /// The suffixes of what a view may not hold (R5) and a default argument may not make (R17), without `Protocol`.
    let serviceSuffixes: [String]?
    let dependencySuffixes: [String]?
    let exceptions: [Exception]?
    let notYetImplemented: [String]?
    /// Detectors whose findings are printed as warnings: they do not fail the check and never enter the baseline.
    let warningDetectors: [String]?
    /// Modules and types only the listed files may import or make (ADR 0032): the composition root's own adapters.
    let compositionOnly: CompositionOnly?
    /// R19p: the synchronous requirements of a workflow port that are quick, as `Protocol.name(labels:)` → why.
    let quickRequirements: [String: String]?
    /// R19m: the calls that block their thread, in the form `LongWorkCall` documents.
    let longWorkCalls: [String]?
    struct CompositionOnly: Decodable { let adr: String; let files: [String]; let modules: [String]; let types: [String] }
}

struct Finding { let key: String; let message: String }

func value(after flag: String) -> String? {
    guard let i = CommandLine.arguments.firstIndex(of: flag), i + 1 < CommandLine.arguments.count else { return nil }
    return CommandLine.arguments[i + 1]
}
func fail(_ message: String) -> Never { print("error: \(message)"); exit(2) }

guard CommandLine.arguments.count > 1, let rulesPath = value(after: "--rules"), let baselinePath = value(after: "--baseline") else {
    fail("usage: ArchitectureCheck <root> --rules <json> --baseline <json> [--against <json>] [--modules <md>] [--adr-dir <dir>] [--packages a,b] [--write-baseline]")
}
let root = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL
let config: Config
do { config = try JSONDecoder().decode(Config.self, from: Data(contentsOf: URL(fileURLWithPath: rulesPath))) }
catch { fail("cannot read rules: \(error)") }

func loadBaseline(_ path: String) -> [String]? { try? JSONDecoder().decode([String].self, from: Data(contentsOf: URL(fileURLWithPath: path))) }
var problems: [String] = []
var findings: [Finding] = []
var warnings: [String] = []

// MARK: 1. Inventory

func key(_ path: String) -> String { path.hasSuffix(".swift") || path.hasSuffix("/") ? path : path + "/" }
let byPath = Dictionary(grouping: config.targets, by: { key($0.path) })
for (p, ts) in byPath where ts.count > 1 { problems.append("path \(p) is claimed by \(ts.map(\.name))") }
for t in config.targets where !FileManager.default.fileExists(atPath: root.appendingPathComponent(t.path).path) {
    problems.append("target \(t.name): path \(t.path) does not exist")
}
var files: [String] = []
var testPlans: [String] = []
if let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isSymbolicLinkKey, .isDirectoryKey]) {
    for case let url as URL in e {
        let rel = url.standardizedFileURL.path.replacingOccurrences(of: root.path + "/", with: "")
        if rel.hasPrefix(".git") || rel.contains("/.build") || rel.hasPrefix(".build") {
            // Only a directory's descendants are skipped: on Darwin, skipDescendants() after a file, such as .gitignore,
            // skips the next directory instead, and that directory's files would go unchecked.
            if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true { e.skipDescendants() }
            continue
        }
        if (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true {
            problems.append("symbolic link in the source tree: \(rel)"); continue
        }
        if url.pathExtension == "swift" { files.append(rel) }
        if url.pathExtension == "xctestplan" { testPlans.append(rel) }
    }
}
var assignment: [(file: String, target: Config.Target)] = []
for file in files.sorted() {
    let owners = byPath.filter { $0.key.hasSuffix(".swift") ? file == $0.key : file.hasPrefix($0.key) }.sorted { $0.key.count > $1.key.count }
    guard let target = owners.first?.value.first else { problems.append("unmapped file: \(file)"); continue }
    if target.kind == "excluded" { continue }
    assignment.append((file, target))
}

// MARK: 2–4. Scan

let adrDir = value(after: "--adr-dir")
if let adrDir, ((try? FileManager.default.contentsOfDirectory(atPath: adrDir)) ?? []).isEmpty {
    problems.append("cannot read the ADR directory \(adrDir)")
}
// Target names are identities (allow-lists, modules.md, manifest exemptions): they must be unique.
for (name, entries) in Dictionary(grouping: config.targets, by: \.name) where entries.count > 1 {
    problems.append("target name \(name) appears \(entries.count) times in the rules")
}
var exceptionsValid: [Config.Exception] = []
for ex in config.exceptions ?? [] {
    let adrExists = adrDir.map { dir in
        ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).contains { $0.hasPrefix(ex.adr + "-") }
    } ?? false
    if adrExists { exceptionsValid.append(ex) } else { problems.append("exception for \(ex.path) cites ADR \(ex.adr), which does not exist") }
}

func fingerprint(_ text: String) -> String {
    let normalized = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    var h: UInt64 = 0xcbf29ce484222325
    for b in normalized.utf8 { h ^= UInt64(b); h &*= 0x100000001b3 }
    return String(h, radix: 16)
}

let detectorToRules: (Config.Target) -> [String: [String]] = { target in
    var map: [String: [String]] = [:]
    for rule in target.rules { for d in config.rules[rule] ?? [] { map[d, default: []].append(rule) } }
    return map
}

let legacyTargets = config.targets.filter { $0.kind == "legacy" }

let manifestPaths = config.targets.filter { $0.kind == "manifest" }.map(\.path)
func packageDirectory(_ manifest: String) -> String { manifest.split(separator: "/").dropLast().joined(separator: "/") }

/// The manifest that owns a path: the nearest `Package.swift` above it, so a nested package is never owned
/// by its parent.
func owningManifest(of path: String) -> String? {
    manifestPaths.filter { let dir = packageDirectory($0); return dir.isEmpty || path.hasPrefix(dir + "/") }
        .max { packageDirectory($0).count < packageDirectory($1).count }
}

/// A manifest may exempt only the legacy targets it owns.
func isLegacyDeclaration(_ name: String, inManifest manifest: String) -> Bool {
    legacyTargets.contains { $0.name == name && owningManifest(of: $0.path) == manifest }
}

// A legacy target is exempt (ADR 0012) except from the rules listed for it: R16 for the legacy test targets a test plan runs,
// R5 and R17 for the legacy app and PrestoCVCore (ADR 0025).
var parsed: [(file: String, target: Config.Target, source: String, tree: SourceFileSyntax)] = []
for (file, target) in assignment where target.kind != "legacy" || !target.rules.isEmpty {
    guard let source = try? String(contentsOf: root.appendingPathComponent(file), encoding: .utf8) else { problems.append("cannot read \(file)"); continue }
    parsed.append((file, target, source, Parser.parse(source: source)))
}
var viewTypes: [String: Set<String>] = [:]
var concurrency: [String: ConcurrencyIndex] = [:]
var longWorkCalls: [LongWorkCall] = []
for text in config.longWorkCalls ?? [] {
    if let call = LongWorkCall(text) { longWorkCalls.append(call) } else { problems.append("longWorkCalls: cannot read the entry \(text)") }
}
var syncRequirements: Set<String> = []
var memberTypes: [String: [String: TypeMembers]] = [:]
for entry in parsed {
    viewTypes[entry.target.name, default: []].formUnion(Scanner.viewTypeNames(in: entry.tree))
    concurrency[entry.target.name, default: ConcurrencyIndex()].merge(ConcurrencyIndex.collect(in: entry.tree))
    for (type, members) in MemberIndex.members(in: entry.tree) { memberTypes[entry.target.name, default: [:]][type, default: TypeMembers()].merge(members) }
}
for (file, target, source, tree) in parsed {
    let scanner = Scanner(tree: tree, file: file, infrastructureTypes: Set(config.infrastructureTypes), viewTypes: viewTypes[target.name] ?? [],
                          memberTypes: memberTypes[target.name] ?? [:],
                          serviceSuffixes: config.serviceSuffixes ?? [], dependencySuffixes: config.dependencySuffixes ?? [],
                          concurrency: concurrency[target.name] ?? ConcurrencyIndex(), longWorkCalls: longWorkCalls,
                          quickRequirements: Set((config.quickRequirements ?? [:]).keys))
    scanner.walk(tree)
    if detectorToRules(target)["synchronousPortRequirement"] != nil { syncRequirements.formUnion(scanner.syncRequirements) }
    var ordinals: [String: Int] = [:]
    func record(rule: String, detector: String, detail: String, node: String, line: Int) {
        if exceptionsValid.contains(where: { file.hasPrefix($0.path) && $0.detector == detector }) { return }
        if config.warningDetectors?.contains(detector) == true { warnings.append("\(file):\(line): \(rule) \(detector): \(detail)"); return }
        let base = "\(file)|\(rule)|\(detector)|\(fingerprint(node))"
        let n = ordinals[base, default: 0]; ordinals[base] = n + 1
        findings.append(Finding(key: "\(base)#\(n)", message: "\(file):\(line): \(rule) \(detector): \(detail)"))
    }
    let allowed = Set(target.allowedImports + ["Swift"])
    for imp in scanner.imports where target.kind != "legacy" && !allowed.contains(imp.module) {
        record(rule: "R1", detector: "import", detail: imp.node, node: imp.node, line: imp.line)
    }
    for imp in scanner.imports where target.requiredImportAccess?[imp.module] == "internal" {
        if !["internal", "fileprivate", "private"].contains(imp.access ?? "public") {
            record(rule: "R5", detector: "importAccess", detail: "\(imp.access ?? "(default public)") import \(imp.module) must be internal",
                   node: (imp.access ?? "") + " " + imp.node, line: imp.line)
        }
    }
    let rulesFor = detectorToRules(target)
    for hit in scanner.hits {
        // Inside a manifest, the declaration of a legacy target is exempt like its sources (ADR 0012); anything
        // else in the manifest, including package-level settings and new targets, is checked. A legacy target's resource
        // layout is checked too, because its bundle is signed in the same build as the new targets' (R15).
        if target.kind == "manifest", hit.detector != "bundleLayout", let owner = hit.packageTarget,
           isLegacyDeclaration(owner, inManifest: file) { continue }
        for rule in rulesFor[hit.detector] ?? [] { record(rule: rule, detector: hit.detector, detail: hit.detail, node: hit.node, line: hit.line) }
    }
    // A tools version below 6 builds every target without an explicit mode in Swift 5 mode. Only a manifest
    // whose targets are all legacy may keep one.
    if target.kind == "manifest",
       let line = source.split(separator: "\n", maxSplits: 1).first, line.contains("swift-tools-version"),
       let major = Int(line.split(separator: ":").last?.trimmingCharacters(in: .whitespaces).prefix { $0.isNumber } ?? ""), major < 6 {
        let newTargets = scanner.declaredPackageTargets.filter { !isLegacyDeclaration($0, inManifest: file) }
        if !newTargets.isEmpty {
            for rule in rulesFor["swift5Mode"] ?? [] {
                record(rule: rule, detector: "swift5Mode", detail: "swift-tools-version \(major) builds \(newTargets.sorted()) in Swift 5 mode",
                       node: String(line), line: 1)
            }
        }
    }
}

// A quick requirement that matches no synchronous requirement is stale: the list may only shrink with the code (R19p).
for key in (config.quickRequirements ?? [:]).keys.sorted() where !syncRequirements.contains(key) {
    problems.append("quickRequirements lists \(key), which matches no synchronous requirement of a workflow port")
}

// MARK: 4b. Composition-only modules and types (ADR 0032)

// Only the files the rule lists may import its modules or make its types. The check covers every target that ships,
// legacy ones included, whose imports the allow-lists do not check (ADR 0012); test targets may, to test the chain.
// A breach is a problem, not a finding: it never enters the baseline.
if let only = config.compositionOnly {
    let adrExists = adrDir.map { dir in ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).contains { $0.hasPrefix(only.adr + "-") } } ?? false
    if !adrExists { problems.append("compositionOnly cites ADR \(only.adr), which does not exist") }
    for file in only.files where !files.contains(file) { problems.append("compositionOnly lists \(file), which does not exist") }
    let modules = Set(only.modules)
    let parsedTrees = Dictionary(parsed.map { ($0.file, $0.tree) }, uniquingKeysWith: { first, _ in first })
    // The files the rule covers: every production file, and every legacy one that is not a test, outside the modules themselves.
    var covered: [(file: String, target: String, tree: SourceFileSyntax)] = []
    for (file, target) in assignment where !modules.contains(target.name) {
        let kind = target.kind ?? "production"
        guard kind == "production" || (kind == "legacy" && !target.name.hasSuffix("Tests")) else { continue }
        if let known = parsedTrees[file] { covered.append((file, target.name, known)); continue }
        guard let source = try? String(contentsOf: root.appendingPathComponent(file), encoding: .utf8) else { problems.append("cannot read \(file)"); continue }
        covered.append((file, target.name, Parser.parse(source: source)))
    }
    // What each type of a target declares, so that a contextual `.init()` passed as an argument resolves to its parameter's type.
    var coveredMembers: [String: [String: TypeMembers]] = [:]
    for (_, target, tree) in covered {
        for (type, members) in MemberIndex.members(in: tree) { coveredMembers[target, default: [:]][type, default: TypeMembers()].merge(members) }
    }
    // The types and every alias of them, wherever declared (the composition root may declare one that another file uses).
    var types = Set(only.types)
    var grew = true
    while grew {
        grew = false
        for (file, target, tree) in covered {
            let scanner = Scanner(tree: tree, file: file, infrastructureTypes: types, viewTypes: [], memberTypes: coveredMembers[target] ?? [:],
                                  serviceSuffixes: [], dependencySuffixes: [])
            scanner.walk(tree)
            for alias in scanner.aliases where types.insert(alias.alias).inserted { grew = true }
        }
    }
    for (file, target, tree) in covered where !only.files.contains(file) {
        let scanner = Scanner(tree: tree, file: file, infrastructureTypes: types, viewTypes: [], memberTypes: coveredMembers[target] ?? [:],
                              serviceSuffixes: [], dependencySuffixes: [])
        scanner.walk(tree)
        for imp in scanner.imports where modules.contains(imp.module) {
            problems.append("\(file):\(imp.line): R4 compositionOnly: \(imp.node) outside the composition root (ADR \(only.adr))")
        }
        for alias in scanner.aliases {
            problems.append("\(file):\(alias.line): R4 compositionOnly: typealias \(alias.alias) of \(alias.type) outside the composition root (ADR \(only.adr))")
        }
        for hit in scanner.hits where hit.detector == "infrastructureConstruction" && types.contains(String(hit.detail.prefix { $0 != "(" })) {
            problems.append("\(file):\(hit.line): R4 compositionOnly: \(hit.detail) outside the composition root (ADR \(only.adr))")
        }
    }
}

// MARK: 5. modules.md, both directions

let frameworks: Set<String> = [
    "Glibc", "Darwin", "Android", "Dispatch", "Foundation", "Observation", "WebKit", "UIKit", "AppKit",
    "FoundationModels", "Testing", "SwiftUI", "PDFKit", "QuickLook", "UniformTypeIdentifiers", "Synchronization",
    "CoreGraphics", "CoreText", "StoreKit", "NaturalLanguage", "Vision", "MessageUI",
]
if let modulesPath = value(after: "--modules") {
    var documented: [String: Set<String>?] = [:]
    let modulesText = (try? String(contentsOfFile: modulesPath, encoding: .utf8)) ?? ""
    if modulesText.isEmpty { problems.append("cannot read \(modulesPath): the modules check has nothing to compare") }
    for line in modulesText.components(separatedBy: "\n") where line.hasPrefix("| `") {
        let cells = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard cells.count >= 4, let name = cells[1].split(separator: "`").first.map(String.init) else { continue }
        let allowCell = cells[cells.count - 2]
        if allowCell.lowercased().contains("everything above") { documented[name] = .some(nil); continue }
        var allowed = Set(allowCell.components(separatedBy: "`").enumerated().filter { $0.offset % 2 == 1 }.map(\.element))
        for word in allowCell.components(separatedBy: CharacterSet.alphanumerics.inverted) where frameworks.contains(word) { allowed.insert(word) }
        documented[name] = .some(allowed)
    }
    let checked = config.targets.filter { ![ "test", "tool", "manifest", "legacy", "excluded"].contains($0.kind ?? "production") }
    for t in checked {
        let docName = t.docName ?? t.name
        guard let entry = documented[docName] else { problems.append("target \(t.name) is not listed in modules.md"); continue }
        guard let doc = entry else { continue }
        let extra = Set(t.allowedImports).subtracting(doc).subtracting(["Swift", "Foundation"])
        if !extra.isEmpty { problems.append("target \(t.name) allows \(extra.sorted()) which modules.md does not") }
    }
    let known = Set(checked.map { $0.docName ?? $0.name }).union(config.notYetImplemented ?? [])
    for name in documented.keys.sorted() where !known.contains(name) {
        problems.append("modules.md lists \(name), which has no target in rules.json and is not in notYetImplemented")
    }
}

// MARK: 6. Declared package dependencies

if let packages = value(after: "--packages") {
    let byName = Dictionary(config.targets.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
    for dir in packages.split(separator: ",").map(String.init) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        p.arguments = ["swift", "package", "dump-package", "--package-path", root.appendingPathComponent(dir).path]
        let out = Pipe(); p.standardOutput = out; p.standardError = Pipe()
        do { try p.run() } catch { problems.append("cannot run swift package dump-package for \(dir)"); continue }
        let data = out.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        guard p.terminationStatus == 0, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let targets = json["targets"] as? [[String: Any]] else { problems.append("cannot read the manifest of \(dir)"); continue }
        // The effective language mode, as SwiftPM evaluated it: the target's setting, else the package's list, else the
        // tools version. Every target that is not a legacy target of this package must build in Swift 6 mode (R9).
        let manifestPath = dir == "." ? "Package.swift" : dir + "/Package.swift"
        let toolsMajor = ((json["toolsVersion"] as? [String: Any])?["_version"] as? String).flatMap { Int($0.prefix { $0.isNumber }) } ?? 6
        let packageModes = (json["swiftLanguageVersions"] as? [String]) ?? (json["swiftLanguageModes"] as? [String]) ?? []
        func major(_ mode: String) -> Int { Int(mode.prefix { $0.isNumber }) ?? 6 }
        for t in targets {
            guard let name = t["name"] as? String else { continue }
            guard let rule = byName[name] else { problems.append("package \(dir) declares target \(name), which rules.json does not know"); continue }
            let isLegacyHere = rule.kind == "legacy" && owningManifest(of: rule.path) == manifestPath
            // Every language-mode setting counts, whatever its condition: a Swift 5 mode for one platform is still Swift 5.
            let targetModes = (t["settings"] as? [[String: Any]] ?? []).compactMap { s -> String? in
                ((s["kind"] as? [String: Any])?["swiftLanguageMode"] as? [String: Any])?["_0"] as? String
            }
            let effective = targetModes.map(major).min() ?? (packageModes.isEmpty ? (toolsMajor >= 6 ? 6 : 5) : packageModes.map(major).max() ?? 6)
            if !isLegacyHere, effective < 6 {
                problems.append("package \(dir): target \(name) builds in Swift \(effective) mode, not Swift 6 (R9)")
            }
            let deps = (t["dependencies"] as? [[String: Any]] ?? []).compactMap { dep -> String? in
                for k in ["byName", "target", "product"] { if let a = dep[k] as? [Any], let n = a.first as? String { return n } }
                return nil
            }
            let extra = Set(deps).subtracting(rule.allowedImports)
            if !extra.isEmpty { problems.append("package \(dir): target \(name) depends on \(extra.sorted()), which its rules do not allow") }
        }
    }
}

// MARK: 7. Test plans

// A plan's test targets run on machines that have only the built products, so each one needs the rule that keeps its
// tests from reading the source tree. The plans of an excluded path are not the repository's.
let excludedPaths = config.targets.filter { $0.kind == "excluded" }.map { key($0.path) }
let sourceTreeRules = config.rules.filter { $0.value.contains("sourceTreePath") }.keys.sorted()
let targetsByName = Dictionary(config.targets.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
for plan in testPlans.sorted() where !excludedPaths.contains(where: plan.hasPrefix) {
    guard let data = FileManager.default.contents(atPath: root.appendingPathComponent(plan).path),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let entries = json["testTargets"] as? [[String: Any]] else { problems.append("cannot read the test plan \(plan)"); continue }
    for entry in entries {
        guard let name = (entry["target"] as? [String: Any])?["name"] as? String else { problems.append("\(plan) has a test target without a name"); continue }
        guard let target = targetsByName[name] else { problems.append("test plan \(plan) runs \(name), which rules.json does not know"); continue }
        if Set(target.rules).isDisjoint(with: sourceTreeRules) {
            problems.append("test plan \(plan) runs \(name) without the repository, so its rules must include \(sourceTreeRules.isEmpty ? "a rule with the sourceTreePath detector" : sourceTreeRules.joined(separator: " or "))")
        }
    }
}

// MARK: Report

let current = Set(findings.map(\.key))
if CommandLine.arguments.contains("--write-baseline") {
    guard problems.isEmpty else { for p in problems { print("error: \(p)") }; print("refusing to write a baseline while there are problems"); exit(1) }
    do { try JSONEncoder().encode(current.sorted()).write(to: URL(fileURLWithPath: baselinePath)) } catch { fail("cannot write baseline") }
    print("wrote \(current.count) entries to \(baselinePath)"); exit(0)
}
guard let baseline = loadBaseline(baselinePath) else { fail("cannot read baseline \(baselinePath)") }
let baselined = Set(baseline)
let new = findings.filter { !baselined.contains($0.key) }
let stale = baselined.subtracting(current).sorted()
var added: [String] = []
if let againstPath = value(after: "--against") {
    guard let base = loadBaseline(againstPath) else { fail("cannot read base baseline \(againstPath)") }
    added = baselined.subtracting(Set(base)).sorted()
}
for w in warnings { print("warning: \(w)") }
for p in problems { print("error: \(p)") }
for f in new { print("error: new violation \(f.message)") }
for s in stale { print("error: baseline entry no longer occurs, remove it: \(s)") }
for a in added { print("error: baseline grew compared with the base branch: \(a)") }
print("checked \(assignment.count) files in \(config.targets.count) targets: \(findings.count) findings, \(baseline.count) baselined, \(new.count) new, \(stale.count) stale, \(added.count) added, \(warnings.count) warnings")
exit(problems.isEmpty && new.isEmpty && stale.isEmpty && added.isEmpty ? 0 : 1)
