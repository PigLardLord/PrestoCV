import Foundation
import Testing
import TradeCVGeneration
import TradeCVs

/// A reply of the provider and what the run reads in it: the message, and the token counts when both are there.
struct ReplyRow: Sendable, CustomTestStringConvertible {
    let name: String
    let body: String
    let content: String?
    let usage: Usage?

    var testDescription: String { name }

    static let rows: [ReplyRow] = [
        ReplyRow(
            name: "a message and both counts",
            body: #"{"choices": [{"message": {"content": "{}"}}], "usage": {"prompt_tokens": 10, "completion_tokens": 20}}"#,
            content: "{}", usage: Usage(inputTokens: 10, outputTokens: 20)),
        ReplyRow(name: "no counts", body: #"{"choices": [{"message": {"content": "{}"}}]}"#, content: "{}", usage: nil),
        ReplyRow(
            name: "one count only", body: #"{"choices": [{"message": {"content": "{}"}}], "usage": {"prompt_tokens": 10}}"#,
            content: "{}", usage: nil),
        ReplyRow(
            name: "a negative count",
            body: #"{"choices": [{"message": {"content": "{}"}}], "usage": {"prompt_tokens": -1, "completion_tokens": 20}}"#,
            content: "{}", usage: nil),
        ReplyRow(name: "a body that is not JSON", body: "<html>busy</html>", content: nil, usage: nil),
        ReplyRow(name: "a null message", body: #"{"choices": [{"message": {"content": null}}]}"#, content: nil, usage: nil),
        ReplyRow(name: "no choices", body: #"{"choices": []}"#, content: nil, usage: nil),
    ]
}

/// The body of a refused request and the provider's message the run prints of it.
struct ProviderMessageRow: Sendable, CustomTestStringConvertible {
    let name: String
    let body: String
    let message: String

    var testDescription: String { name }

    static let rows: [ProviderMessageRow] = [
        ProviderMessageRow(name: "an error object", body: #"{"error": {"message": "rate limited"}}"#, message: "rate limited"),
        ProviderMessageRow(name: "an error string", body: #"{"error": "bad request"}"#, message: "bad request"),
        ProviderMessageRow(name: "a message at the top", body: #"{"message": "quota"}"#, message: "quota"),
        ProviderMessageRow(name: "plain text", body: "Service Unavailable", message: "Service Unavailable"),
        ProviderMessageRow(name: "a line break and an escape", body: "one\ntwo\u{1B}[0m", message: "one two [0m"),
        ProviderMessageRow(
            name: "a long text, cut", body: String(repeating: "m", count: 300), message: String(repeating: "m", count: 200)),
        ProviderMessageRow(name: "an empty body", body: "", message: "no message"),
    ]
}

@Suite("Exchange: the request body and the provider's reply")
struct ExchangeTests {
    @Test("the body names the model, the output limit and the messages in order")
    func body() throws {
        let messages = [ChatMessage(role: .system, content: "rules"), ChatMessage(role: .user, content: "material")]

        let body = ChatExchange.body(model: "example-model", messages: messages, maxTokens: 8_000)
        let object = try JSONSerialization.jsonObject(with: body) as? [String: Any]
        let sent = (object?["messages"] as? [[String: String]]) ?? []

        #expect(object?["model"] as? String == "example-model")
        #expect(object?["max_tokens"] as? Int == 8_000)
        #expect(sent == [["role": "system", "content": "rules"], ["role": "user", "content": "material"]])
        #expect(object?.keys.sorted() == ["max_tokens", "messages", "model"])
    }

    @Test("a reply gives its message and its token counts", arguments: ReplyRow.rows)
    func reply(row: ReplyRow) {
        let body = Data(row.body.utf8)

        #expect(ChatExchange.content(of: body) == row.content)
        #expect(ChatExchange.usage(of: body) == row.usage)
    }

    @Test(
        "a refused request gives the provider's message, on one line and at most 200 characters",
        arguments: ProviderMessageRow.rows)
    func providerMessage(row: ProviderMessageRow) {
        let message = ChatExchange.providerMessage(of: Data(row.body.utf8), hiding: Fixture.key)

        #expect(message == row.message)
    }
}

@Suite("Exchange: what the run prints of the provider")
struct MessageTests {
    @Test("a text is cut to 200 characters, and a shorter one is left whole", arguments: [(300, 200), (200, 200), (5, 5)])
    func cut(length: Int, kept: Int) {
        #expect(ChatExchange.cut(String(repeating: "m", count: length)).count == kept)
    }

    @Test("the provider's message and the connection's message are cut by the same helper")
    func bothAreCut() {
        let long = String(repeating: "m", count: 300)
        let body = Fixture.json(["error": ["message": long]])

        #expect(ChatExchange.providerMessage(of: body, hiding: Fixture.key) == ChatExchange.cut(long))
    }
}

@Suite("Prompt: the rules, the material, and a refused reply sent back")
struct PromptTests {
    @Test("a first request holds the rules and the material")
    func first() {
        let messages = Prompt.messages(material: "the material", retry: nil)

        #expect(messages.map(\.role) == [.system, .user])
        #expect(messages.first?.content == Prompt.system)
        #expect(messages.last?.content.contains("the material") == true)
    }

    @Test("the rules ask for one JSON object in the form, with no fact about a person")
    func rules() {
        #expect(Prompt.system.contains("JSON"))
        #expect(Prompt.system.contains("schemaVersion"))
        #expect(Prompt.system.contains("{slot}"))
    }

    @Test("the rules ask for three wordings for each reader of a line, one of a core line, and a skill's short name")
    func threeWordings() {
        #expect(Prompt.system.contains("a pair that counts as one wording"))
        #expect(Prompt.system.contains(
            "A person who gave a gender reads the pairs of a line that has some, a person who gave none the neutral "
                + "wordings"))
        #expect(Prompt.system.contains(
            "Every summary sentence and role line that is not core has three different wordings for each reader"))
        #expect(Prompt.system.contains("A core line has one wording for each reader"))
        #expect(Prompt.system.contains(#"A skill is {"id", "name", "requires", "core", "origin", "source"}"#))
        #expect(!Prompt.system.contains("exactly three wordings"), "the rule of three wordings for every line is gone")
    }

    @Test("the rules write the years with their noun in every band, and the first sentence in one pattern")
    func yearsAndTheFirstSentence() {
        #expect(Prompt.system.contains("{years|anno|anni}"))
        #expect(Prompt.system.contains("{slot|one|other}"))
        #expect(!Prompt.system.contains("in the experienced and senior bands only"), "a junior's one year has its noun")
        #expect(Prompt.system.contains("its neutral wordings start from the years"))
        #expect(Prompt.system.contains(#"no wording says "profile""#))
        #expect(Prompt.system.contains("with no level word (junior, senior): the years say it"))
        #expect(
            !Prompt.system.contains("with the level word of the market's ads"), "the years say the level, never a word")
    }

    @Test("the rules give the trade's name for a man and for a woman, which heads the CV")
    func genderedNames() {
        #expect(Prompt.system.contains(#""names": {"shown", "masculine", "feminine", "aliases"}"#))
        #expect(Prompt.system.contains(#""masculine" and "feminine" head the CV ("Cuoco", "Cuoca")"#))
        #expect(
            !Prompt.system.contains("its masculine and feminine forms among them"), "the gendered names have keys")
    }

