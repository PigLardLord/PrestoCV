import Foundation
import Testing
import TradeCVGeneration

private let modelLine = #""origin": "model", "source": "model""#

/// The tiler's CV with every line's provenance replaced by `origin` and `source`, which are JSON fragments.
private func cv(origin: String, source: String) -> String {
    Fixture.cv().replacingOccurrences(of: modelLine, with: #""origin": \#(origin), "source": \#(source)"#)
}

private let escoURI = "http://data.europa.eu/esco/occupation/x1"

/// True when `text` holds a control character, which a terminal would act on. Line breaks the run prints are cut first.
private func hasControl(_ text: String) -> Bool {
    text.unicodeScalars.contains { $0.properties.generalCategory == .control && $0 != "\n" }
}

@Suite("Provenance of the lines: the model's claim is checked against the occupations of the material")
struct LineSourceTests {
    @Test("lines taken from an occupation of the material, or written by the model, pass")
    func valid() async {
        let fromESCO = cv(origin: #""ESCO""#, source: #""\#(escoURI)""#)
        for content in [fromESCO, Fixture.cv()] {
            let model = ScriptedModel([.success(Fixture.reply(content))])

            let report = await Generation.run(Fixture.job(), model: model, files: MemoryFiles())

            #expect(report.status == 0)
        }
    }

    @Test("a CV whose vocabulary adds an acronym to the material's is refused: no brand passes for an acronym")
    func addedAcronymRefused() async {
        let added = Fixture.cv(role: #"{"neutral": "Posa di pavimenti MAPEI"}"#, acronyms: #"["DPI", "MAPEI"]"#)
        let model = ScriptedModel(Array(repeating: .success(Fixture.reply(added)), count: 3))
        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(), model: model, files: files)

        let faults = files.text("out/rejected/piastrellista.it-IT.faults.txt") ?? ""
        #expect(report.status == 1)
        #expect(faults.contains("vocabulary: copy the material's vocabulary unchanged, its acronyms included"))
        #expect(!faults.contains("statesAFact"), "the CV's own list lets the brand through the fact check: only the material's counts")
    }

    @Test("the origin written, which is for a person's lines, is refused and named")
    func writtenRefused() async {
        let model = ScriptedModel(Array(repeating: .success(Fixture.reply(cv(origin: #""written""#, source: #""pilot""#))), count: 3))

        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(), model: model, files: files)
        let faults = files.text("out/rejected/piastrellista.it-IT.faults.txt") ?? ""

        #expect(report.status == 1)
        #expect(faults.contains("origin: \"written\" is no origin of a generated CV"))
    }

    @Test("a line that names an occupation which the material does not hold is refused")
    func unlistedOccupation() async {
        let content = cv(origin: #""ESCO""#, source: #""http://data.europa.eu/esco/occupation/zzz""#)
        let model = ScriptedModel(Array(repeating: .success(Fixture.reply(content)), count: 3))

        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(), model: model, files: files)
        let faults = files.text("out/rejected/piastrellista.it-IT.faults.txt") ?? ""

        #expect(report.status == 1)
        #expect(faults.contains("is not a ESCO occupation of the material"))
    }

    @Test("an origin that names another source than the occupation's is refused")
    func otherSource() async {
        let content = cv(origin: #""ROME""#, source: #""\#(escoURI)""#)
        let model = ScriptedModel(Array(repeating: .success(Fixture.reply(content)), count: 3))

        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(), model: model, files: files)
        let faults = files.text("out/rejected/piastrellista.it-IT.faults.txt") ?? ""

        #expect(report.status == 1)
        #expect(faults.contains("is not a ROME occupation of the material"))
    }

    @Test("the origin model with another source than model is refused")
    func modelWithASource() async {
        let model = ScriptedModel(Array(repeating: .success(Fixture.reply(cv(origin: #""model""#, source: #""pilot""#))), count: 3))

        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(), model: model, files: files)
        let faults = files.text("out/rejected/piastrellista.it-IT.faults.txt") ?? ""

        #expect(report.status == 1)
        #expect(faults.contains("a line of the origin model has the source \"model\""))
    }

    @Test("a defect in the provenance goes back to the model with its place, and the next reply that fixes it passes")
    func defectGetsItsFix() async throws {
        let model = ScriptedModel([
            .success(Fixture.reply(cv(origin: #""written""#, source: #""pilot""#))), .success(Fixture.reply(Fixture.cv())),
        ])
        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(), model: model, files: files)
        let retry = try #require(model.bodies.map(Fixture.messages(of:)).last?.last)

        #expect(report.status == 0)
        #expect(model.calls == 2)
        #expect(retry.contains("- summary.junior.s1 origin: \"written\" is no origin"))
        #expect(retry.contains("- roles.r1 origin: "))
        #expect(files.paths.contains("out/piastrellista.it-IT.json"))
    }
}

@Suite("Faults: what the model wrote never reaches the terminal, a file or the next request raw")
struct FaultCleaningTests {
    private static let hostile = "x\u{1B}[31mred\nline\u{7}end"

    private func hostileCV() -> String {
        let source = String(String(decoding: Fixture.json([Self.hostile]), as: UTF8.self).dropFirst().dropLast())
        return cv(origin: #""ESCO""#, source: source)
    }

    @Test("a fault that quotes control characters shows none, in the output, the retry and the faults file")
    func cleaned() async throws {
        let model = ScriptedModel(Array(repeating: .success(Fixture.reply(hostileCV())), count: 3))
        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(), model: model, files: files)
        let retry = try #require(model.bodies.map(Fixture.messages(of:)).last?.last)
        let faultsFile = files.text("out/rejected/piastrellista.it-IT.faults.txt") ?? ""
        let leaks = hasControl(report.output)
            || hasControl(report.error)
            || hasControl(retry)
            || hasControl(faultsFile)

        #expect(report.status == 1)
        #expect(faultsFile.contains("is not a ESCO occupation of the material"))
        #expect(!leaks)
        #expect(!faultsFile.isEmpty)
    }

    @Test("a decoding fault that quotes a key of the reply shows no control character, anywhere")
    func decodingFaultCleaned() async throws {
        let hostileKey = #"{"\u001b]0;pwn\u0007k": 1, "#
        let reply = hostileKey + Fixture.cv().dropFirst()
        let model = ScriptedModel(Array(repeating: .success(Fixture.reply(reply)), count: 3))
        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(), model: model, files: files)
        let faultsFile = files.text("out/rejected/piastrellista.it-IT.faults.txt") ?? ""
        let retry = try #require(model.bodies.map(Fixture.messages(of:)).last?.last)
        let leaks = hasControl(report.output) || hasControl(report.error) || hasControl(retry) || hasControl(faultsFile)

        #expect(report.status == 1)
        #expect(faultsFile == "]0;pwn k: the form has no key  ]0;pwn k\n")
        #expect(report.output.contains("attempt 1 refused: ]0;pwn k: the form has no key  ]0;pwn k\n"))
        #expect(!leaks)
    }

    @Test("a transport failure that repeats the key shows a mask in its place, in the output and the ledger")
    func transportMasksTheKey() async {
        let model = ScriptedModel([.failure(TransportFailure(message: "reset while sending \(Fixture.key.value) to the host"))])
        let files = MemoryFiles()

        let report = await Generation.run(Fixture.job(), model: model, files: files)
        let shown = report.output + report.error + (files.text("ledger.jsonl") ?? "")
        let showsTheKey = shown.contains(Fixture.key.value)
        let showsTheMask = report.error.contains("reset while sending <secret> to the host")

        #expect(report.status == 1)
        #expect(!showsTheKey)
        #expect(showsTheMask)
    }
}

@Suite("A CV already written is never written over unless --replace is given")
struct ReplaceTests {
    private let path = "out/piastrellista.it-IT.json"
    private let old = Data("a person's corrections".utf8)

    @Test("without --replace the run asks nothing, spends nothing, names the file and leaves it as it was")
    func refused() async {
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))])
        let files = MemoryFiles([path: old])

        let report = await Generation.run(Fixture.job(), model: model, files: files)

        #expect(report.status == 1)
        #expect(model.calls == 0)
        #expect(report.error.contains(path) && report.error.contains("--replace"))
        #expect(files[path] == old)
        #expect(files["ledger.jsonl"] == nil)
    }

    @Test("a file that appears between the check and the write stays as it was, and the CV is set aside beside it")
    func appearsLate() async {
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))])
        let files = MemoryFiles(appearsAfterCheck: [path: old])

        let report = await Generation.run(Fixture.job(), model: model, files: files)
        let aside = "out/piastrellista.it-IT.new-1.json"

        #expect(report.status == 1)
        #expect(files[path] == old)
        #expect(files[aside] != nil)
        #expect(report.error.contains(aside) && report.error.contains(path))
        // The bytes are the CV a run that may replace would have written, in full.
        let replaced = MemoryFiles()
        _ = await Generation.run(
            Fixture.job(replace: true), model: ScriptedModel([.success(Fixture.reply(Fixture.cv()))]), files: replaced)
        #expect(files[aside] == replaced[path])
        #expect(files[aside]?.isEmpty == false)
    }

    @Test("the warnings of the CV that was set aside are printed, cleaned, before the stop")
    func setAsideWarnings() async {
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))])
        let files = MemoryFiles(appearsAfterCheck: [path: old])

        let report = await Generation.run(Fixture.job(), model: model, files: files)

        #expect(report.output.contains("warning roles.r2"))
    }

    @Test("with 999 copies set aside the run stops naming the reason, and nothing is written over")
    func capOfCopies() async {
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))])
        var existing = [String: Data]()
        for number in 1...Limits.setAsideCopies {
            existing["out/piastrellista.it-IT.new-\(number).json"] = Data("copy \(number)".utf8)
        }
        let files = MemoryFiles(existing, appearsAfterCheck: [path: old])

        let report = await Generation.run(Fixture.job(), model: model, files: files)

        #expect(report.status == 1)
        #expect(report.error.contains("999 copies are already set aside"))
        #expect(files[path] == old)
        for (name, bytes) in existing { #expect(files[name] == bytes) }
        #expect(files.paths.count == existing.count + 2)  // the copies, the CV that was there, the ledger
    }

    @Test("a set-aside copy that cannot be made for another reason stops the run naming that reason and the file")
    func otherFailure() async {
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))])
        let copy = "out/piastrellista.it-IT.new-1.json"
        let files = MemoryFiles(appearsAfterCheck: [path: old], uncreatable: [copy])

        let report = await Generation.run(Fixture.job(), model: model, files: files)

        #expect(report.status == 1)
        #expect(report.error.contains("cannot be written to \(copy)"))
        #expect(report.error.contains("Unwritable"))
        #expect(files[path] == old)
        #expect(files[copy] == nil)
    }

    @Test("a second set-aside CV takes the next number and never overwrites the first")
    func nextNumber() async {
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))])
        let first = Data("an earlier CV set aside".utf8)
        let files = MemoryFiles(
            ["out/piastrellista.it-IT.new-1.json": first],
            appearsAfterCheck: [path: old])

        let report = await Generation.run(Fixture.job(), model: model, files: files)

        #expect(report.status == 1)
        #expect(files["out/piastrellista.it-IT.new-1.json"] == first)
        #expect(files["out/piastrellista.it-IT.new-2.json"] != nil)
        #expect(report.error.contains("new-2.json"))
    }

    @Test("with --replace the CV that passes is written over the old one")
    func replaced() async {
        let model = ScriptedModel([.success(Fixture.reply(Fixture.cv()))])
        let files = MemoryFiles([path: old])

        let report = await Generation.run(Fixture.job(replace: true), model: model, files: files)

        #expect(report.status == 0)
        #expect(model.calls == 1)
        #expect(files[path] != old)
    }
}
