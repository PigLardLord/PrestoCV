import Foundation
import PhraseBankUpdates

// MARK: - The command line

/// What a run prints and how it ends: 0 done, 1 refused or something found, 2 not a use of the command.
public struct CommandOutcome: Sendable, Equatable {
    public let status: Int32
    public let standardOutput: String
    public let standardError: String
}

/// `phrase-bank`: every step of a publication that needs no private key (ADR 0048, section 8). No command signs, and
/// none takes a private key. docs/maintainers/phrase-bank-publishing.md has the commands of a publication in order.
public enum PhraseBankCommand {
    public static let usage = """
        usage: phrase-bank <command> --generation <n> --recovery-key <recovery.pub> …
          build         --data <clone> [--drop <sha256>…] [--branch <ref>]
          report        --data <clone> --out <report.md> [--panels <file>] [--sample <n>] [--branch <ref>]
          rebuild       --data <clone> --commit <40 digits> --out <folder> [--branch <ref>]
          envelope      --data <clone> --payload <file> --signature <64 raw bytes> [--branch <ref>]
          root-key      --data <clone> --public-key <65 bytes> --out <root.json> [--branch <ref>]
          root-stop     --data <clone> --out <root.json> [--keep <sha256>…] [--branch <ref>]
          root-envelope --data <clone> --payload <root.json> --signature <root.sig, DER> [--branch <ref>]
          check         --data <clone> [--branch <ref>]
          site          --data <clone> --out <new folder> [--branch <ref>]
          monitor       --folder <folder> [--site <https address>]
        build and report run without --recovery-key until the first root message is signed.
        --branch is the full name of the branch that holds the merged commits, refs/remotes/origin/main unless given.

        """

    /// The options of each command beside `--generation` and `--recovery-key`: the ones it needs, and the others.
    private static let options: [String: (needed: Set<String>, others: Set<String>)] = [
        "build": (["--data"], ["--drop", "--branch"]),
        "report": (["--data", "--out"], ["--panels", "--sample", "--branch"]),
        "rebuild": (["--data", "--commit", "--out"], ["--branch"]),
        "envelope": (["--data", "--payload", "--signature"], ["--branch"]),
        "root-key": (["--data", "--public-key", "--out"], ["--branch"]),
        "root-stop": (["--data", "--out"], ["--keep", "--branch"]),
        "root-envelope": (["--data", "--payload", "--signature"], ["--branch"]),
        "check": (["--data"], ["--branch"]),
        "site": (["--data", "--out"], ["--branch"]),
        "monitor": (["--folder"], ["--site"]),
    ]
    private static let lists: Set<String> = ["--drop", "--keep"]

    public static func run(_ arguments: [String], edge: any PublishingEdge) async -> CommandOutcome {
        guard let command = arguments.first, let given = read(arguments.dropFirst(), of: command) else {
            return CommandOutcome(status: 2, standardOutput: "", standardError: usage)
        }
        do {
            let result = try await Run(options: given, edge: edge).run(command)
            return CommandOutcome(
                status: result.findings.isEmpty ? 0 : 1, standardOutput: printed(result.lines),
                standardError: printed(result.findings.map { "error: \($0)" }))
        } catch {
            return CommandOutcome(status: 1, standardOutput: "", standardError: printed(["error: \(error)"]))
        }
    }

    /// The one place where the lines of a run are printed: a path, a key or a value in them may come from a file.
    private static func printed(_ lines: [String]) -> String {
        lines.map { PrintedText.visible($0) + "\n" }.joined()
    }

