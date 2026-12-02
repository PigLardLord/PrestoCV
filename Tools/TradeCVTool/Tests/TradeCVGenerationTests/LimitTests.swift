import Foundation
import Testing
import TradeCVGeneration
import TradeCVs

@Suite("Limits: no call passes the input limit or the spending cap")
struct LimitTests {
    @Test("the limits are the issue's: 6,000 input tokens, 8,000 and 3,000 output tokens, 3 calls")
    func limits() {
        #expect(Limits.inputTokens == 6_000)
        #expect(Limits.generationOutputTokens == 8_000)
        #expect(Limits.reviewOutputTokens == 3_000)
        #expect(Limits.callsPerTradeAndMarket == 3)
    }

    @Test(
        "the tokens of a request are its UTF-8 bytes divided by 3, rounded up",
        arguments: [(0, 0), (1, 1), (3, 1), (4, 2), (18_000, 6_000), (18_001, 6_001)])
    func estimate(bytes: Int, tokens: Int) {
        #expect(Limits.estimatedTokens(of: Data(count: bytes)) == tokens)
    }

    @Test("the cost of a call is its tokens times the prices per million")
    func cost() {
        #expect(abs(Fixture.prices.cost(inputTokens: 1_000, outputTokens: 500) - 0.007) < 1e-12)
    }

    @Test("the worst case of a call is the input limit and the output limit at the prices")
    func worstCase() {
        #expect(abs(Fixture.prices.worstCase(outputLimit: Limits.generationOutputTokens) - Fixture.worstCase) < 1e-12)
    }

    @Test("a request over 6,000 estimated tokens is refused and nothing is sent")
    func oversizedRequest() async {
        let big = GenerationInputs(
            trade: "piastrellista", market: .italy, normListPaths: [], material: String(repeating: "a", count: 18_001))
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))])
        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(inputs: big), model: model, files: files)

        #expect(model.calls == 0)
        #expect(report.status == 1)
        #expect(report.error.contains("6000"))
        #expect(files.paths.isEmpty)
    }

    @Test("a call whose worst case would pass the cap is not made, and the run says the sum, the worst case and the cap")
    func overTheCap() async {
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))])
        let files = MemoryFiles(["ledger.jsonl": Data(Fixture.ledgerLine(costUSD: 4.95).utf8)])

        let report = await Generation.run(Fixture.job(capUSD: 5), model: model, files: files)

        #expect(model.calls == 0)
        #expect(report.status == 1)
        #expect(report.error.contains("4.9500") && report.error.contains("0.0920") && report.error.contains("5.0000"))
        #expect(files.paths == ["ledger.jsonl"])
    }

    @Test("a call whose worst case fits under the cap is made")
    func underTheCap() async {
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))])
        let files = MemoryFiles(["ledger.jsonl": Data(Fixture.ledgerLine(costUSD: 4.9).utf8)])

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
            market: "it-IT", attempt: 1, inputTokens: 1_000, outputTokens: 500, costUSD: 0.007, worstCaseRecorded: false)

        let written = String(decoding: Ledger.encoded(line), as: UTF8.self)
        let spent = try Ledger.spent(Data(written.utf8))

        #expect(written.hasSuffix("}\n") && written.count { $0 == "\n" } == 1)
        #expect(spent == 0.007)
    }

    @Test("the line of a call is written before its reply is read")
    func lineBeforeReply() async {
        let log = EventLog()
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))], log: log)
        let files = MemoryFiles(log: log)

        _ = await Generation.run(Fixture.job(), model: model, files: files)

        #expect(log.all == ["read ledger.jsonl", "send", "append ledger.jsonl", "write out/piastrellista.it-IT.json"])
    }

    @Test("a reply that is not the provider's form still leaves its line in the ledger")
    func lineOfAnUnreadableReply() async throws {
        let model = ScriptedModel([.success(HTTPReply(status: 200, body: Data("<html>".utf8)))])
        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(), model: model, files: files)
        let spent = try Ledger.spent(files["ledger.jsonl"] ?? Data())

        #expect(report.status == 1)
        #expect(abs(spent - Fixture.worstCase) < 1e-12)
    }

    @Test("a reply without token counts records the worst case and says so")
    func replyWithoutCounts() async throws {
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv(), usage: nil))])
        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(), model: model, files: files)
        let line = try JSONDecoder().decode(LedgerLine.self, from: files["ledger.jsonl"] ?? Data())

        #expect(abs(line.costUSD - Fixture.worstCase) < 1e-12)
        #expect(line.worstCaseRecorded)
        #expect(report.output.contains("worst case recorded"))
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
}
