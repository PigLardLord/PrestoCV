import Foundation
import Testing
import TradeCVGeneration
import TradeCVs

@Suite("Retries: a refused reply goes back with its faults, at most 3 calls")
struct RetryTests {
    @Test("a CV that passes on the first reply takes 1 call and is written, a warning alone does not refuse it")
    func passesFirst() async {
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))])
        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(), model: model, files: files)

        #expect(model.calls == 1)
        #expect(report.status == 0)
        #expect(files.paths == ["ledger.jsonl", "out/piastrellista.it-IT.json"])
        #expect(report.output.contains("warning roles.r2 onlyGendered"))
    }

    @Test("a CV that passes on the third reply takes 3 calls, and each retry carries the faults of the reply before")
    func passesThird() async throws {
        let model = ScriptedModel([
            .success(Fixture.reply(Fixture.factCV)), .success(Fixture.reply(Fixture.cv(skills: false))),
            .success(Fixture.reply(Fixture.cv())),
        ])
        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(), model: model, files: files)
        let requests = model.bodies.map(Fixture.messages(of:))

        #expect(model.calls == 3)
        #expect(report.status == 0)
        try #require(requests.map(\.count) == [2, 4, 4])
        #expect(requests[1].last?.contains("roles.r1 statesAFact") == true)
        #expect(requests[2].last?.contains("skills: the field is missing") == true)
        #expect(requests[2][2] == "assistant: " + Fixture.cv(skills: false))
        #expect(files.paths == ["ledger.jsonl", "out/piastrellista.it-IT.json"])
    }

    @Test("a CV refused three times is set aside with its faults, and nothing is written with the CVs that pass")
    func refusedThreeTimes() async {
        let model = ScriptedModel(Array(repeating: .success(Fixture.reply(Fixture.factCV)), count: 4))
        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(), model: model, files: files)

        #expect(model.calls == 3)
        #expect(report.status == 1)
        #expect(files.paths == [
            "ledger.jsonl", "out/rejected/piastrellista.it-IT.faults.txt", "out/rejected/piastrellista.it-IT.json",
        ])
        #expect(files.text("out/rejected/piastrellista.it-IT.json") == Fixture.factCV)
        #expect(files.text("out/rejected/piastrellista.it-IT.faults.txt")?.contains("roles.r1 statesAFact") == true)
    }

    @Test("a transport error stops the run after 1 call, with no retry, and the ledger keeps the call")
    func transportError() async throws {
        let model = ScriptedModel([
            .failure(TransportFailure(message: "the connection was reset")), .success(Fixture.reply(Fixture.cv())),
        ])
        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(), model: model, files: files)
        let spent = try Ledger.spent(files["ledger.jsonl"] ?? Data())

        #expect(model.calls == 1)
        #expect(report.status == 1)
        #expect(report.error.contains("the connection was reset"))
        #expect(abs(spent - Fixture.worstCase) < 1e-12)
    }

    @Test("an HTTP error stops the run after 1 call, with its status and the provider's message cut to 200 characters")
    func httpError() async {
        let body = Fixture.json(["error": ["message": String(repeating: "m", count: 300)]])
        let model = ScriptedModel([.success(HTTPReply(status: 429, body: body)), .success(Fixture.reply(Fixture.cv()))])
        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(), model: model, files: files)

        #expect(model.calls == 1)
        #expect(report.status == 1)
        #expect(report.error.contains("429"))
        #expect(report.error.contains(String(repeating: "m", count: 200)))
        #expect(!report.error.contains(String(repeating: "m", count: 201)))
        #expect(files.paths == ["ledger.jsonl"])
    }

    @Test("a transport error's message is cut to 200 characters too")
    func transportMessageIsCut() async {
        let model = ScriptedModel([.failure(TransportFailure(message: String(repeating: "c", count: 300)))])

        let report = await Generation.run(Fixture.job(), model: model, files: MemoryFiles())

        #expect(report.error.contains(String(repeating: "c", count: 200)))
        #expect(!report.error.contains(String(repeating: "c", count: 201)))
    }

    @Test("an answer over 1 MiB is refused without being decoded, and its worst case stays in the ledger")
    func hugeAnswer() async throws {
        let reply = Fixture.padded(Fixture.reply(Fixture.cv()), to: Limits.replyBytes + 1)
        let model = ScriptedModel([.success(reply), .success(Fixture.reply(Fixture.cv()))])
        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(), model: model, files: files)
        let spent = try Ledger.spent(files["ledger.jsonl"] ?? Data())

        #expect(reply.body.count == Limits.replyBytes + 1)
        #expect(model.calls == 1)
        #expect(report.status == 1)
        #expect(report.error.contains("1 MiB"))
        #expect(files.paths == ["ledger.jsonl"])
        #expect(abs(spent - Fixture.worstCase) < 1e-12)
    }

    @Test("an answer of exactly 1 MiB is read")
    func answerAtTheLimit() async {
        let reply = Fixture.padded(Fixture.reply(Fixture.cv()), to: Limits.replyBytes)
        let model = ScriptedModel([.success(reply)])

        let report = await Generation.run(Fixture.job(), model: model, files: MemoryFiles())

        #expect(reply.body.count == Limits.replyBytes)
        #expect(report.status == 0)
    }

    @Test("the request is sent with the key it resolved")
    func keyReachesThePort() async {
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))])

        _ = await Generation.run(Fixture.job(), model: model, files: MemoryFiles())
        // A Bool, so that a failure never prints the key.
        let sentTheKey = model.keys == [Fixture.key]

        #expect(sentTheKey)
    }
}

@Suite("Provenance: written by the command, never taken from the reply")
struct ProvenanceTests {
    @Test("the reply's own provenance is replaced by the prompt version, the day and the hash of the inputs")
    func replaced() async throws {
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))])
        let files = MemoryFiles()

        _ = await Generation.run(Fixture.job(), model: model, files: files)
        let cv = try TradeCV.decoded(from: files["out/piastrellista.it-IT.json"] ?? Data())
        let expected = Generation.provenance(inputsFile: Fixture.inputsFile, now: Fixture.now)

        #expect(cv.provenance == expected)
        #expect(expected.promptVersion == Prompt.version && expected.date == "2026-12-02")
        #expect(expected.inputsHash.count == 64 && expected.inputsHash.allSatisfy(\.isHexDigit))
    }

    @Test("the hash changes when the inputs change")
    func hashFollowsTheInputs() {
        let first = Generation.provenance(inputsFile: Fixture.inputsFile, now: Fixture.now)
        let second = Generation.provenance(inputsFile: Data(#"{"trade": "elettricista"}"#.utf8), now: Fixture.now)

        #expect(first.inputsHash != second.inputsHash)
    }

    @Test(
        "SHA-256 gives the standard's digests",
        arguments: [
            ("", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
            ("abc", "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"),
            (
                "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq",
                "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"
            ),
        ])
    func digest(text: String, hex: String) {
        #expect(SHA256.hex(Data(text.utf8)) == hex)
    }
}