    /// The options with their values, or nil when one is unknown, missing, given twice, or has not the values it takes.
    private static func read(_ arguments: ArraySlice<String>, of command: String) -> [String: [String]]? {
        guard let options = options[command] else { return nil }
        let needsKey = !["build", "report"].contains(command)
        let needed = options.needed.union(["--generation"]).union(needsKey ? ["--recovery-key"] : [])
        let known = needed.union(options.others).union(["--recovery-key"])
        var given: [String: [String]] = [:], current: String?
        for argument in arguments {
            if argument.hasPrefix("--") {
                guard known.contains(argument), given[argument] == nil else { return nil }
                given[argument] = []
                current = argument
            } else {
                guard let current, !argument.isEmpty else { return nil }
                given[current]?.append(argument)
            }
        }
        guard needed.isSubset(of: given.keys),
              given.allSatisfy({ lists.contains($0.key) ? !$0.value.isEmpty : $0.value.count == 1 }),
              given["--generation"].flatMap({ $0.first }).flatMap({ Int($0) }).map({ $0 >= 1 }) == true,
              given["--sample"].map({ $0.first.flatMap { Int($0) }.map { $0 >= 0 } == true }) ?? true,
              (given["--drop"] ?? []).allSatisfy({ BankHash($0) != nil }),
              (given["--keep"] ?? []).allSatisfy({ BankHash($0) != nil })
        else { return nil }
        return given
    }
}

/// One run, whose options have been read.
private struct Run {
    struct Result {
        var lines: [String] = []
        var findings: [String] = []
    }

    let options: [String: [String]]
    let edge: any PublishingEdge

    private static let defaultSample = 20
    /// More than any text a person writes about a panel.
    private static let panelsLimit = 1_024 * 1_024

    private func option(_ name: String) -> String { options[name]?.first ?? "" }
    private func hashes(_ name: String) -> Set<BankHash>? { options[name].map { Set($0.compactMap { BankHash($0) }) } }
    private var generation: Int { Int(option("--generation")) ?? 0 }
    private var data: String { option("--data") }
    private var branch: String { options["--branch"]?.first ?? "refs/remotes/origin/main" }

    private func file(_ option: String, limit: Int) throws -> Data {
        let bytes = try edge.file(at: self.option(option), limit: limit)
        guard bytes.count <= limit else { throw PublishingRefusal.message(self.option(option), .tooLarge) }
        return bytes
    }

    private func recoveryKey() throws -> BankKey? {
        guard options["--recovery-key"] != nil else { return nil }
        let bytes = try file("--recovery-key", limit: 65)
        return try naming(option("--recovery-key")) { () throws(BankRefusal) in
            try BankKey(publicKey: bytes, cryptography: edge.cryptography)
        }
    }

    private func repository(_ tree: any BankTree) throws -> DataRepository {
        DataRepository(
            tree: tree, generation: generation, recoveryKey: try recoveryKey(), cryptography: edge.cryptography)
    }

    private func clone() throws -> DataRepository { try repository(edge.folder(data)) }
    private func commit(_ commit: String) throws -> DataRepository {
        try repository(try edge.commit(commit, of: data, on: branch))
    }

    private func merged() throws -> MergedBranch {
        MergedBranch(name: branch, tree: try edge.branch(branch, of: data))
    }

    private func write(_ files: [WrittenFile], in folder: String) throws -> [String] {
        let tree = edge.folder(folder)
        return try files.map { file in
            // Reading refuses a link on the way, which writing would follow out of the folder.
            _ = try tree.bytes(of: file.path, limit: 0)
            try edge.write(file.bytes, to: folder + "/" + file.path, replacing: file.replaces)
            return "wrote \(folder)/\(file.path)"
        }
    }

    private func write(_ bytes: Data, to option: String, replacing: Bool = false) throws -> String {
        try edge.write(bytes, to: self.option(option), replacing: replacing)
        return "wrote \(self.option(option))"
    }

    func run(_ command: String) async throws -> Result {
        switch command {
        case "build": try build()
        case "report": try report()
        case "rebuild": try rebuild()
        case "envelope": try envelope()
        case "root-key": try rootKey()
        case "root-stop": try rootStop()
        case "root-envelope": try rootEnvelope()
        case "check": try check()
        case "site": try site()
        default: try await monitor()
        }
    }

    // MARK: The steps

    private func build() throws -> Result {
        let built = try clone().build(dropping: hashes("--drop") ?? [], after: try merged())
        return Result(lines: try write(built.files, in: data) + built.approved.files.map {
            "\($0.market) \($0.part) revision \($0.revision) \($0.hash.hex)"
        })
    }

