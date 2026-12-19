import Foundation
import Testing
import TradeCVGeneration
import TradeCVs

@Suite("Limits: no call passes the input limit or the spending cap")
struct LimitTests {
    @Test("the limits are the issue's: 8,000 input tokens (24,000 for a retry), 14,000 and 3,000 output tokens, 3 calls")
    func limits() {
        #expect(Limits.firstInputTokens == 8_000)
        #expect(Limits.retryInputTokens == 24_000)
        #expect(Limits.replyBytes == 1_048_576)
        #expect(Limits.generationOutputTokens == 14_000)
        #expect(Limits.reviewOutputTokens == 3_000)
        #expect(Limits.callsPerTradeAndMarket == 3)
    }

    @Test("a retry has room for a first request, a full-size reply and the faults")
    func retryHoldsRequestReplyAndFaults() {
        #expect(Limits.retryInputTokens >= Limits.firstInputTokens + Limits.generationOutputTokens + 2_000)
    }

    @Test(
        "the tokens of a request are its UTF-8 bytes divided by 3, rounded up",
        arguments: [(0, 0), (1, 1), (3, 1), (4, 2), (24_000, 8_000), (24_001, 8_001)])
    func estimate(bytes: Int, tokens: Int) {
        #expect(Limits.estimatedTokens(of: Data(count: bytes)) == tokens)
    }

    @Test("the cost of a call is its tokens times the prices per million")
    func cost() {
        #expect(abs(Fixture.prices.cost(inputTokens: 1_000, outputTokens: 500) - 0.007) < 1e-12)
    }

    @Test("the worst case of a call is the request's bytes as input tokens and the output limit, at the prices")
    func worstCase() {
        let worst = Fixture.prices.worstCase(requestBytes: 4_000, outputLimit: Limits.generationOutputTokens)

        #expect(abs(worst - 0.148) < 1e-12)
    }

    @Test("a call fits under the cap by its request's bytes, not by the input limit")
    func worstCaseFollowsTheBytes() async {
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))])
        // Room for the worst case of these bytes and 0.001 more, which is less than the worst case of the input limit.
        let spent = 5 - Fixture.worstCase - 0.001
        let files = MemoryFiles(["ledger.jsonl": Data(Fixture.ledgerLine(costUSD: spent).utf8)])

        let report = await Generation.run(Fixture.job(capUSD: 5), model: model, files: files)

        #expect(model.calls == 1)
        #expect(report.status == 0)
    }

    @Test("a retry that carries a reply of about 8,000 tokens and its faults is sent")
    func retryUnderItsLimit() async throws {
        let reply = String(repeating: "a", count: 24_000)
        let model = ScriptedModel([.success(Fixture.reply(reply)), .success(Fixture.reply(Fixture.cv()))])

        let report = await Generation.run(Fixture.job(), model: model, files: MemoryFiles())

        try #require(model.calls == 2)
        #expect(Limits.estimatedTokens(of: model.bodies[1]) > Limits.firstInputTokens)
        #expect(report.status == 0)
    }

    @Test("a retry over 24,000 estimated tokens is refused unsent, and the reply before it is set aside")
    func retryOverItsLimit() async {
        let reply = String(repeating: "a", count: 74_000)
        let model = ScriptedModel([.success(Fixture.reply(reply)), .success(Fixture.reply(Fixture.cv()))])
        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(), model: model, files: files)

        #expect(model.calls == 1)
        #expect(report.status == 1)
        #expect(report.error.contains("attempt 2") && report.error.contains("24000"))
        #expect(files.text("out/rejected/piastrellista.it-IT.json") == reply)
    }

    @Test("a request over 8,000 estimated tokens is refused and nothing is sent")
    func oversizedRequest() async {
        let big = GenerationInputs(
            trade: "piastrellista", market: .italy, normListPaths: [], vocabulary: Fixture.vocabulary,
            material: String(repeating: "a", count: 24_001))
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))])
        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(inputs: big), model: model, files: files)

        #expect(model.calls == 0)
        #expect(report.status == 1)
        #expect(report.error.contains("8000"))
        #expect(files.paths == ["ledger.jsonl"])
    }

    @Test("a call whose worst case would pass the cap is not made, and the run says the sum, the worst case and the cap")
    func overTheCap() async {
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))])
        let files = MemoryFiles(["ledger.jsonl": Data(Fixture.ledgerLine(costUSD: 4.95).utf8)])

        let report = await Generation.run(Fixture.job(capUSD: 5), model: model, files: files)

        #expect(model.calls == 0)
        #expect(report.status == 1)
        #expect(report.error.contains("4.9500") && report.error.contains(Fixture.shown(Fixture.worstCase))
                && report.error.contains("5.0000"))
        #expect(files.paths == ["ledger.jsonl"])
    }

    @Test("a call whose worst case fits under the cap is made")
    func underTheCap() async {
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))])
        // A cent under the cap with the worst case added, whatever the length of the rules the request sends.
        let spent = 5 - Fixture.worstCase - 0.01
        let files = MemoryFiles(["ledger.jsonl": Data(Fixture.ledgerLine(costUSD: spent).utf8)])

        let report = await Generation.run(Fixture.job(capUSD: 5), model: model, files: files)

        #expect(model.calls == 1)
        #expect(report.status == 0)
    }
}

