import CVDrafting
import DiagnosticLogging
import PrestoCVDomain
import PrestoCVIntegration
import PrestoCVWorkflowPorts
import Synchronization
import Testing
import TradeCVs

/// A model that answers with one text or one error, or never, and keeps what it was given.
private final class ModelStub: TextCorrecting {
    enum Reply { case text(String), error(CorrectionError), never }
    private let reply: Reply
    private let received = Mutex<[CorrectionRequest]>([])
    private let sawMainActor = Mutex(false)

    init(_ reply: Reply) { self.reply = reply }

    var requests: [CorrectionRequest] { received.withLock { $0 } }
    var ranOnTheMainActor: Bool { sawMainActor.withLock { $0 } }

    func corrected(_ request: CorrectionRequest) async throws -> String {
        note(request)
        switch reply {
        case .text(let text): return text
        case .error(let error): throw error
        case .never:
            try await Task.sleep(for: .seconds(600))
            return request.text
        }
    }

    private func note(_ request: CorrectionRequest) {
        received.withLock { $0.append(request) }
        let onMainActor = MainActorProbe.isOnTheMainActor
        sawMainActor.withLock { $0 = $0 || onMainActor }
    }
}

/// Knows every word but the misspelt ones of these tests.
private struct WordsStub: KnownWords {
    private static let unknown: Set<String> = ["perche", "citta", "magaziniere"]

    func known(among words: Set<String>, in language: CorrectionLanguage) async -> Set<String>? {
        words.filter { !Self.unknown.contains($0.lowercased()) }
    }

    func guesses(for word: String, in language: CorrectionLanguage) async -> [[String]] {
        ["perche": [["perché"]], "citta": [["città"]], "magaziniere": [["magazziniere"]]][word.lowercased()] ?? []
    }
}

@Suite("#993 · the corrections proposed on the texts of a CV")
struct OwnTextCorrectionWorkflowTests {
    private func workflow(_ model: ModelStub, limit: Duration = .seconds(60),
                          market: Market? = .italy) -> OwnTextCorrectionWorkflow {
        OwnTextCorrectionWorkflow(
            correct: CorrectOwnWords(corrector: model, dictionary: WordsStub(), limit: limit,
                                     clock: ContinuousClock(), logger: SilentLogger()),
            market: market, offered: { true })
    }

    private func marked(_ correction: TextCorrection) -> [String] {
        correction.changes.flatMap { $0.marks.map { String(correction.text[$0]) } }
    }

    @Test("with no market a CV that says no language is not read, and one that does is")
    func noMarket() async throws {
        let model = ModelStub(.text("Preparo gli ordini."))
        let read = workflow(model, market: nil)
        #expect(read.correctionLanguage(for: nil) == nil)
        #expect(!read.isCutOff("Preparo gli ordini e", in: nil))
        #expect(try await read.correction(of: "preparo gli ordini", in: nil, isEndMeant: false) == .nothing)
        #expect(model.requests.isEmpty)
        #expect(read.isCutOff("Preparo gli ordini e", in: DocumentLanguage("it")))
    }