    @Test("the rules keep the duties of a level and no tacked-on teamwork or padding")
    func levelAndFiller() {
        #expect(Prompt.system.contains("then the lines of the person's band"))
        #expect(Prompt.system.contains("never a task anyone of the trade does"))
        #expect(Prompt.system.contains("a teamwork phrase tacked onto a duty"))
        #expect(Prompt.system.contains("the recipes of the house are followed, never proposed"))
        #expect(Prompt.system.contains("lines enough for six to eight duties"))
        #expect(Prompt.system.contains(#"padding ("of every kind:" before a list"#))
    }

    @Test("the rules put leading first for the experienced and seniors, and a junior's after the trade's duties")
    func leadingFirst() {
        #expect(Prompt.system.contains("the duty of leading is the first duty of the experienced and seniors"))
        #expect(Prompt.system.contains("and a junior's comes after the trade's, in the words of the level"))
        #expect(!Prompt.system.contains("the first duty at every level"), "a junior first does the work of the trade")
        #expect(Prompt.system.contains("a junior coordinates helpers or the station, never a number of people"))
        #expect(Prompt.system.contains("A senior's summary sums it up"))
        #expect(Prompt.system.contains("never reads a line of support or help in preparing"))
        #expect(!Prompt.system.contains("Leading others is said once"), "leading is a duty at every level")
        #expect(Prompt.system.contains(
            "So write the roles in this order: the experienced and seniors' duty of leading, then the line of the"))
        #expect(Prompt.system.contains("its specialities, a junior's duty of leading, and last hygiene"))
    }

    @Test("the rules give each kind of workplace its line, in its own words and in the singular, skills included")
    func workplaceLines() {
        #expect(Prompt.system.contains("Each employer type of the vocabulary has its own line among the duties"))
        #expect(Prompt.system.contains("A line or a skill printed for a workplace holds only its words"))
        #expect(Prompt.system.contains("in a hospital no machines, production or workshop tools"))
        #expect(Prompt.system.contains("production needs its employer type, and with none the words hold anywhere"))
        #expect(Prompt.system.contains("never in the plural for one employer"))
    }

    @Test("the rules give the CV's purpose and reader, and the limits a filled CV prints")
    func purposeAndLimits() {
        #expect(Prompt.system.contains("it must get the person called to an interview"))
        #expect(Prompt.system.contains("at most three summary sentences, eight roles and eight skills"))
        #expect(Prompt.system.contains(#""schemaVersion": 2."#))
        #expect(Prompt.system.contains("such as {years}"), "the example slot is one the pilot's vocabularies have")
    }

    @Test("the rules keep the core first and the employer out of the lines, and say how a band opens")
    func coreFirstAndTheFirstSentence() {
        #expect(Prompt.system.contains(
            "The core lines come first and are never left out, then the lines the person's answers call for"))
        #expect(!Prompt.system.contains("The lines the person's answers call for come first"), "the old order is gone")
        #expect(Prompt.system.contains("no wording uses {employer}"))
        #expect(Prompt.system.contains(
            "The first sentence of each band of the summary says the trade, the years and the kind of workplace"))
        #expect(!Prompt.system.contains("A senior trains others"), "training others needs a role, as leading does")
    }

    @Test("the rules allow names of the job only at a workplace where the market names that job otherwise")
    func roleNamesOnlyWhereTheMarketNamesTheJobOtherwise() {
        #expect(Prompt.system.contains(
            #"- "roleNames", left out unless the market names the person's job otherwise at a workplace"#))
        #expect(Prompt.system.contains("for each employer type of the vocabulary whose job has another common name"))
        #expect(Prompt.system.contains("They name that job, never the CV, and are never the trade's own names."))
    }

    @Test("the rules name the condition on the person's one workplace, and negate it rather than had for a narrow one")
    func onlyWorkplace() {
        #expect(Prompt.system.contains(#""only:x" when x is the person's one employer type"#))
        #expect(Prompt.system.contains(
            #"A duty that a person who worked only at x never does requires "!only:x", not "!had:x""#))
    }

    @Test("a change of the rules is a new version: the rules are pinned with the version that names them")
    func versionNamesTheRules() {
        #expect(Prompt.version == "trade-cv-9")
        #expect(
            SHA256.hex(Data(Prompt.system.utf8)) == "93ff58fb7fff1fc09c37aa198559e7ade54292a0fbec6861e11f5e7bed4f573f",
            "the rules changed: give them a new version, then pin their digest here")
    }

    @Test("a retry sends the refused reply back with each fault on its own line")
    func retry() throws {
        let retry = Retry(previousReply: "{\"trade\": 1}", faults: ["trade: not a string", "roles.r1 statesAFact: a number"])

        let messages = Prompt.messages(material: "the material", retry: retry)

        try #require(messages.map(\.role) == [.system, .user, .assistant, .user])
        #expect(messages[2].content == "{\"trade\": 1}")
        #expect(messages[3].content.contains("\n- trade: not a string\n- roles.r1 statesAFact: a number\n"))
    }
}

