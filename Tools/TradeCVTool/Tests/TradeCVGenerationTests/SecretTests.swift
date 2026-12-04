import Foundation
import Testing
import TradeCVGeneration

// Each check of a message that could hold the key is a Bool first, so that a failure never prints the key, not even
// the fake one of these tests.

/// The folder of the sample config and the sample secrets bundle.
private let samples = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Samples")

/// A config file whose fields are `changes` over a valid one: a value is a JSON fragment, nil leaves the field out.
private func configFile(_ changes: [String: String?] = [:]) -> Data {
    var fields: [String: String] = [
        "endpoint": #""https://example.invalid/v1/chat""#, "model": #""example-model""#,
        "inputPricePerMillionTokensUSD": "2", "outputPricePerMillionTokensUSD": "10.0",
        "key": #""secret://model-provider-key""#,
    ]
    for (field, value) in changes {
        fields[field] = value
    }
    let entries = fields.sorted { $0.key < $1.key }.map { #""\#($0.key)": \#($0.value)"# }
    return Data(("{" + entries.joined(separator: ", ") + "}").utf8)
}

@Suite("Secrets: the config names the key, a bundle outside the repository holds it")
struct SecretTests {
    private let reference = SecretReference(name: "model-provider-key")

    @Test("a plain key in the config is refused at load time, naming the field and never the value")
    func plainKey() {
        let file = configFile(["key": #""\#(Fixture.key.value)""#])

        let error = #expect(throws: GenerationError.self) { try ModelConfig.decoded(from: file) }
        let message = error?.message ?? ""
        let namesTheField = message.hasPrefix("key: ")
        let showsTheValue = message.contains(Fixture.key.value)

        #expect(namesTheField)
        #expect(!showsTheValue)
    }

    @Test("the sample config names its key by reference, and the sample bundle resolves it")
    func samplesResolve() throws {
        let config = try ModelConfig.decoded(from: Data(contentsOf: samples.appendingPathComponent("config.sample.json")))
        let bundle = try Data(contentsOf: samples.appendingPathComponent("secrets.sample.json"))

        let key = try SecretBundle.resolve(config.key, in: bundle)
        let resolved = !key.value.isEmpty

        #expect(config.key == reference)
        #expect(config.endpoint.host == "example.invalid")
        #expect(resolved)
    }

    @Test("a name the bundle does not hold is refused, naming the name only")
    func missingName() {
        let bundle = Fixture.json(["another-key": Fixture.key.value])

        let error = #expect(throws: GenerationError.self) { try SecretBundle.resolve(reference, in: bundle) }
        let message = error?.message ?? ""
        let namesTheName = message.contains("secret://model-provider-key")
        let showsAValue = message.contains(Fixture.key.value) || message.contains("another-key")

        #expect(namesTheName)
        #expect(!showsAValue)
    }

    @Test("a value with a line break, which would split the authorization header, is refused without showing it")
    func lineBreakInTheValue() {
        let value = ["fake", "kx9", "q7z"].joined(separator: "\n")
        let bundle = Fixture.json(["model-provider-key": value])

        let error = #expect(throws: GenerationError.self) { try SecretBundle.resolve(reference, in: bundle) }
        let message = error?.message ?? ""
        let namesTheName = message.contains("secret://model-provider-key")
        let showsTheValue = message.contains("kx9") || message.contains("q7z")

        #expect(namesTheName)
        #expect(!showsTheValue)
    }

    @Test("a key with a space, which would end the key in the header, is refused without showing it")
    func spaceInTheValue() {
        let value = ["fake", "kx9 q7z"].joined(separator: "-")
        let bundle = Fixture.json(["model-provider-key": value])

        let error = #expect(throws: GenerationError.self) { try SecretBundle.resolve(reference, in: bundle) }
        let message = error?.message ?? ""
        let namesTheName = message.contains("secret://model-provider-key")
        let showsTheValue = message.contains("kx9") || message.contains("q7z")

        #expect(namesTheName)
        #expect(!showsTheValue)
    }

    @Test("a key prints as a mask, never as its value")
    func keyPrintsMasked() {
        let shown = "\(Fixture.key)" + String(reflecting: Fixture.key)
        let showsTheValue = shown.contains(Fixture.key.value)

        #expect(!showsTheValue)
    }

    @Test("a provider message that repeats the key shows a mask in its place")
    func providerRepeatsTheKey() async {
        let body = Fixture.json(["error": ["message": "invalid key " + Fixture.key.value]])
        let model = ScriptedModel([.success(HTTPReply(status: 401, body: body))])

        let report = await Generation.run(Fixture.job(), model: model, files: MemoryFiles())
        let showsTheKey = (report.output + report.error).contains(Fixture.key.value)
        let showsTheMask = report.error.contains("401") && report.error.contains("invalid key <secret>")

        #expect(report.status == 1)
        #expect(!showsTheKey)
        #expect(showsTheMask)
    }
}

/// A config the loader refuses, and the start of the refusal: the field it names.
struct ConfigRow: Sendable, CustomTestStringConvertible {
    let name: String
    let file: Data
    let start: String

    var testDescription: String { name }

    static let rows: [ConfigRow] = [
        ConfigRow(
            name: "an endpoint that is not https", file: configFile(["endpoint": #""http://example.invalid/v1""#]),
            start: "endpoint: "),
        ConfigRow(
            name: "a price of zero", file: configFile(["inputPricePerMillionTokensUSD": "0"]),
            start: "inputPricePerMillionTokensUSD: "),
        ConfigRow(
            name: "a price written as text", file: configFile(["outputPricePerMillionTokensUSD": #""10""#]),
            start: "outputPricePerMillionTokensUSD: "),
        ConfigRow(name: "a model left out", file: configFile(["model": nil]), start: "model: "),
        ConfigRow(name: "an empty model", file: configFile(["model": #""""#]), start: "model: "),
        ConfigRow(name: "a key the config does not have", file: configFile(["colour": #""red""#]), start: "colour: "),
        ConfigRow(
            name: "an endpoint with a user and a password",
            file: configFile(["endpoint": #""https://user:word@example.invalid/v1""#]), start: "endpoint: "),
        ConfigRow(
            name: "a price above a million", file: configFile(["inputPricePerMillionTokensUSD": "1000001"]),
            start: "inputPricePerMillionTokensUSD: "),
        ConfigRow(
            name: "a negative price", file: configFile(["outputPricePerMillionTokensUSD": "-1"]),
            start: "outputPricePerMillionTokensUSD: "),
        ConfigRow(name: "a control character in the model", file: configFile(["model": #""bad\u0007name""#]), start: "model: "),
        ConfigRow(name: "a line break in the model", file: configFile(["model": #""bad\nname""#]), start: "model: "),
        ConfigRow(
            name: "a reference name with a space", file: configFile(["key": #""secret://bad name""#]), start: "key: "),
        ConfigRow(
            name: "a reference name of 65 characters",
            file: configFile(["key": #""secret://\#(String(repeating: "a", count: 65))""#]), start: "key: "),
        ConfigRow(name: "a reference with no name", file: configFile(["key": #""secret://""#]), start: "key: "),
        ConfigRow(name: "a file that is not a JSON object", file: Data("[]".utf8), start: "the config is not a JSON object"),
    ]
}

@Suite("Config: the provider, the model, the prices and the key's reference")
struct ConfigTests {
    @Test("a valid config gives its values")
    func valid() throws {
        let config = try ModelConfig.decoded(from: configFile())

        #expect(config == Fixture.config)
    }

    @Test("a config with a wrong field is refused, naming the field", arguments: ConfigRow.rows)
    func refused(row: ConfigRow) {
        let error = #expect(throws: GenerationError.self) { try ModelConfig.decoded(from: row.file) }

        #expect(error?.message.hasPrefix(row.start) == true)
    }
}
