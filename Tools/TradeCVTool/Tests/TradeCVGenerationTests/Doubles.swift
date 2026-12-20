import Foundation
import Synchronization
import TradeCVGeneration
import TradeCVs

// MARK: - Values

/// The values a run starts from: a tiler in Italy, prices that make the worst case about 0.095 USD, a key made at run
/// time.
enum Fixture {
    /// 2 USD per million input tokens and 10 per million output tokens.
    static let prices = Prices(inputPerMillionUSD: 2, outputPerMillionUSD: 10)
    /// The body of the first request of the tiler's run.
    static var firstBody: Data {
        ChatExchange.body(
            model: config.model, messages: Prompt.messages(material: inputs.material, retry: nil),
            maxTokens: Limits.generationOutputTokens)
    }
    /// The worst case of a call that sends `body`: its bytes × 2 / 1,000,000 + 14,000 × 10 / 1,000,000.
    static func worstCase(of body: Data) -> Double {
        (Double(body.count) * 2 + Double(Limits.generationOutputTokens) * 10) / 1_000_000
    }
    /// The worst case of the first call.
    static var worstCase: Double { worstCase(of: firstBody) }
    /// An amount as the run prints it.
    static func shown(_ amount: Double) -> String { String(format: "%.4f", amount) }
    // A literal of the test: the host is reserved and never answers.
    static let endpoint = URL(string: "https://example.invalid/v1/chat")!
    static let config = ModelConfig(
        endpoint: endpoint, model: "example-model", prices: prices, key: SecretReference(name: "model-provider-key"))
    /// A key built from pieces at run time, so that no scanner reads one in the source.
    static let key = APIKey(value: ["fake", "key", String(repeating: "x7", count: 8)].joined(separator: "-"))
    /// 2026-12-02 at 10:00 UTC.
    static let now = Date(timeIntervalSince1970: 1_796_205_600)
    static let inputsFile = Data(#"{"trade": "piastrellista", "market": "it-IT"}"#.utf8)
    static let inputs = GenerationInputs(
        trade: "piastrellista", market: .italy, normListPaths: ["list.json"],
        occupations: [Occupation(source: "ESCO", uri: "http://data.europa.eu/esco/occupation/x1")],
        vocabulary: vocabulary, material: #"{"market":"it-IT","trade":"piastrellista"}"#)
    /// The vocabulary of the inputs, which the CV copies.
    static let vocabulary = Vocabulary(slots: ["anni"], flags: [], roles: [], employerTypes: [], acronyms: ["DPI"])
    static let list = NormList(
        market: .italy, list: "elenco-prova", date: "2026-12-01", entries: [NormEntry(id: "N-1", title: "Posa di piastrelle", url: "https://example.org/N-1", name: "Norma N-1")])

    static func job(
        capUSD: Double = 5, inputs: GenerationInputs = inputs, inputsFile: Data = inputsFile, replace: Bool = false
    ) -> Job {
        Job(
            inputs: inputs, inputsFile: inputsFile, norms: [list], config: config, key: key, capUSD: capUSD,
            ledgerPath: "ledger.jsonl", outputFolder: "out", now: now, replace: replace)
    }

    /// One band of the summary: one sentence with three wordings.
    static func band(_ band: String, id: String) -> String {
        """
        {"band": "\(band)", "sentences": [{"id": "\(id)", "forms": [{"neutral": "Posa piastrelle da {anni} anni."},
          {"neutral": "Lavora come piastrellista da {anni} anni."},
          {"neutral": "Da {anni} anni riveste pavimenti e pareti."}],
          "requires": [], "origin": "model", "source": "model"}]}
        """
    }

    /// A tiler's CV as the model would write it: it passes with one warning (`roles.r2` has gendered wordings only).
    /// `role` replaces the second wording of the first role; without `skills`, the key the form needs is left out;
    /// `acronyms` is the vocabulary's list as the CV copies it.
    static func cv(
        role: String = #"{"neutral": "Posa di pavimenti in gres"}"#, skills: Bool = true, acronyms: String = #"["DPI"]"#
    ) -> String {
        let skillsEntry = skills
            ? #""skills": [{"id": "k1", "name": "Taglio delle piastrelle", "requires": [], "origin": "model", "source": "model"}],"#
            : ""
        return """
            {"schemaVersion": 2, "trade": "piastrellista", "market": "it-IT", "language": "it",
             "names": {"shown": "Piastrellista", "aliases": ["posatore", "posatrice"]},
             "vocabulary": {"slots": ["anni"], "flags": [], "roles": [], "employerTypes": [], "acronyms": \(acronyms)},
             "summary": [\(band("junior", id: "s1")), \(band("experienced", id: "s2")), \(band("senior", id: "s3"))],
             "roles": [{"id": "r1", "forms": [{"neutral": "Pavimentazione con lastre di gres"}, \(role),
                 {"neutral": "Messa in opera di pavimenti in gres"}],
                 "requires": [], "origin": "model", "source": "model"},
               {"id": "r2", "forms": [{"masculine": "Posatore esperto", "feminine": "Posatrice esperta"},
                 {"masculine": "Posatore attento", "feminine": "Posatrice attenta"},
                 {"masculine": "Piastrellista scrupoloso", "feminine": "Piastrellista scrupolosa"}], "requires": [],
                "origin": "model", "source": "model"}],
             \(skillsEntry)
             "norms": [{"list": "elenco-prova", "id": "N-1", "title": "Posa di piastrelle", "name": "Norma N-1", "requires": []}],
             "provenance": {"promptVersion": "p1", "date": "2026-12-07", "inputsHash": "abc"}}
            """
    }

    /// A CV the check refuses: its first role states a fact, a number of square metres.
    static let factCV = cv(role: #"{"neutral": "Posa di 200 metri al giorno"}"#)

    /// The provider's answer that carries `content` as the message, with the token counts when `usage` has them.
    static func reply(_ content: String, usage: Usage? = Usage(inputTokens: 1_000, outputTokens: 500)) -> HTTPReply {
        var body: [String: Any] = ["choices": [["message": ["role": "assistant", "content": content]]]]
        if let usage {
            body["usage"] = ["prompt_tokens": usage.inputTokens, "completion_tokens": usage.outputTokens]
        }
        return HTTPReply(status: 200, body: json(body))
    }

    static func json(_ object: Any) -> Data {
        do {
            return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        } catch {
            return Data()
        }
    }

    /// A line of the ledger as an earlier run wrote it.
    static func ledgerLine(costUSD: Double) -> String {
        #"{"attempt":1,"costUSD":\#(costUSD),"market":"it-IT","model":"example-model","trade":"piastrellista"}"# + "\n"
    }

    /// The answer with `body` grown to exactly `size` bytes by one more key, which the form ignores.
    static func padded(_ reply: HTTPReply, to size: Int) -> HTTPReply {
        var text = String(decoding: reply.body, as: UTF8.self)
        text.removeLast()
        text += #","pad":""#
        let rest = size - text.utf8.count - 2
        text += String(repeating: "a", count: max(rest, 0)) + #""}"#
        return HTTPReply(status: reply.status, body: Data(text.utf8))
    }

    /// The messages of a request body, each as `role: content`.
    static func messages(of body: Data) -> [String] {
        guard let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              let messages = object["messages"] as? [[String: Any]] else { return [] }
        return messages.map { "\($0["role"] ?? ""): \($0["content"] ?? "")" }
    }
}

// MARK: - Doubles

/// What happened, in order, across the doubles of one run.
final class EventLog: Sendable {
    private let events = Mutex<[String]>([])

    func add(_ event: String) {
        events.withLock { $0.append(event) }
    }

    var all: [String] { events.withLock { $0 } }
}

/// A provider that answers from a script, one reply per request, and keeps each request body it was sent.
final class ScriptedModel: ModelPort {
    private struct State {
        var script: [Result<HTTPReply, TransportFailure>]
        var bodies: [Data] = []
        var keys: [APIKey] = []
    }

    private let state: Mutex<State>
    private let log: EventLog?

    init(_ script: [Result<HTTPReply, TransportFailure>], log: EventLog? = nil) {
        state = Mutex(State(script: script))
        self.log = log
    }

    func send(_ body: Data, to endpoint: URL, key: APIKey) async throws(TransportFailure) -> HTTPReply {
        log?.add("send")
        let next: Result<HTTPReply, TransportFailure> = state.withLock { state in
            state.bodies.append(body)
            state.keys.append(key)
            guard !state.script.isEmpty else { return .failure(TransportFailure(message: "no reply in the script")) }
            return state.script.removeFirst()
        }
        return try next.get()
    }

    var bodies: [Data] { state.withLock { $0.bodies } }
    var keys: [APIKey] { state.withLock { $0.keys } }
    var calls: Int { bodies.count }
}

/// Files kept in memory, by path.
final class MemoryFiles: FileSystem {
    struct Missing: Error {
        let path: String
    }

    struct Unwritable: Error {}

    private let files: Mutex<[String: Data]>
    private let log: EventLog?
    private let unwritableLedger: Bool
    private let appearing: Mutex<[String: Data]>
    private let uncreatable: Set<String>

    /// With `unwritableLedger`, the ledger cannot be opened for append. With `appearsAfterCheck`, a file is made at
    /// its path just after the first answer of `exists` for it, which says there is none: another run writing
    /// between the check and the write. A path in `uncreatable` cannot be made, whatever is there.
    init(
        _ files: [String: Data] = [:], log: EventLog? = nil, unwritableLedger: Bool = false,
        appearsAfterCheck: [String: Data] = [:], uncreatable: Set<String> = []
    ) {
        self.files = Mutex(files)
        self.log = log
        self.unwritableLedger = unwritableLedger
        appearing = Mutex(appearsAfterCheck)
        self.uncreatable = uncreatable
    }

    func exists(_ path: String) -> Bool {
        let found = self[path] != nil
        if let late = appearing.withLock({ $0.removeValue(forKey: path) }), !found {
            files.withLock { $0[path] = late }
        }
        return found
    }

    func prepareAppend(_ path: String) throws {
        log?.add("prepare \(path)")
        if unwritableLedger { throw Unwritable() }
        files.withLock { if $0[path] == nil { $0[path] = Data() } }
    }

    func read(_ path: String) throws -> Data {
        guard let data = self[path] else { throw Missing(path: path) }
        return data
    }

    func appendDeciding(to path: String, _ decide: (Data) throws -> Data?) throws {
        try files.withLock { files in
            log?.add("read \(path)")
            guard let line = try decide(files[path] ?? Data()) else { return }
            log?.add("append \(path)")
            files[path, default: Data()].append(line)
        }
    }

    func append(_ data: Data, to path: String) throws {
        log?.add("append \(path)")
        files.withLock { $0[path, default: Data()].append(data) }
    }

    func write(_ data: Data, to path: String) throws {
        log?.add("write \(path)")
        files.withLock { $0[path] = data }
    }

    func create(_ data: Data, at path: String) throws {
        log?.add("create \(path)")
        if uncreatable.contains(path) { throw Unwritable() }
        try files.withLock { files in
            guard files[path] == nil else { throw FileExists(path: path) }
            files[path] = data
        }
    }

    subscript(path: String) -> Data? { files.withLock { $0[path] } }

    func text(_ path: String) -> String? { self[path].map { String(decoding: $0, as: UTF8.self) } }

    var paths: [String] { files.withLock { $0.keys.sorted() } }
}
