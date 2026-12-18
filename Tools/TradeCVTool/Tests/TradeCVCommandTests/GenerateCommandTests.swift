import Foundation
import Synchronization
import Testing
import TradeCVCommand
import TradeCVGeneration

// MARK: - Doubles

/// Files kept in memory, by path, behind the edge of the command.
final class EdgeFiles: FileSystem {
    struct Missing: Error {
        let path: String
    }

    private let files: Mutex<[String: Data]>

    init(_ files: [String: Data]) {
        self.files = Mutex(files)
    }

    func read(_ path: String) throws -> Data {
        guard let data = self[path] else { throw Missing(path: path) }
        return data
    }

    func appendDeciding(to path: String, _ decide: (Data) throws -> Data?) throws {
        try files.withLock { files in
            guard let line = try decide(files[path] ?? Data()) else { return }
            files[path, default: Data()].append(line)
        }
    }

    func exists(_ path: String) -> Bool { self[path] != nil }

    func prepareAppend(_ path: String) throws {
        files.withLock { if $0[path] == nil { $0[path] = Data() } }
    }

    func append(_ data: Data, to path: String) throws {
        files.withLock { $0[path, default: Data()].append(data) }
    }

    func write(_ data: Data, to path: String) throws {
        files.withLock { $0[path] = data }
    }

    func create(_ data: Data, at path: String) throws {
        try files.withLock { files in
            guard files[path] == nil else { throw FileExists(path: path) }
            files[path] = data
        }
    }

    subscript(path: String) -> Data? { files.withLock { $0[path] } }

    var paths: [String] { files.withLock { $0.keys.sorted() } }
}

/// A provider that answers every request with the same reply, and counts the requests.
final class FixedModel: ModelPort {
    private let reply: HTTPReply
    private let count = Mutex(0)

    init(_ reply: HTTPReply) {
        self.reply = reply
    }

    func send(_ body: Data, to endpoint: URL, key: APIKey) async throws(TransportFailure) -> HTTPReply {
        count.withLock { $0 += 1 }
        return reply
    }

    var calls: Int { count.withLock { $0 } }
}

/// The files of a generation: inputs, config, a secrets bundle with a key made at run time, and the norm list.
enum GenerateFiles {
    static let key = ["fake", "cmd", String(repeating: "q4", count: 8)].joined(separator: "-")

    static let inputs = Data("""
        {"trade": "piastrellista", "market": "it-IT",
         "occupations": [{"source": "ESCO", "uri": "http://data.europa.eu/esco/occupation/x1", "title": "piastrellista"}],
         "norms": [{"list": "elenco-prova", "id": "N-1", "title": "Posa di piastrelle", "name": "Norma N-1"}],
         "vocabulary": {"slots": ["anni"], "flags": [], "roles": [], "employerTypes": [], "acronyms": []},
         "normLists": ["list.json"]}
        """.utf8)

    static func config(key: String = "secret://model-provider-key") -> Data {
        Data("""
            {"endpoint": "https://example.invalid/v1/chat", "model": "example-model", "inputPricePerMillionTokensUSD": 2,
             "outputPricePerMillionTokensUSD": 10, "key": "\(key)"}
            """.utf8)
    }