@Suite("Ledger: one line per call, summed across runs")
struct LedgerTests {
    @Test("the spent sum adds the cost of every line")
    func sum() throws {
        let ledger = Data([0.5, 1.25, 0.125].map(Fixture.ledgerLine(costUSD:)).joined().utf8)

        let spent = try Ledger.spent(ledger)

        #expect(spent == 1.875)
    }

    @Test("a line the sum cannot read stops it, naming the line")
    func unreadableLine() {
        let ledger = Data((Fixture.ledgerLine(costUSD: 0.5) + "half a line\n").utf8)

        let error = #expect(throws: GenerationError.self) { try Ledger.spent(ledger) }

        #expect(error?.message.contains("line 2") == true)
    }

    @Test("a line the ledger writes is one line, and its cost reads back")
    func lineReadsBack() throws {
        let line = LedgerLine(
            time: "2026-12-02T10:00:00Z", purpose: "generation", model: "example-model", trade: "piastrellista",
            market: "it-IT", attempt: 1, inputTokens: 1_000, outputTokens: 500, costUSD: 0.007, worstCaseRecorded: false,
            kind: .worstCase)

        let written = String(decoding: Ledger.encoded(line), as: UTF8.self)
        let spent = try Ledger.spent(Data(written.utf8))

        #expect(written.hasSuffix("}\n") && written.count { $0 == "\n" } == 1)
        #expect(spent == 0.007)
    }

