import PrestoCVDomain
import PrestoCVIntegration
import PrestoCVWorkflowPorts
import Synchronization
import Testing

/// Gives the answer the test set, and keeps what it was asked.
private final class CorrectionsSpy: OwnTextCorrecting {
    private let answer = Mutex(CorrectionAnswer.nothing)
    private let received = Mutex<[String]>([])

    var asked: [String] { received.withLock { $0 } }
    func answers(_ new: CorrectionAnswer) { answer.withLock { $0 = new } }

    func isCutOff(_ text: String, in language: DocumentLanguage?) -> Bool { text.hasSuffix(" con") }

    /// The same for every Italian, whatever its region.
    func correctionLanguage(for language: DocumentLanguage?) -> DocumentLanguage? {
        language.flatMap { DocumentLanguage(String($0.tag.prefix(2))) }
    }

    func correction(
        of text: String, in language: DocumentLanguage?, isEndMeant: Bool
    ) async throws(CancellationError) -> CorrectionAnswer {
        received.withLock { $0.append("\(text) [\(language?.tag ?? "-")]\(isEndMeant ? "!" : "")") }
        return answer.withLock { $0 }
    }

    func correction(from written: String, to proposal: String) async -> TextCorrection {
        TextCorrection(text: proposal, changes: [])
    }
}

@Suite("#1017 · a text whose correction was found is not looked at again")
struct RememberedCorrectionsTests {
    private let spy = CorrectionsSpy()
    private let italian = DocumentLanguage("it")
    private let found = CorrectionAnswer.proposal(TextCorrection(text: "Preparo pacchi.", changes: []))

    @Test("a correction, or that there is none, is given again without asking")
    func remembers() async throws {
        let corrections = RememberedCorrections(spy)
        for answer in [found, .nothing] {
            let text = "text of \(answer == found)"
            spy.answers(answer)
            let first = try await corrections.correction(of: text, in: italian, isEndMeant: false)
            spy.answers(.failed)
            let second = try await corrections.correction(of: text, in: italian, isEndMeant: false)
            #expect(first == answer && second == answer)
        }
        #expect(spy.asked.count == 2)
    }

    @Test("the language of the corrections is what counts: a region of it asks nothing again, another language does")
    func language() async throws {
        let corrections = RememberedCorrections(spy)
        for tag in ["it", "it-CH", "en"] {
            _ = try await corrections.correction(of: "stage", in: DocumentLanguage(tag), isEndMeant: false)
        }
        #expect(spy.asked == ["stage [it]", "stage [en]"])
    }

    @Test("a changed text, and one whose end the person meant, are asked for")
    func otherQuestions() async throws {
        let corrections = RememberedCorrections(spy)
        _ = try await corrections.correction(of: "lavoro con", in: italian, isEndMeant: false)
        _ = try await corrections.correction(of: "lavoro con", in: italian, isEndMeant: true)
        _ = try await corrections.correction(of: "lavoro con te", in: italian, isEndMeant: false)
        #expect(spy.asked == ["lavoro con [it]", "lavoro con [it]!", "lavoro con te [it]"])
    }

    @Test("a text that failed, or found no model, is asked for again",
          arguments: [CorrectionAnswer.failed, .unavailable])
    func triesAgain(answer: CorrectionAnswer) async throws {
        let corrections = RememberedCorrections(spy)
        spy.answers(answer)
        _ = try await corrections.correction(of: "stage", in: italian, isEndMeant: false)
        spy.answers(found)
        #expect(try await corrections.correction(of: "stage", in: italian, isEndMeant: false) == found)
        #expect(spy.asked.count == 2)
    }

    @Test("only the last answers are kept: the oldest one goes first")
    func limit() async throws {
        let corrections = RememberedCorrections(spy, limit: 2)
        for text in ["a", "b", "c", "c", "b", "a"] {
            _ = try await corrections.correction(of: text, in: italian, isEndMeant: false)
        }
        #expect(spy.asked == ["a [it]", "b [it]", "c [it]", "a [it]"])
    }

    @Test("everything else is the corrections' own")
    func passesOn() async {
        let corrections = RememberedCorrections(spy)
        #expect(corrections.isCutOff("lavoro con", in: italian) && !corrections.isCutOff("lavoro", in: italian))
        #expect(corrections.correctionLanguage(for: DocumentLanguage("it-CH")) == italian)
        #expect(await corrections.correction(from: "a", to: "b").text == "b")
    }
}
