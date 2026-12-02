import Foundation
import TradeCVs

// MARK: - One trade in one market

/// What a run needs, loaded and checked by the command before the first call.
public struct Job: Sendable {
    public let inputs: GenerationInputs
    /// The bytes of the inputs file, which the provenance hashes.
    public let inputsFile: Data
    /// The market's norm lists, which the check compares the CV's norms with.
    public let norms: [NormList]
    public let config: ModelConfig
    public let key: APIKey
    /// The most the ledger may sum, in US dollars, with the worst case of the next call.
    public let capUSD: Double
    public let ledgerPath: String
    public let outputFolder: String
    public let now: Date

    public init(
        inputs: GenerationInputs, inputsFile: Data, norms: [NormList], config: ModelConfig, key: APIKey, capUSD: Double,
        ledgerPath: String, outputFolder: String, now: Date
    ) {
        self.inputs = inputs
        self.inputsFile = inputsFile
        self.norms = norms
        self.config = config
        self.key = key
        self.capUSD = capUSD
        self.ledgerPath = ledgerPath
        self.outputFolder = outputFolder
        self.now = now
    }
}

/// What a run printed, its error, and its status: 0 when the CV passed and was written, 1 otherwise.
public struct GenerationReport: Sendable, Equatable {
    public let output: String
    public let error: String
    public let status: Int32
}

/// The generation of one trade's whole CV: at most `Limits.callsPerTradeAndMarket` calls, each under the input limit
/// and the cap, each in the ledger before its reply is read; a refused reply goes back with its faults.
public enum Generation {
    /// How the CV was written: the prompt's version, the day in UTC, and the SHA-256 of the inputs file and the rules.
    public static func provenance(inputsFile: Data, now: Date) -> Provenance {
        Provenance(
            promptVersion: Prompt.version, date: now.formatted(.iso8601.year().month().day()),
            inputsHash: SHA256.hex(inputsFile + Data(Prompt.system.utf8)))
    }

    public static func run(_ job: Job, model: any ModelPort, files: any FileSystem) async -> GenerationReport {
        var run = Run(job: job, files: files)
        return await run.attempts(model: model)
    }
}

/// What the check made of a reply: the CV to write with its warnings, or the faults to send back.
private enum Judgement {
    case passed(cv: Data, warnings: [String])
    case refused(faults: [String])
}

/// The state of one run: what it printed so far.
private struct Run {
    let job: Job
    let files: any FileSystem
    var output = ""

    init(job: Job, files: any FileSystem) {
        self.job = job
        self.files = files
    }

    /// `piastrellista.it-IT`: the name of the files the run writes.
    private var name: String { "\(job.inputs.trade).\(job.inputs.market.rawValue)" }
    private var heading: String { "\(job.inputs.trade) \(job.inputs.market.rawValue)" }
    private var worstCase: Double { job.config.prices.worstCase(outputLimit: Limits.generationOutputTokens) }

    mutating func attempts(model: any ModelPort) async -> GenerationReport {
        var retry: Retry?
        for attempt in 1...Limits.callsPerTradeAndMarket {
            let body = ChatExchange.body(
                model: job.config.model, messages: Prompt.messages(material: job.inputs.material, retry: retry),
                maxTokens: Limits.generationOutputTokens)
            let estimate = Limits.estimatedTokens(of: body)
            guard estimate <= Limits.inputTokens else {
                return stop(
                    "attempt \(attempt): the request holds about \(estimate) tokens, over the limit of "
                        + "\(Limits.inputTokens); nothing was sent", settingAside: retry)
            }
            let spent: Double
            switch ledgerSum() {
            case .success(let sum): spent = sum
            case .failure(let error): return stop(error.message, settingAside: retry)
            }
            guard spent + worstCase <= job.capUSD else {
                return stop(
                    "attempt \(attempt): the worst case of the call would pass the cap: spent \(usd(spent)) USD, worst "
                        + "case \(usd(worstCase)) USD, cap \(usd(job.capUSD)) USD; nothing was sent", settingAside: retry)
            }
            let answer: Result<HTTPReply, TransportFailure>
            do {
                answer = .success(try await model.send(body, to: job.config.endpoint, key: job.key))
            } catch {
                answer = .failure(error)
            }
            if let failure = record(answer, attempt: attempt, spent: spent) {
                return stop(failure, settingAside: retry)
            }
            let reply: HTTPReply
            switch answer {
            case .success(let value):
                reply = value
            case .failure(let failure):
                let said = String(ChatExchange.printable(failure.message, hiding: job.key).prefix(ChatExchange.messageCharacters))
                return stop("attempt \(attempt): the request failed: \(said)", settingAside: retry)
            }
            guard (200..<300).contains(reply.status) else {
                let said = ChatExchange.providerMessage(of: reply.body, hiding: job.key)
                return stop("attempt \(attempt): the provider answered \(reply.status): \(said)", settingAside: retry)
            }
            guard let content = ChatExchange.content(of: reply.body) else {
                return stop(
                    "attempt \(attempt): the provider's answer holds no message in the chat completions form",
                    settingAside: retry)
            }
            switch judge(content) {
            case .passed(let cv, let warnings):
                return pass(cv, warnings: warnings)
            case .refused(let faults):
                output += faults.map { "\(heading) attempt \(attempt) refused: \($0)\n" }.joined()
                retry = Retry(previousReply: content, faults: faults)
            }
        }
        return stop("the check refused the CV \(Limits.callsPerTradeAndMarket) times", settingAside: retry)
    }