    static let secrets = Data(#"{"model-provider-key": "\#(key)"}"#.utf8)

    static func all(config: Data = config(), secretsAt path: String = "secrets.json") -> [String: Data] {
        [
            "inputs.json": inputs, "config.json": config, path: secrets, "list.json": ToolFiles.list, "cv.json": ToolFiles.cv(),
            "ledger.jsonl": Data(),
        ]
    }

    /// The provider's answer that carries the tiler's CV, which passes the check with one warning.
    static let passing: HTTPReply = {
        let body: [String: Any] = [
            "choices": [["message": ["content": String(decoding: ToolFiles.cv(), as: UTF8.self)]]],
            "usage": ["prompt_tokens": 1_000, "completion_tokens": 500],
        ]
        let data = (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
        return HTTPReply(status: 200, body: data)
    }()

    static let now = Date(timeIntervalSince1970: 1_796_205_600)

    static func arguments(_ extra: [String] = ["--secrets", "secrets.json"]) -> [String] {
        ["generate", "--inputs", "inputs.json", "--config", "config.json", "--ledger", "ledger.jsonl", "--cap-usd", "5",
         "--out", "out"] + extra
    }
}

// MARK: - Arguments

/// A `generate` line the command refuses as a usage error, before it reads a file or sends a request.
struct GenerateUsageRow: Sendable, CustomTestStringConvertible {
    let name: String
    let arguments: [String]

    var testDescription: String { name }

    private static func replacing(_ option: String, with value: String?) -> [String] {
        var arguments = GenerateFiles.arguments()
        guard let index = arguments.firstIndex(of: option) else { return arguments }
        if let value {
            arguments[index + 1] = value
        } else {
            arguments.removeSubrange(index...(index + 1))
        }
        return arguments
    }

    static let rows: [GenerateUsageRow] = [
        GenerateUsageRow(name: "no spending limit", arguments: replacing("--cap-usd", with: nil)),
        GenerateUsageRow(name: "a limit of zero", arguments: replacing("--cap-usd", with: "0")),
        GenerateUsageRow(name: "a negative limit", arguments: replacing("--cap-usd", with: "-1")),
        GenerateUsageRow(name: "a limit in words", arguments: replacing("--cap-usd", with: "five")),
        GenerateUsageRow(name: "an endless limit", arguments: replacing("--cap-usd", with: "inf")),
        GenerateUsageRow(name: "no ledger", arguments: replacing("--ledger", with: nil)),
        GenerateUsageRow(name: "no output folder", arguments: replacing("--out", with: nil)),
        GenerateUsageRow(name: "no inputs", arguments: replacing("--inputs", with: nil)),
        GenerateUsageRow(name: "no config", arguments: replacing("--config", with: nil)),
        GenerateUsageRow(name: "an option given twice", arguments: GenerateFiles.arguments(["--out", "again"])),
        GenerateUsageRow(name: "the new-ledger flag given twice", arguments: GenerateFiles.arguments(["--new-ledger", "--new-ledger"])),
        GenerateUsageRow(name: "the new-ledger flag with a value", arguments: GenerateFiles.arguments(["--new-ledger", "yes"])),
        GenerateUsageRow(name: "the replace flag given twice", arguments: GenerateFiles.arguments(["--replace", "--replace"])),
        GenerateUsageRow(name: "the replace flag with a value", arguments: GenerateFiles.arguments(["--replace", "yes"])),
        GenerateUsageRow(name: "an unknown option", arguments: GenerateFiles.arguments(["--colour", "red"])),
        GenerateUsageRow(name: "two secrets bundles", arguments: GenerateFiles.arguments(["--secrets", "a.json", "b.json"])),
        GenerateUsageRow(
            name: "an argument before the options", arguments: ["generate", "extra"] + GenerateFiles.arguments().dropFirst()),
    ]
}

@Suite("trade-cv generate: the arguments, the secret and the files of a run")
struct GenerateCommandTests {
    private func run(
        _ arguments: [String], files: EdgeFiles = EdgeFiles(GenerateFiles.all()),
        model: FixedModel = FixedModel(GenerateFiles.passing), environment: [String: String] = [:]
    ) async -> Outcome {
        await TradeCVCommand.run(
            arguments, edge: Edge(files: files, model: model, environment: environment, now: GenerateFiles.now))
    }

    @Test("a wrong line is a usage error, and nothing is read or sent", arguments: GenerateUsageRow.rows)
    func usage(row: GenerateUsageRow) async {
        let model = FixedModel(GenerateFiles.passing)

        let outcome = await run(row.arguments, model: model)

        #expect(outcome.status == 2)
        #expect(outcome.standardError == TradeCVCommand.usage)
        #expect(model.calls == 0)
    }

    @Test("the usage shows the generate line")
    func usageShowsGenerate() {
        #expect(TradeCVCommand.usage.contains("trade-cv generate --inputs <inputs.json> --config <config.json>"))
    }

    @Test("a run asks once, writes the CV and the ledger, and prints the call")
    func generates() async throws {
        let files = EdgeFiles(GenerateFiles.all())
        let model = FixedModel(GenerateFiles.passing)

        let outcome = await run(GenerateFiles.arguments(), files: files, model: model)
        let written = try #require(files["out/piastrellista.it-IT.json"])

        #expect(outcome.status == 0)
        #expect(model.calls == 1)
        #expect(outcome.standardOutput.contains("piastrellista it-IT attempt 1/3"))
        #expect(files.paths.contains("ledger.jsonl"))
        #expect(String(decoding: written, as: UTF8.self).contains(#""promptVersion" : "\#(Prompt.version)""#))
    }

    @Test("a CV already written is refused unless --replace is given, and the usage documents the flag")
    func replaceFlag() async {
        let old = Data("a person's corrections".utf8)
        var all = GenerateFiles.all()
        all["out/piastrellista.it-IT.json"] = old
        let files = EdgeFiles(all)
        let model = FixedModel(GenerateFiles.passing)

        let refused = await run(GenerateFiles.arguments(["--secrets", "secrets.json"]), files: files, model: model)
        let kept = files["out/piastrellista.it-IT.json"] == old
        let replaced = await run(
            GenerateFiles.arguments(["--secrets", "secrets.json", "--replace"]), files: files, model: model)

        #expect(refused.status == 1)
        #expect(refused.standardError.contains("out/piastrellista.it-IT.json") && refused.standardError.contains("--replace"))
        #expect(kept)
        #expect(replaced.status == 0)
        #expect(model.calls == 1)
        #expect(files["out/piastrellista.it-IT.json"] != old)
        #expect(TradeCVCommand.usage.contains("[--replace]"))
    }

    @Test("a ledger that does not exist is refused without --new-ledger, and nothing is sent or created")
    func missingLedger() async {
        var all = GenerateFiles.all()
        all["ledger.jsonl"] = nil
        let files = EdgeFiles(all)
        let model = FixedModel(GenerateFiles.passing)

        let outcome = await run(GenerateFiles.arguments(), files: files, model: model)

        #expect(outcome.status == 1)
        #expect(outcome.standardError.contains("ledger.jsonl") && outcome.standardError.contains("--new-ledger"))
        #expect(model.calls == 0)
        #expect(files["ledger.jsonl"] == nil)
    }

    @Test("--new-ledger makes a new empty ledger and the run writes to it")
    func newLedger() async throws {
        var all = GenerateFiles.all()
        all["ledger.jsonl"] = nil
        let files = EdgeFiles(all)

        let outcome = await run(GenerateFiles.arguments(["--secrets", "secrets.json", "--new-ledger"]), files: files)
        let ledger = String(decoding: try #require(files["ledger.jsonl"]), as: UTF8.self)

        #expect(outcome.status == 0)
        #expect(ledger.split(separator: "\n").count == 2)
    }

    @Test("--new-ledger refuses a ledger that exists, and leaves it as it was")
    func newLedgerOverAnExistingOne() async {
        var all = GenerateFiles.all()
        all["ledger.jsonl"] = Data("{\"costUSD\":1}\n".utf8)
        let files = EdgeFiles(all)
        let model = FixedModel(GenerateFiles.passing)

        let outcome = await run(
            GenerateFiles.arguments(["--secrets", "secrets.json", "--new-ledger"]), files: files, model: model)

        #expect(outcome.status == 1)
        #expect(outcome.standardError.contains("ledger.jsonl") && outcome.standardError.contains("exists"))
        #expect(model.calls == 0)
        #expect(files["ledger.jsonl"] == Data("{\"costUSD\":1}\n".utf8))
    }

    @Test("with no --secrets, the bundle named by TRADE_CV_SECRETS holds the key")
    func secretsFromTheEnvironment() async {
        let files = EdgeFiles(GenerateFiles.all(secretsAt: "elsewhere.json"))

        let outcome = await run(
            GenerateFiles.arguments([]), files: files, environment: ["TRADE_CV_SECRETS": "elsewhere.json"])

        #expect(outcome.status == 0)
    }

    @Test("with no bundle at all, the run stops naming the secret, and nothing is sent")
    func noBundle() async {
        let model = FixedModel(GenerateFiles.passing)

        let outcome = await run(GenerateFiles.arguments([]), model: model)

        #expect(outcome.status == 1)
        #expect(outcome.standardError.contains("secret://model-provider-key"))
        #expect(outcome.standardError.contains("TRADE_CV_SECRETS"))
        #expect(model.calls == 0)
    }

    @Test("a bundle that cannot be read is refused naming the secret, and nothing is sent")
    func unreadableBundle() async {
        let model = FixedModel(GenerateFiles.passing)

        let outcome = await run(GenerateFiles.arguments(["--secrets", "missing.json"]), model: model)

        #expect(outcome.status == 1)
        #expect(outcome.standardError.contains("secret://model-provider-key"))
        #expect(model.calls == 0)
    }

    @Test("a plain key in the config is refused naming the file and the field, never the value")
    func plainKey() async {
        let model = FixedModel(GenerateFiles.passing)
        let files = EdgeFiles(GenerateFiles.all(config: GenerateFiles.config(key: GenerateFiles.key)))

        let outcome = await run(GenerateFiles.arguments(), files: files, model: model)
        let showsTheValue = (outcome.standardOutput + outcome.standardError).contains(GenerateFiles.key)

        #expect(outcome.status == 1)
        #expect(outcome.standardError.hasPrefix("error: config.json: key: "))
        #expect(!showsTheValue)
        #expect(model.calls == 0)
    }

    @Test("check and fill run the same through the edge")
    func checkThroughTheEdge() async {
        let arguments = ["check", "cv.json", "--norms", "list.json"]

        let outcome = await run(arguments)

        #expect(outcome == TradeCVCommand.run(arguments, reading: { try EdgeFiles(GenerateFiles.all()).read($0) }))
        #expect(outcome.status == 0)
    }
}
