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
    /// `--replace`: a CV that passes may be written over the file of an earlier one.
    public let replace: Bool

    public init(
        inputs: GenerationInputs, inputsFile: Data, norms: [NormList], config: ModelConfig, key: APIKey, capUSD: Double,
        ledgerPath: String, outputFolder: String, now: Date, replace: Bool = false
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
        self.replace = replace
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

    mutating func attempts(model: any ModelPort) async -> GenerationReport {
        if let refusal = existingCV() {
            return stop(refusal, settingAside: nil)
        }
        do {
            try files.prepareAppend(job.ledgerPath)
        } catch {
            return stop("\(job.ledgerPath): the ledger cannot be opened for append: \(error)", settingAside: nil)
        }
        var retry: Retry?
        for attempt in 1...Limits.callsPerTradeAndMarket {
            let body = ChatExchange.body(
                model: job.config.model, messages: Prompt.messages(material: job.inputs.material, retry: retry),
                maxTokens: Limits.generationOutputTokens)
            let estimate = Limits.estimatedTokens(of: body)
            let limit = Limits.inputTokens(attempt: attempt)
            guard estimate <= limit else {
                return stop(
                    "attempt \(attempt): the request holds about \(estimate) tokens, over the limit of \(limit); "
                        + "nothing was sent", settingAside: retry)
            }
            let booking: Call
            switch reserve(attempt: attempt, requestBytes: body.count) {
            case .booked(let call): booking = call
            case .refused(let refusal): return stop(refusal, settingAside: retry)
            }
            let answer: Result<HTTPReply, TransportFailure>
            do {
                answer = .success(try await model.send(body, to: job.config.endpoint, key: job.key))
            } catch {
                answer = .failure(error)
            }
            let reply: HTTPReply
            switch answer {
            case .success(let value):
                reply = value
            case .failure(let failure):
                printCall(booking, usage: nil, note: "the request failed, so the worst case stays")
                let said = ChatExchange.cut(ChatExchange.printable(failure.message, hiding: job.key))
                return stop("attempt \(attempt): the request failed: \(said)", settingAside: retry)
            }
            guard reply.body.count <= Limits.replyBytes else {
                printCall(booking, usage: nil, note: "the answer is over 1 MiB and was not read, so the worst case stays")
                return stop(
                    "attempt \(attempt): the provider's answer is larger than 1 MiB; it was not read", settingAside: retry)
            }
            if let failure = correct(booking, usage: ChatExchange.usage(of: reply.body)) {
                return stop(failure, settingAside: retry)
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
            case .refused(let found):
                // A fault quotes the model's own text: cleaned here, once, wherever it comes from, so that no path skips it.
                let faults = found.map { ChatExchange.printable($0, hiding: job.key) }
                output += faults.map { "\(heading) attempt \(attempt) refused: \($0)\n" }.joined()
                retry = Retry(previousReply: content, faults: faults)
            }
        }
        return stop("the check refused the CV \(Limits.callsPerTradeAndMarket) times", settingAside: retry)
    }

    // MARK: The money

    /// One call as the run knows it before it is sent.
    private struct Call {
        let attempt: Int
        /// The ledger's sum before the call.
        let spent: Double
        let worstCase: Double
        let requestBytes: Int
    }

    private func line(
        _ call: Call, kind: LedgerLine.Kind, inputTokens: Int, outputTokens: Int, cost: Double, noCounts: Bool
    ) -> LedgerLine {
        LedgerLine(
            time: job.now.formatted(.iso8601), purpose: "generation", model: job.config.model, trade: job.inputs.trade,
            market: job.inputs.market.rawValue, attempt: call.attempt, inputTokens: inputTokens, outputTokens: outputTokens,
            costUSD: cost, worstCaseRecorded: noCounts, kind: kind)
    }

    private enum Reservation {
        case booked(Call)
        case refused(String)
    }

    /// Reads the ledger's sum, checks the cap and books the call's worst case, all under one exclusive lock on the
    /// ledger: a second run on the same ledger waits, then reads a sum that holds this call. Nothing is booked, and so
    /// nothing may be sent, when the answer is a refusal.
    private func reserve(attempt: Int, requestBytes: Int) -> Reservation {
        let worstCase = job.config.prices.worstCase(requestBytes: requestBytes, outputLimit: Limits.generationOutputTokens)
        var outcome: Reservation?
        do {
            try files.appendDeciding(to: job.ledgerPath) { contents in
                let spent: Double
                do throws(GenerationError) {
                    spent = try Ledger.spent(contents)
                } catch {
                    outcome = .refused("\(job.ledgerPath): \(error.message)")
                    return nil
                }
                guard spent + worstCase <= job.capUSD else {
                    outcome = .refused(
                        "attempt \(attempt): the worst case of the call would pass the cap: spent \(usd(spent)) USD, worst "
                            + "case \(usd(worstCase)) USD, cap \(usd(job.capUSD)) USD; nothing was sent")
                    return nil
                }
                let call = Call(attempt: attempt, spent: spent, worstCase: worstCase, requestBytes: requestBytes)
                outcome = .booked(call)
                return Ledger.encoded(line(
                    call, kind: .worstCase, inputTokens: requestBytes, outputTokens: Limits.generationOutputTokens,
                    cost: worstCase, noCounts: false))
            }
        } catch {
            return .refused(
                "\(job.ledgerPath): the line of attempt \(attempt) cannot be read or written; nothing was sent: \(error)")
        }
        return outcome ?? .refused("\(job.ledgerPath): the line of attempt \(attempt) was not booked; nothing was sent")
    }

    /// Corrects the booked worst case to the cost of the provider's counts, or by 0 when the answer gives none, and
    /// prints the call. Returns the refusal when the correction cannot be written.
    private mutating func correct(_ call: Call, usage: Usage?) -> String? {
        let cost = usage.map { job.config.prices.cost(inputTokens: $0.inputTokens, outputTokens: $0.outputTokens) }
        let correction = line(
            call, kind: .correction, inputTokens: usage?.inputTokens ?? 0, outputTokens: usage?.outputTokens ?? 0,
            cost: cost.map { $0 - call.worstCase } ?? 0, noCounts: usage == nil)
        do {
            try files.append(Ledger.encoded(correction), to: job.ledgerPath)
        } catch {
            return "\(job.ledgerPath): the correction of attempt \(call.attempt) cannot be written, and the call cost "
                + "\(usd(cost ?? call.worstCase)) USD against \(usd(call.worstCase)) booked: add it by hand before the next "
                + "run: \(error)"
        }
        printCall(call, usage: usage, note: usage == nil ? "the answer gave no token counts, so the worst case stays" : nil)
        return nil
    }

    /// The line a call prints: the provider's counts, or the worst case when there are none.
    private mutating func printCall(_ call: Call, usage: Usage?, note: String?) {
        let inputTokens = usage?.inputTokens ?? call.requestBytes
        let outputTokens = usage?.outputTokens ?? Limits.generationOutputTokens
        let cost = usage == nil ? call.worstCase : job.config.prices.cost(inputTokens: inputTokens, outputTokens: outputTokens)
        let counted = note.map { ", worst case recorded: \($0)" } ?? ""
        output += "\(heading) attempt \(call.attempt)/\(Limits.callsPerTradeAndMarket): input \(inputTokens) tokens, output "
            + "\(outputTokens) tokens, cost \(usd(cost)) USD, spent \(usd(call.spent + cost)) USD, cap "
            + "\(usd(job.capUSD)) USD" + counted + "\n"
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
        if cv.vocabulary != job.inputs.vocabulary {
            faults.append("vocabulary: copy the material's vocabulary unchanged, its acronyms included")
        }
        faults += LineSources.faults(of: cv, occupations: job.inputs.occupations)
        let found = TradeCVs.faults(of: cv, norms: job.norms)
        let shown = { (fault: Fault) in "\(fault.place) \(fault.kind.rawValue): \(fault.reason)" }
        faults += found.filter { !$0.isWarning }.map(shown)
        guard faults.isEmpty else { return .refused(faults: faults) }
        // A warning quotes the model's own text too: nothing of it reaches the terminal raw.
        let clean = { (text: String) in ChatExchange.printable(text, hiding: job.key) }
        return .passed(cv: data, warnings: found.filter(\.isWarning).map(shown).map(clean))
    }

    // MARK: The end of a run

    /// A CV already written where this one would go: it may hold a person's corrections, so it is never written over
    /// unless the run was given `--replace`. Checked before the first call, so that nothing is spent for a CV that
    /// could not be written. A file that appears after this check is met at the write.
    private func existingCV() -> String? {
        let path = file(name + ".json")
        guard !job.replace, files.exists(path) else { return nil }
        return "\(path): a CV is already there, and it may hold corrections; nothing was written: give --replace to write over it"
    }

    private mutating func pass(_ cv: Data, warnings: [String]) -> GenerationReport {
        let path = file(name + ".json")
        do {
            if job.replace {
                try files.write(cv, to: path)
            } else {
                try files.create(cv, at: path)
            }
        } catch is FileExists {
            return setAside(cv, because: path, warnings: warnings)
        } catch {
            return stop("\(path): the CV passed and cannot be written: \(error)", settingAside: nil)
        }
        output += warnings.map { "warning \($0)\n" }.joined() + "written \(path)\n"
        return GenerationReport(output: output, error: "", status: 0)
    }

    /// A file appeared where the CV was to go, after the check: it stays as it was, and the CV, which was paid for, is
    /// made beside it as `<name>.new-<n>.json`, with the first number that is free.
    private mutating func setAside(_ cv: Data, because path: String, warnings: [String]) -> GenerationReport {
        output += warnings.map { "warning \($0)\n" }.joined()
        let refusal = "\(path): a CV is already there, and it may hold corrections; it was left as it was"
        for number in 1...Limits.setAsideCopies {
            let copy = file("\(name).new-\(number).json")
            do {
                try files.create(cv, at: copy)
                return stop("\(refusal); the new CV is in \(copy)", settingAside: nil)
            } catch is FileExists {
                continue
            } catch {
                return stop("\(refusal); the new CV cannot be written to \(copy): \(error)", settingAside: nil)
            }
        }
        return stop("\(refusal); \(Limits.setAsideCopies) copies are already set aside, so the new CV was not written", settingAside: nil)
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