    // MARK: The money

    private func ledgerSum() -> Result<Double, GenerationError> {
        let contents: Data
        do {
            contents = try files.readIfPresent(job.ledgerPath) ?? Data()
        } catch {
            return .failure(GenerationError(message: "\(job.ledgerPath): the ledger cannot be read: \(error)"))
        }
        do throws(GenerationError) {
            return .success(try Ledger.spent(contents))
        } catch {
            return .failure(GenerationError(message: "\(job.ledgerPath): \(error.message)"))
        }
    }

    /// Writes the line of a call to the ledger and prints it: the provider's counts, or the worst case when the answer
    /// gives none. Returns the refusal when the line cannot be written.
    private mutating func record(_ answer: Result<HTTPReply, TransportFailure>, attempt: Int, spent: Double) -> String? {
        let usage: Usage?
        switch answer {
        case .success(let reply): usage = ChatExchange.usage(of: reply.body)
        case .failure: usage = nil
        }
        let inputTokens = usage?.inputTokens ?? Limits.inputTokens
        let outputTokens = usage?.outputTokens ?? Limits.generationOutputTokens
        let cost = job.config.prices.cost(inputTokens: inputTokens, outputTokens: outputTokens)
        let line = LedgerLine(
            time: job.now.formatted(.iso8601), purpose: "generation", model: job.config.model, trade: job.inputs.trade,
            market: job.inputs.market.rawValue, attempt: attempt, inputTokens: inputTokens, outputTokens: outputTokens,
            costUSD: cost, worstCaseRecorded: usage == nil)
        do {
            try files.append(Ledger.encoded(line), to: job.ledgerPath)
        } catch {
            return "\(job.ledgerPath): the line of attempt \(attempt) cannot be written, and the call cost up to "
                + "\(usd(cost)) USD: add it by hand before the next run: \(error)"
        }
        let counted = usage == nil ? ", worst case recorded: the answer gave no token counts" : ""
        output += "\(heading) attempt \(attempt)/\(Limits.callsPerTradeAndMarket): input \(inputTokens) tokens, output "
            + "\(outputTokens) tokens, cost \(usd(cost)) USD, spent \(usd(spent + cost)) USD, cap \(usd(job.capUSD)) USD"
            + counted + "\n"
        return nil
    }

    // MARK: The reply

    /// Reads the reply as the form with the run's own provenance, and checks it against the material and the norms.
    private func judge(_ content: String) -> Judgement {
        guard var object = JSONValue.parsed(Data(content.utf8))?.object else {
            return .refused(faults: ["the reply is not one JSON object"])
        }
        let provenance = Generation.provenance(inputsFile: job.inputsFile, now: job.now)
        object["provenance"] = .object([
            "promptVersion": .string(provenance.promptVersion), "date": .string(provenance.date),
            "inputsHash": .string(provenance.inputsHash),
        ])
        let data = JSONValue.object(object).encoded(pretty: true) + Data("\n".utf8)
        let cv: TradeCV
        do throws(FormError) {
            cv = try TradeCV.decoded(from: data)
        } catch {
            return .refused(faults: [error.path.isEmpty ? error.reason : "\(error.path): \(error.reason)"])
        }
        var faults: [String] = []
        if cv.trade != job.inputs.trade {
            faults.append("trade: write the trade of the material, \(job.inputs.trade)")
        }
        if cv.market != job.inputs.market {
            faults.append("market: write the market of the material, \(job.inputs.market.rawValue)")
        }
        let found = TradeCVs.faults(of: cv, norms: job.norms)
        let shown = { (fault: Fault) in "\(fault.place) \(fault.kind.rawValue): \(fault.reason)" }
        faults += found.filter { !$0.isWarning }.map(shown)
        guard faults.isEmpty else { return .refused(faults: faults) }
        return .passed(cv: data, warnings: found.filter(\.isWarning).map(shown))
    }

    // MARK: The end of a run

    private mutating func pass(_ cv: Data, warnings: [String]) -> GenerationReport {
        let path = file(name + ".json")
        do {
            try files.write(cv, to: path)
        } catch {
            return stop("\(path): the CV passed and cannot be written: \(error)", settingAside: nil)
        }
        output += warnings.map { "warning \($0)\n" }.joined() + "written \(path)\n"
        return GenerationReport(output: output, error: "", status: 0)
    }

    /// Ends the run with an error. The last refused reply, when there is one, is set aside with its faults.
    private mutating func stop(_ message: String, settingAside retry: Retry?) -> GenerationReport {
        var printed = "error: \(heading): \(message)\n"
        if let retry {
            let cv = file("rejected/\(name).json")
            let faults = file("rejected/\(name).faults.txt")
            do {
                try files.write(Data(retry.previousReply.utf8), to: cv)
                try files.write(Data(retry.faults.map { $0 + "\n" }.joined().utf8), to: faults)
                output += "set aside \(cv) and \(faults)\n"
            } catch {
                printed += "error: \(cv): the last refused reply cannot be set aside: \(error)\n"
            }
        }
        return GenerationReport(output: output, error: printed, status: 1)
    }

    private func file(_ name: String) -> String {
        job.outputFolder.hasSuffix("/") ? job.outputFolder + name : job.outputFolder + "/" + name
    }

    private func usd(_ amount: Double) -> String {
        String(format: "%.4f", amount)
    }
}