// MARK: - Inputs

/// An inputs file whose fields are `changes` over a valid one: a value is a JSON fragment, nil leaves the field out.
private func inputsFile(_ changes: [String: String?] = [:]) -> Data {
    var fields: [String: String] = [
        "trade": #""piastrellista""#, "market": #""it-IT""#,
        "occupations": #"[{"source": "ESCO", "uri": "http://data.europa.eu/esco/occupation/x1", "title": "piastrellista"}]"#,
        "norms": #"[{"list": "elenco-prova", "id": "N-1", "title": "Posa di piastrelle", "name": "Norma N-1"}]"#,
        "vocabulary": #"{"slots": ["anni"], "flags": [], "roles": [], "employerTypes": [], "acronyms": ["DPI"]}"#,
        "normLists": #"["lists/it-IT.json"]"#,
    ]
    for (field, value) in changes {
        fields[field] = value
    }
    let entries = fields.sorted { $0.key < $1.key }.map { #""\#($0.key)": \#($0.value)"# }
    return Data(("{" + entries.joined(separator: ", ") + "}").utf8)
}

/// An inputs file the loader refuses, and the start of the refusal: the field it names.
struct InputsRow: Sendable, CustomTestStringConvertible {
    let name: String
    let file: Data
    let start: String

    var testDescription: String { name }

    static let rows: [InputsRow] = [
        InputsRow(name: "a trade that is a path", file: inputsFile(["trade": #""../x""#]), start: "trade: "),
        InputsRow(name: "an empty trade", file: inputsFile(["trade": #""""#]), start: "trade: "),
        InputsRow(name: "a trade that starts with a dash", file: inputsFile(["trade": #""-x""#]), start: "trade: "),
        InputsRow(
            name: "a trade of 65 characters",
            file: inputsFile(["trade": #""\#(String(repeating: "a", count: 65))""#]), start: "trade: "),
        InputsRow(name: "a trade in capitals", file: inputsFile(["trade": #""Piastrellista""#]), start: "trade: "),
        InputsRow(name: "a trade with an accent", file: inputsFile(["trade": #""piastrell\u00ECsta""#]), start: "trade: "),
        InputsRow(name: "a trade with a dot", file: inputsFile(["trade": #""a.json""#]), start: "trade: "),
        InputsRow(name: "a trade with a slash", file: inputsFile(["trade": #""a/b""#]), start: "trade: "),
        InputsRow(name: "a market the form does not know", file: inputsFile(["market": #""it-CH""#]), start: "market: "),
        InputsRow(
            name: "an occupation without its URI",
            file: inputsFile(["occupations": #"[{"source": "ROME", "title": "carreleur"}]"#]), start: "occupations[0].uri: "),
        InputsRow(
            name: "an occupation from another source",
            file: inputsFile(["occupations": #"[{"source": "other", "uri": "x"}]"#]), start: "occupations[0].source: "),
        InputsRow(name: "no occupation", file: inputsFile(["occupations": "[]"]), start: "occupations: "),
        InputsRow(
            name: "a norm without its title", file: inputsFile(["norms": #"[{"list": "a", "id": "b"}]"#]),
            start: "norms[0].title: "),
        InputsRow(
            name: "a norm without its short name",
            file: inputsFile(["norms": #"[{"list": "a", "id": "b", "title": "c"}]"#]), start: "norms[0].name: "),
        InputsRow(
            name: "a vocabulary without its roles",
            file: inputsFile(["vocabulary": #"{"slots": [], "flags": [], "employerTypes": [], "acronyms": []}"#]),
            start: "vocabulary.roles: "),
        InputsRow(
            name: "a vocabulary without its acronyms",
            file: inputsFile(["vocabulary": #"{"slots": [], "flags": [], "roles": [], "employerTypes": []}"#]),
            start: "vocabulary.acronyms: "),
        InputsRow(
            name: "an acronym that is a word",
            file: inputsFile(["vocabulary": #"{"slots": [], "flags": [], "roles": [], "employerTypes": [], "acronyms": ["DPI", "Fiat"]}"#]),
            start: "vocabulary.acronyms[1]: "),
        InputsRow(name: "a norm list path left out", file: inputsFile(["normLists": nil]), start: "normLists: "),
        InputsRow(name: "a key the inputs do not have", file: inputsFile(["colour": #""red""#]), start: "colour: "),
        InputsRow(name: "a file that is not a JSON object", file: Data("[]".utf8), start: "the inputs are not a JSON object"),
    ]
}

@Suite("Inputs: one trade and one market, and the material sent to the model")
struct InputsTests {
    @Test("valid inputs give the trade, the market and the norm list paths")
    func valid() throws {
        let inputs = try GenerationInputs.decoded(from: inputsFile())

        #expect(inputs.trade == "piastrellista")
        #expect(inputs.market == .italy)
        #expect(inputs.normListPaths == ["lists/it-IT.json"])
        #expect(inputs.vocabulary == Vocabulary(slots: ["anni"], flags: [], roles: [], employerTypes: [], acronyms: ["DPI"]))
    }

    @Test("a slug of 64 characters, the longest, is accepted")
    func longestSlug() throws {
        let slug = String(repeating: "a", count: 63) + "-"

        let inputs = try GenerationInputs.decoded(from: inputsFile(["trade": #""\#(slug)""#]))

        #expect(inputs.trade == slug)
    }

    @Test("the material holds the occupations with their URIs, and never a path of this machine")
    func material() throws {
        let inputs = try GenerationInputs.decoded(from: inputsFile())

        #expect(inputs.material.contains("http://data.europa.eu/esco/occupation/x1"))
        #expect(inputs.material.contains("Posa di piastrelle"))
        #expect(!inputs.material.contains("lists/it-IT.json"))
        #expect(!inputs.material.contains("normLists"))
    }

    @Test("inputs with a wrong field are refused, naming the field", arguments: InputsRow.rows)
    func refused(row: InputsRow) {
        let error = #expect(throws: GenerationError.self) { try GenerationInputs.decoded(from: row.file) }

        #expect(error?.message.hasPrefix(row.start) == true)
    }
}
