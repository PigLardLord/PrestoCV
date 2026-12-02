import Foundation
import TradeCVGeneration
import TradeCVs

// MARK: - trade-cv generate

/// What a run reaches outside the process: the files, the provider, the environment and the clock. The executable
/// gives the real ones; a test gives doubles.
public struct Edge: Sendable {
    public let files: any FileSystem
    public let model: any ModelPort
    /// The variables the command reads: `TRADE_CV_SECRETS`, the path of the secrets bundle.
    public let environment: [String: String]
    public let now: Date

    public init(files: any FileSystem, model: any ModelPort, environment: [String: String], now: Date) {
        self.files = files
        self.model = model
        self.environment = environment
        self.now = now
    }
}

extension TradeCVCommand {
    /// The variable that names the secrets bundle when the line gives no `--secrets`.
    public static let secretsVariable = "TRADE_CV_SECRETS"

    /// Runs one command through the edge: `generate` asks the model, `check` and `fill` read their files there.
    public static func run(_ arguments: [String], edge: Edge) async -> Outcome {
        guard arguments.first == "generate" else {
            return run(arguments, reading: edge.files.read)
        }
        guard let line = GenerateLine(arguments) else {
            return Outcome(standardOutput: "", standardError: usage, status: 2)
        }
        do throws(Refusal) {
            let job = try job(of: line, edge: edge)
            let report = await Generation.run(job, model: edge.model, files: edge.files)
            return Outcome(standardOutput: report.output, standardError: report.error, status: report.status)
        } catch {
            return Outcome(standardOutput: "", standardError: "error: \(error.message)\n", status: 1)
        }
    }

    /// Loads and checks everything a run needs before its first call: the config, the key, the inputs and the norm
    /// lists, which the inputs name relative to their own folder.
    private static func job(of line: GenerateLine, edge: Edge) throws(Refusal) -> Job {
        try ledgerIsReady(line, files: edge.files)
        let config = try loaded(line.config, as: ModelConfig.decoded, files: edge.files)
        let key = try key(config.key, bundle: line.secrets ?? edge.environment[secretsVariable], files: edge.files)
        let inputsFile = try bytes(line.inputs, reading: edge.files.read)
        let inputs: GenerationInputs
        do throws(GenerationError) {
            inputs = try GenerationInputs.decoded(from: inputsFile)
        } catch {
            throw Refusal(message: "\(line.inputs): \(error.message)")
        }
        let folder = line.inputs.lastIndex(of: "/").map { String(line.inputs[...$0]) } ?? ""
        let listPaths = inputs.normListPaths.map { $0.hasPrefix("/") ? $0 : folder + $0 }
        return Job(
            inputs: inputs, inputsFile: inputsFile, norms: try lists(at: listPaths, reading: edge.files.read),
            config: config, key: key, capUSD: line.capUSD, ledgerPath: line.ledger, outputFolder: line.out, now: edge.now,
            replace: line.replace)
    }

    /// `--ledger` names a file that exists, so that a mistyped path never starts the spending again from zero;
    /// `--new-ledger` is the one way to make a new ledger, and it refuses a file that exists.
    private static func ledgerIsReady(_ line: GenerateLine, files: any FileSystem) throws(Refusal) {
        let exists = files.exists(line.ledger)
        if line.newLedger, exists {
            throw Refusal(message: "\(line.ledger): the ledger exists; --new-ledger makes a new one and never reuses a file")
        }
        if !line.newLedger, !exists {
            throw Refusal(message: "\(line.ledger): no such ledger; give a ledger that exists, or --new-ledger to make a new one")
        }
    }

    private static func loaded<Value>(
        _ path: String, as decode: (Data) throws(GenerationError) -> Value, files: any FileSystem
    ) throws(Refusal) -> Value {
        let data = try bytes(path, reading: files.read)
        do throws(GenerationError) {
            return try decode(data)
        } catch {
            throw Refusal(message: "\(path): \(error.message)")
        }
    }

    /// The key from the bundle. A refusal names the reference only: not the bundle's path, which may tell where
    /// secrets are kept, nor anything read in it.
    private static func key(_ reference: SecretReference, bundle path: String?, files: any FileSystem) throws(Refusal)
        -> APIKey {
        guard let path, !path.isEmpty else {
            throw Refusal(message: "\(reference): no secrets bundle: give --secrets <path> or set \(secretsVariable)")
        }
        let bundle: Data
        do {
            bundle = try files.read(path)
        } catch {
            throw Refusal(message: "\(reference): the secrets bundle cannot be read")
        }
        guard bundle.count <= maximumFileBytes else {
            throw Refusal(message: "\(reference): the secrets bundle is larger than any bundle")
        }
        do throws(GenerationError) {
            return try SecretBundle.resolve(reference, in: bundle)
        } catch {
            throw Refusal(message: error.message)
        }
    }
}

/// A `generate` line: each option once with one value, the cap a finite amount above 0, nothing else.
struct GenerateLine: Equatable {
    let inputs: String
    let config: String
    let ledger: String
    let capUSD: Double
    let out: String
    let secrets: String?
    /// `--new-ledger`: a flag with no value.
    let newLedger: Bool
    /// `--replace`: a flag with no value; a CV that passes may be written over an earlier one.
    let replace: Bool

    private static let required = ["--inputs", "--config", "--ledger", "--cap-usd", "--out"]
    /// The options that take no value, each at most once.
    private static let flagNames = ["--new-ledger", "--replace"]

    init?(_ arguments: [String]) {
        let flags = arguments.filter { Self.flagNames.contains($0) }
        guard arguments.first == "generate", Set(flags).count == flags.count,
              let options = Command.options(arguments.dropFirst().filter { !Self.flagNames.contains($0) }[...]),
              options.keys.allSatisfy({ Self.required.contains($0) || $0 == "--secrets" }),
              options.values.allSatisfy({ $0.count == 1 }) else { return nil }
        let value = { (option: String) in options[option]?.first }
        guard let inputs = value("--inputs"), let config = value("--config"), let ledger = value("--ledger"),
              let out = value("--out"), let cap = value("--cap-usd").flatMap({ Double($0) }), cap.isFinite, cap > 0 else {
            return nil
        }
        self.inputs = inputs
        self.config = config
        self.ledger = ledger
        capUSD = cap
        self.out = out
        secrets = value("--secrets")
        newLedger = flags.contains("--new-ledger")
        replace = flags.contains("--replace")
    }
}