    @Test("the ledger is made ready before the first call, and each call's worst case is booked before it is sent")
    func lineBeforeTheCall() async {
        let log = EventLog()
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))], log: log)
        let files = MemoryFiles(log: log)

        _ = await Generation.run(Fixture.job(), model: model, files: files)

        #expect(log.all == [
            "prepare ledger.jsonl", "read ledger.jsonl", "append ledger.jsonl", "send", "append ledger.jsonl",
            "create out/piastrellista.it-IT.json",
        ])
    }

    @Test("a call leaves two lines: its worst case, then a correction to what the provider counted")
    func twoLines() async throws {
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))])
        let files = MemoryFiles()

        _ = await run(model, files)
        let lines = try ledgerLines(files)
        let real = Fixture.prices.cost(inputTokens: 1_000, outputTokens: 500)

        try #require(lines.count == 2)
        #expect(lines[0].kind == .worstCase)
        #expect(abs(lines[0].costUSD - Fixture.worstCase) < 1e-12)
        #expect(lines[1].kind == .correction)
        #expect(abs(lines[1].costUSD - (real - Fixture.worstCase)) < 1e-12)
        #expect(lines[1].inputTokens == 1_000 && lines[1].outputTokens == 500)
        #expect(abs(try Ledger.spent(files["ledger.jsonl"] ?? Data()) - real) < 1e-12)
    }

    @Test("the sum adds a correction, which is negative, and refuses any other line below zero")
    func negativeCorrection() {
        let correction = Ledger.encoded(line(cost: -0.05, kind: .correction))
        let booked = Ledger.encoded(line(cost: 0.09, kind: .worstCase))
        let forged = Ledger.encoded(line(cost: -0.05, kind: .worstCase))

        let sum = try? Ledger.spent(booked + correction)
        let refused = try? Ledger.spent(booked + forged)

        #expect(sum.map { abs($0 - 0.04) < 1e-12 } == true)
        #expect(refused == nil)
    }

    @Test("a port that fails during the call leaves the worst case of the call in the ledger")
    func failureLeavesTheWorstCase() async throws {
        let model = ScriptedModel([.failure(TransportFailure(message: "the connection was reset"))])
        let files = MemoryFiles()

        _ = await run(model, files)
        let lines = try ledgerLines(files)

        try #require(lines.map(\.kind) == [.worstCase])
        #expect(abs(lines[0].costUSD - Fixture.worstCase) < 1e-12)
    }

    @Test("a ledger that cannot be opened for append stops the run with no call")
    func unwritableLedger() async throws {
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))])
        let files = MemoryFiles(unwritableLedger: true)

        let report = await run(model, files)

        #expect(model.calls == 0)
        #expect(report.status == 1)
        #expect(report.error.contains("ledger.jsonl") && report.error.contains("append"))
    }

    @Test("a reply that is not the provider's form still leaves its worst case in the ledger")
    func lineOfAnUnreadableReply() async throws {
        let model = ScriptedModel([.success(HTTPReply(status: 200, body: Data("<html>".utf8)))])
        let files = MemoryFiles()

        let report = await run(model, files)
        let spent = try Ledger.spent(files["ledger.jsonl"] ?? Data())

        #expect(report.status == 1)
        #expect(abs(spent - Fixture.worstCase) < 1e-12)
    }

    @Test("a reply without token counts corrects by 0, keeps the worst case and says so")
    func replyWithoutCounts() async throws {
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv(), usage: nil))])
        let files = MemoryFiles()

        let report = await run(model, files)
        let lines = try ledgerLines(files)

        try #require(lines.count == 2)
        #expect(lines[1].costUSD == 0)
        #expect(lines[1].worstCaseRecorded)
        #expect(abs(try Ledger.spent(files["ledger.jsonl"] ?? Data()) - Fixture.worstCase) < 1e-12)
        #expect(report.output.contains("worst case recorded"))
    }

    @Test("a reply whose usage holds only the prompt tokens counts as having no counts")
    func replyWithOnlyPromptTokens() async throws {
        let content = Fixture.cv()
        let body: [String: Any] = [
            "choices": [["message": ["content": content]]], "usage": ["prompt_tokens": 1_000],
        ]
        let model = ScriptedModel([.success(HTTPReply(status: 200, body: Fixture.json(body)))])
        let files = MemoryFiles()

        let report = await run(model, files)
        let lines = try ledgerLines(files)

        try #require(lines.count == 2)
        #expect(lines[1].costUSD == 0 && lines[1].worstCaseRecorded)
        #expect(report.output.contains("worst case recorded"))
    }

    @Test("several runs on one ledger stop at the cap: the run whose worst case would pass it makes no call")
    func runsCrossTheCap() async {
        let usage = Usage(inputTokens: 10_000, outputTokens: 5_000)
        let model = ScriptedModel(Array(repeating: .success(Fixture.reply(Fixture.cv(), usage: usage)), count: 6))
        let files = MemoryFiles()
        var statuses: [Int32] = []

        // 0.07 a call, and a cap 0.01 under what the fifth call would book: 0.28 spent and its worst case. The fourth
        // books 0.21 and the same worst case, under the cap. The worst case follows the bytes of the rules.
        let cap = 0.27 + Fixture.worstCase
        for _ in 1...5 {
            statuses.append(await Generation.run(Fixture.job(capUSD: cap, replace: true), model: model, files: files).status)
        }
        let spent = try? Ledger.spent(files["ledger.jsonl"] ?? Data())

        #expect(statuses == [0, 0, 0, 0, 1])
        #expect(model.calls == 4)
        #expect(spent.map { abs($0 - 0.28) < 1e-9 } == true)
    }

    @Test(
        "a cap stop on a later attempt sets aside the reply before it, with its faults",
        arguments: [
            (usages: [Usage(inputTokens: 10_000, outputTokens: 5_000)], attempt: 2, aside: Fixture.factCV),
            (
                usages: [Usage(inputTokens: 1_000, outputTokens: 500), Usage(inputTokens: 10_000, outputTokens: 4_000)],
                attempt: 3, aside: Fixture.cv(skills: false)
            ),
        ])
    func capStopSetsAside(usages: [Usage], attempt: Int, aside: String) async {
        let replies = [Fixture.factCV, Fixture.cv(skills: false)]
        let script = usages.indices.map { Result<HTTPReply, TransportFailure>.success(Fixture.reply(replies[$0], usage: usages[$0])) }
        let model = ScriptedModel(script)
        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(capUSD: 0.2), model: model, files: files)

        #expect(model.calls == attempt - 1)
        #expect(report.status == 1)
        #expect(report.error.contains("attempt \(attempt): the worst case of the call would pass the cap"))
        #expect(files.text("out/rejected/piastrellista.it-IT.json") == aside)
        #expect(files.text("out/rejected/piastrellista.it-IT.faults.txt")?.isEmpty == false)
    }

    @Test("each call prints the trade, the market, the attempt, the tokens, the cost, the total spent and the cap")
    func printedLine() async {
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))])
        let files = MemoryFiles(["ledger.jsonl": Data(Fixture.ledgerLine(costUSD: 1).utf8)])

        let report = await Generation.run(Fixture.job(), model: model, files: files)

        #expect(report.output.contains(
            "piastrellista it-IT attempt 1/3: input 1000 tokens, output 500 tokens, cost 0.0070 USD, spent 1.0070 USD, "
                + "cap 5.0000 USD"))
    }

    // MARK: Helpers

    private func run(_ model: ScriptedModel, _ files: MemoryFiles) async -> GenerationReport {
        await Generation.run(Fixture.job(), model: model, files: files)
    }

    private func ledgerLines(_ files: MemoryFiles) throws -> [LedgerLine] {
        try String(decoding: files["ledger.jsonl"] ?? Data(), as: UTF8.self).split(separator: "\n").map {
            try JSONDecoder().decode(LedgerLine.self, from: Data($0.utf8))
        }
    }

    private func line(cost: Double, kind: LedgerLine.Kind) -> LedgerLine {
        LedgerLine(
            time: "2026-12-02T10:00:00Z", purpose: "generation", model: "example-model", trade: "piastrellista",
            market: "it-IT", attempt: 1, inputTokens: 1, outputTokens: 1, costUSD: cost, worstCaseRecorded: false, kind: kind)
    }
}