    private func report() throws -> Result {
        let panels = try options["--panels"].map { _ in
            String(decoding: try file("--panels", limit: Self.panelsLimit), as: UTF8.self)
        }
        let sample = options["--sample"]?.first.flatMap { Int($0) } ?? Self.defaultSample
        let report = try PublicationReport(of: try clone(), after: try merged(), panels: panels, sample: sample)
        return Result(lines: [try write(Data(report.text.utf8), to: "--out", replacing: true)])
    }

    private func rebuild() throws -> Result {
        let source = option("--commit"), rebuilt = try commit(source).rebuild(source: source)
        let name = "\(rebuilt.content.epoch).\(rebuilt.content.version)"
        let files = [
            WrittenFile(name + ".payload.json", Data(rebuilt.content.payload.utf8)),
            WrittenFile(name + ".signing.json", rebuilt.signingFile.written()),
        ]
        return Result(lines: try write(files, in: option("--out")) + [
            "epoch \(rebuilt.content.epoch) version \(rebuilt.content.version), \(rebuilt.content.files.count) files, "
                + "\(rebuilt.signingFile.files.count) of them in the signing file",
            "fingerprint \(rebuilt.fingerprint.grouped)",
        ])
    }

    private func envelope() throws -> Result {
        let made = try clone().envelope(
            payload: try file("--payload", limit: BankLimits.manifest), signature: try file("--signature", limit: 64),
            commit: commit)
        return Result(lines: try write([made.file], in: data))
    }

    private func rootKey() throws -> Result {
        let made = try clone().rootPayload(naming: try file("--public-key", limit: 65), after: try merged())
        return Result(lines: [
            try write(Data(made.content.payload.utf8), to: "--out"), "epoch \(made.content.epoch), a key",
            "fingerprint of the key \(made.key.fingerprint.grouped)",
        ])
    }

    private func rootStop() throws -> Result {
        let content = try clone().rootPayload(stoppingAllBut: hashes("--keep"), after: try merged())
        let count = if case .stop(let approved) = content.action { approved.count } else { 0 }
        return Result(lines: [
            try write(Data(content.payload.utf8), to: "--out"),
            "epoch \(content.epoch), a stop that leaves \(count) files approved",
        ])
    }

    private func rootEnvelope() throws -> Result {
        let made = try clone().rootEnvelope(
            payload: try file("--payload", limit: BankLimits.rootMessage), der: try file("--signature", limit: 128),
            after: try merged())
        return Result(lines: try write([made.file], in: data))
    }

    private func check() throws -> Result {
        guard let last = try clone().check(against: try merged(), commit: commit) else {
            return Result(lines: ["the list and its files hold; the key in use has signed no manifest"])
        }
        return Result(lines: [
            "the list, its files and every signed message hold; epoch \(last.epoch) version \(last.version) is the "
                + "rebuild of \(last.content.source)",
            "fingerprint \(last.fingerprint.grouped)",
        ])
    }

    private func site() throws -> Result {
        let set = try PublishedSet(of: try clone(), holding: try merged()), folder = option("--out")
        // What an earlier set left there would be copied to the site with this one.
        if let path = try edge.folder(folder).paths(under: "").first { throw PublishingRefusal.unexpected(path) }
        return Result(lines: try write(set.files, in: folder))
    }

    private func monitor() async throws -> Result {
        guard let recoveryKey = try recoveryKey() else { throw PublishingRefusal.noRecoveryKey }
        let read = try PublishedSet.read(
            edge.folder(option("--folder")), generation: generation, recoveryKey: recoveryKey,
            cryptography: edge.cryptography)
        guard let set = read.set else { return Result(findings: read.findings.map(\.description)) }
        let state = set.manifest.map { "version \($0.version)" } ?? "stopped"
        let summary = "epoch \(set.epoch), \(state), \(set.files.count) files"
        guard let address = options["--site"]?.first else { return Result(lines: ["the folder holds: \(summary)"]) }
        guard let site = edge.site(address) else { throw PublishingRefusal.notASite(address) }
        let findings = try await set.findings(on: site)
        return Result(
            lines: findings.isEmpty ? ["the site serves the folder's set: \(summary)"] : [],
            findings: findings.map(\.description))
    }
}