    @Test("a correction tells the words it changed, what VoiceOver says of each, and gives the model the text alone")
    func proposes() async throws {
        let written = "preparo gli ordini perche i clienti sono tanti"
        let model = ModelStub(.text("Preparo gli ordini, perché i clienti sono tanti."))
        let answer = try await workflow(model).correction(of: written, in: DocumentLanguage("it-IT"),
                                                          isEndMeant: false)
        guard case .proposal(let correction) = answer else { Issue.record("\(answer)"); return }
        #expect(correction.text == "Preparo gli ordini, perché i clienti sono tanti.")
        #expect(marked(correction) == ["Preparo", "ordini,", "perché", "tanti."])
        #expect(correction.changes.map(\.kinds) == [
            [.capital("Preparo")], [.commaAdded(after: "ordini")], [.accent("perché")],
            [.fullStopAdded(after: "tanti")],
        ])
        #expect(model.requests == [CorrectionRequest(text: written, language: .italian)])
        #expect(!model.ranOnTheMainActor)
    }

    @Test("each change of a word has its name, letters before punctuation, or says what it becomes", arguments: [
        ("perche", "perché", [.accent("perché")]), ("perchè", "perché", [.accent("perché")]),
        ("però", "pero", [.accent("pero")]), ("naïf", "naif", [.accent("naif")]),
        ("è", "È", [.capital("È")]), ("Rossi", "rossi", [.small("rossi")]),
        ("tanti", "tanti,", [.commaAdded(after: "tanti")]), ("tanti,", "tanti", [.commaRemoved(after: "tanti")]),
        ("tanti", "tanti.", [.fullStopAdded(after: "tanti")]), ("tanti,", "tanti.", [.punctuation("tanti")]),
        ("tanti", "tanti!", [.punctuation("tanti")]), ("tanti", "«tanti»", [.punctuation("tanti")]),
        ("codici", "Codici,", [.capital("Codici"), .commaAdded(after: "Codici")]),
        ("citta", "Città.", [.becomes(written: "citta", proposed: "Città"), .fullStopAdded(after: "Città")]),
        ("dita", "ditta", [.becomes(written: "dita", proposed: "ditta")]),
        ("dita,", "ditta,", [.becomes(written: "dita", proposed: "ditta")]),
        ("linventario", "l’inventario", [.becomes(written: "linventario", proposed: "l’inventario")]),
        ("fur", "für", [.becomes(written: "fur", proposed: "für")]),
        ("espanol", "español", [.becomes(written: "espanol", proposed: "español")]),
    ] as [(String, String, [WordChange.Kind])])
    func kinds(written: String, proposed: String, kinds: [WordChange.Kind]) async {
        let correction = await workflow(ModelStub(.never)).correction(from: "uso \(written)", to: "uso \(proposed)")
        #expect(correction.changes.map(\.kinds) == [kinds])
    }

    @Test("whether this install has the corrections is the composition's word", arguments: [true, false])
    func offered(answer: Bool) async {
        let correct = CorrectOwnWords(corrector: ModelStub(.never), dictionary: WordsStub(), limit: .seconds(1),
                                      clock: ContinuousClock(), logger: SilentLogger())
        #expect(await OwnTextCorrectionWorkflow(correct: correct, market: nil) { answer }.isOffered() == answer)
    }

    @Test("a word taken away marks the two beside it, and a word added marks itself")
    func addedAndRemoved() async {
        let workflow = workflow(ModelStub(.never))
        let removed = await workflow.correction(from: "uso il il muletto", to: "uso il muletto")
        #expect(removed.changes.map(\.kinds) == [[.removed("il")]] && marked(removed) == ["uso", "il"])
        let added = await workflow.correction(from: "vado magazzino", to: "vado in magazzino")
        #expect(added.changes.map(\.kinds) == [[.added("in")]] && marked(added) == ["in"])
    }

    @Test("a model that is missing, refuses, fails or gives two lines proposes nothing, with no error", arguments: [
        (.error(.unavailable), .unavailable), (.error(.refused), .failed), (.error(.failed), .failed),
        (.text("preparo gli ordini"), .nothing), (.text("Preparo\ngli ordini"), .failed),
    ] as [(ModelStub.Reply, CorrectionAnswer)])
    private func noProposal(reply: ModelStub.Reply, expected: CorrectionAnswer) async throws {
        let answer = try await workflow(ModelStub(reply)).correction(of: "preparo gli ordini", in: nil,
                                                                     isEndMeant: false)
        #expect(answer == expected)
    }

    @Test("a correction that breaks the line where a sentence ends proposes nothing: it would be two texts")
    func brokenLine() async throws {
        let model = ModelStub(.text("Preparo gli ordini.\nScarico i camion."))
        let answer = try await workflow(model).correction(of: "Preparo gli ordini. scarico i camion.", in: nil,
                                                          isEndMeant: false)
        #expect(answer == .failed)
    }

    @Test("a model slower than the limit given from outside proposes nothing")
    func timeLimit() async throws {
        let answer = try await workflow(ModelStub(.never), limit: .milliseconds(5))
            .correction(of: "preparo gli ordini", in: nil, isEndMeant: false)
        #expect(answer == .failed)
    }

    @Test("a cancelled request ends at once, by throwing")
    func cancelled() async {
        let model = ModelStub(.never), workflow = workflow(model)
        let asking = Task { try await workflow.correction(of: "preparo gli ordini", in: nil, isEndMeant: false) }
        while model.requests.isEmpty { await Task.yield() }
        asking.cancel()
        await #expect(throws: CancellationError.self) { try await asking.value }
    }

    @Test("the model is not asked for a cut-off text until its end is meant, for one over 500 characters, or in Polish")
    func notAsked() async throws {
        let model = ModelStub(.text("Mi piace lavorare con.")), workflow = workflow(model)
        let cutOff = "mi piace lavorare con", polish = DocumentLanguage("pl")
        #expect(workflow.isCutOff(cutOff, in: nil) && workflow.isCutOff(cutOff, in: DocumentLanguage("it")))
        #expect(!workflow.isCutOff(cutOff, in: polish))
        #expect(try await workflow.correction(of: cutOff, in: nil, isEndMeant: false) == .nothing)
        #expect(try await workflow.correction(of: cutOff, in: polish, isEndMeant: true) == .nothing)
        let long = String(repeating: "a ", count: 250) + "ab."
        #expect(try await workflow.correction(of: long, in: nil, isEndMeant: false) == .failed)
        #expect(model.requests.isEmpty)
        _ = try await workflow.correction(of: cutOff, in: nil, isEndMeant: true)
        #expect(model.requests.count == 1)
    }

    @Test("the language is the CV's whatever its region, or else the market's",
          arguments: [("pt-PT", .portuguese), ("en", .english), (nil, .italian)] as [(String?, CorrectionLanguage)])
    func language(of tag: String?, asks expected: CorrectionLanguage) async throws {
        let model = ModelStub(.text("ok")), workflow = workflow(model)
        _ = try await workflow.correction(of: "ok", in: tag.flatMap { DocumentLanguage($0) }, isEndMeant: true)
        #expect(model.requests.map(\.language) == [expected])
        #expect(workflow.correctionLanguage(for: tag.flatMap { DocumentLanguage($0) })?.tag == expected.rawValue)
        #expect(workflow.correctionLanguage(for: DocumentLanguage("pl")) == nil)
    }
}
