@testable import CVDrafting
import DiagnosticLogging
import DiagnosticLoggingTestSupport
import Testing

@Suite("Asking for a correction of one's own words")
struct CorrectOwnWordsTests {
    private let logger = RecordingLogger()

    private func useCase(
        _ corrector: any TextCorrecting, clock: any Clock<Duration> = PatientClock()
    ) -> CorrectOwnWords {
        CorrectOwnWords(corrector: corrector, limit: .seconds(10), clock: clock, logger: logger)
    }

    private func request(_ text: String) -> CorrectionRequest { CorrectionRequest(text: text, language: .italian) }

    @Test("A correction that passes the check is a proposal, without the blanks around it")
    func proposes() async throws {
        let corrector = CannedCorrector(.success(" Ho 2 colleghi.\n"))

        let outcome = try await useCase(corrector).correct(request("o 2 colleghi "))

        #expect(outcome == .proposal("Ho 2 colleghi."))
        #expect(logger.entry("correction.finished")?.value("outcome") == .token("proposal"))
    }

    @Test("The same text back is unchanged")
    func unchanged() async throws {
        let corrector = CannedCorrector(.success("Ho 2 colleghi."))

        let outcome = try await useCase(corrector).correct(request("Ho 2 colleghi.\n"))

        #expect(outcome == .unchanged)
        #expect(logger.entry("correction.finished")?.value("outcome") == .token("unchanged"))
    }

    @Test("A correction that changes a fact is no proposal, and the log names the rule alone")
    func stopsAChangedFact() async throws {
        let outcome = try await useCase(CannedCorrector(.success("Ho 3 colleghi."))).correct(request("o 2 colleghi"))

        #expect(outcome == .failed)
        #expect(logger.entry("correction.stopped")?.value("check") == .token("number"))
    }

    @Test("A model that gives no text leaves the person's as it is", arguments: [
        (CorrectionError.unavailable, CorrectionOutcome.unavailable, "unavailable"),
        (.refused, .failed, "refused"), (.failed, .failed, "failed"),
    ])
    func modelFails(error: CorrectionError, expected: CorrectionOutcome, reason: String) async throws {
        let outcome = try await useCase(CannedCorrector(.failure(error))).correct(request("o 2 colleghi"))

        #expect(outcome == expected)
        #expect(logger.entry("correction.dropped")?.value("reason") == .token(reason))
    }

    @Test("A model that does not answer is not waited for after the limit, even when it ignores its cancellation")
    func timesOut() async throws {
        let corrector = HeldCorrector()

        let clock = TickingClock(step: .seconds(1))
        let outcome = try await useCase(corrector, clock: clock).correct(request("o 2 colleghi"))

        #expect(outcome == .failed)
        #expect(logger.entry("correction.dropped")?.value("reason") == .token("timedOut"))
        await corrector.letGo()
    }

    @Test("A person who leaves cancels the correction, and nothing is logged")
    func cancels() async throws {
        let corrector = HeldCorrector()
        let task = Task { [useCase = useCase(corrector), request = request("o 2 colleghi")] in
            try await useCase.correct(request)
        }
        await corrector.waitUntilAsked()

        task.cancel()

        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(logger.events.isEmpty)
        await corrector.letGo()
    }

    @Test("A text with nothing in it, or longer than a correction takes, is not sent")
    func notSent() async throws {
        let corrector = CannedCorrector(.success("Ho."))
        let longest = String(repeating: "a", count: CorrectOwnWords.longestText)

        let blank = try await useCase(corrector).correct(request(" \n"))
        let tooLong = try await useCase(corrector).correct(request(longest + "a"))
        #expect(await corrector.requests.isEmpty)
        _ = try await useCase(corrector).correct(request(longest))

        #expect(blank == .unchanged)
        #expect(tooLong == .failed)
        #expect(logger.entry("correction.dropped")?.value("reason") == .token("tooLong"))
        #expect(await corrector.requests == [request(longest)])
    }

    @Test("A request holds the text and its language, and nothing else")
    func requestHoldsTwoThings() {
        #expect(Mirror(reflecting: request("o 2 colleghi")).children.compactMap(\.label) == ["text", "language"])
    }

    @Test("The log has a different word for each rule of the check")
    func logNames() {
        let names = Set(CorrectionCheck.Refusal.allCases.map(\.logName.description))
        #expect(names.count == CorrectionCheck.Refusal.allCases.count)
    }
}

// MARK: - Doubles

/// Answers every request with the same thing, and keeps the requests.
private actor CannedCorrector: TextCorrecting {
    private(set) var requests: [CorrectionRequest] = []
    private let answer: Result<String, CorrectionError>

    init(_ answer: Result<String, CorrectionError>) { self.answer = answer }

    func corrected(_ request: CorrectionRequest) async throws -> String {
        requests.append(request)
        return try answer.get()
    }
}

/// Answers only when the test lets it go: a cancellation does not end it.
private actor HeldCorrector: TextCorrecting {
    private var held: [CheckedContinuation<Void, Never>] = []
    private var asked: [CheckedContinuation<Void, Never>] = []
    private var isAsked = false
    private var isLetGo = false

    func corrected(_ request: CorrectionRequest) async throws -> String {
        isAsked = true
        asked.forEach { $0.resume() }
        asked = []
        if !isLetGo { await withCheckedContinuation { held.append($0) } }
        return request.text
    }

    func waitUntilAsked() async {
        if !isAsked { await withCheckedContinuation { asked.append($0) } }
    }

    func letGo() {
        isLetGo = true
        held.forEach { $0.resume() }
        held = []
    }
}

/// A clock whose sleeps end only when they are cancelled, so the limit never comes first.
private struct PatientClock: Clock {
    private let clock = ContinuousClock()
    var now: ContinuousClock.Instant { clock.now }
    var minimumResolution: Duration { clock.minimumResolution }
    func sleep(until deadline: ContinuousClock.Instant, tolerance: Duration?) async throws {
        try await clock.sleep(until: deadline.advanced(by: .seconds(3600)), tolerance: tolerance)
    }
}
