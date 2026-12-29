import DiagnosticLogging

/// What comes of asking for a correction. The person's text is never changed: a proposal is shown beside it (ADR 0047).
public enum CorrectionOutcome: Sendable, Equatable {
    /// The corrected text, which passed the check.
    case proposal(String)
    case unchanged
    case unavailable
    /// The text looks cut off: no correction is asked for until the person completes it or leaves it as it is.
    case cutOff
    /// No correction to show: the model refused, failed or took too long, the check stopped its text, or the person's
    /// text is longer than a correction takes.
    case failed
}

/// Asks a model to correct a text the person wrote, and lets the answer through only when it keeps the person's facts.
public struct CorrectOwnWords: Sendable {
    /// The longest text, in characters, that is sent. The probe measured answers of the coach's chat, of about 110 at
    /// most.
    static let longestText = 500

    private let corrector: any TextCorrecting
    private let dictionary: any KnownWords
    private let limit: Duration
    private let clock: any Clock<Duration>
    private let logger: any DiagnosticLogger

    /// - Parameter limit: how long the model may take before the person's text stays as it is.
    public init(
        corrector: any TextCorrecting, dictionary: any KnownWords, limit: Duration, clock: any Clock<Duration>,
        logger: any DiagnosticLogger
    ) {
        self.corrector = corrector
        self.dictionary = dictionary
        self.limit = limit
        self.clock = clock
        self.logger = logger
    }

    /// - Parameter isEndMeant: the person was told that the text looks cut off, and leaves it as it is.
    /// - Throws: `CancellationError` when the task is cancelled, and nothing else.
    @concurrent
    public func correct(_ request: CorrectionRequest, isEndMeant: Bool) async throws -> CorrectionOutcome {
        try Task.checkCancellation()
        let written = Self.trimmed(request.text)
        guard !written.isEmpty else { return .unchanged }
        guard isEndMeant || !CutOffText.isCutOff(written, in: request.language) else {
            return dropped("cutOff", nil, .cutOff)
        }
        guard written.count <= Self.longestText else { return dropped("tooLong", nil, .failed) }

        let stopwatch = Stopwatch(started: clock)
        let answer = await firstAnswer(to: CorrectionRequest(text: written, language: request.language))
        try Task.checkCancellation()
        switch answer {
        case .text(let text):
            return try await judged(Self.trimmed(text), written: written, language: request.language,
                                    stopwatch: stopwatch)
        case .error(.unavailable): return dropped("unavailable", stopwatch, .unavailable)
        case .error(.refused): return dropped("refused", stopwatch, .failed)
        case .error(.failed): return dropped("failed", stopwatch, .failed)
        case .timedOut: return dropped("timedOut", stopwatch, .failed)
        }
    }

    // MARK: - The model's answer, or the time limit

    private enum Answer: Sendable {
        case text(String)
        case error(CorrectionError)
        case timedOut
    }

    /// The first of the two to come. It does not wait for a model that ignores its cancellation.
    private func firstAnswer(to request: CorrectionRequest) async -> Answer {
        let (answers, first) = AsyncStream.makeStream(of: Answer.self, bufferingPolicy: .bufferingOldest(1))
        let work = Task { [corrector] in
            do {
                first.yield(.text(try await corrector.corrected(request)))
            } catch {
                first.yield(.error(error as? CorrectionError ?? .failed))
            }
        }
        let timer = Task { [clock, limit] in
            do {
                try await clock.sleep(for: limit)
            } catch {
                return  // Cancelled: the model answered first.
            }
            first.yield(.timedOut)
        }
        defer {
            work.cancel()
            timer.cancel()
        }
        for await answer in answers { return answer }
        // The stream ends without an answer only when the waiting task is cancelled, which the caller checks.
        return .error(.failed)
    }

    // MARK: - The check

    @concurrent
    private func judged(
        _ text: String, written: String, language: CorrectionLanguage, stopwatch: Stopwatch
    ) async throws -> CorrectionOutcome {
        let elapsed = LogField.duration("elapsed", stopwatch.elapsed)
        guard text != written else {
            logger.info(.correction, "correction.finished", .token("outcome", "unchanged"), elapsed)
            return .unchanged
        }
        let check = CorrectionCheck(language: language, dictionary: dictionary)
        let refusal = await check.refusal(of: text, for: written)
        try Task.checkCancellation()
        if let refusal {
            logger.notice(.correction, "correction.stopped", .token("check", refusal.logName), elapsed)
            return .failed
        }
        logger.info(.correction, "correction.finished", .token("outcome", "proposal"), elapsed)
        return .proposal(text)
    }

    private func dropped(
        _ reason: StaticString, _ stopwatch: Stopwatch?, _ outcome: CorrectionOutcome
    ) -> CorrectionOutcome {
        let elapsed = LogField.duration("elapsed", stopwatch?.elapsed ?? .zero)
        logger.notice(.correction, "correction.dropped", .token("reason", reason), elapsed)
        return outcome
    }

    private static func trimmed(_ text: String) -> String {
        let start = text.drop { $0.isWhitespace }
        guard let end = start.lastIndex(where: { !$0.isWhitespace }) else { return "" }
        return String(start[...end])
    }
}

// MARK: - The log

extension LogCategory {
    static let correction = LogCategory("correction")
}

extension CorrectionCheck.Refusal {
    /// The word the log has for it: the rule that stopped the correction, never a word of the text.
    var logName: StaticString {
        switch self {
        case .empty: "empty"
        case .number: "number"
        case .name: "name"
        case .limit: "limit"
        case .ending: "ending"
        case .addedWord: "addedWord"
        case .otherWord: "otherWord"
        case .sign: "sign"
        case .lostWord: "lostWord"
        case .addedAtEnd: "addedAtEnd"
        case .sentence: "sentence"
        case .language: "language"
        }
    }
}
