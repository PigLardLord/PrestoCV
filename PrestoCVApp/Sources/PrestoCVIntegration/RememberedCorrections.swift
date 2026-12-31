import PrestoCVDomain
import PrestoCVWorkflowPorts

/// Corrections that ask for the same text once while the app runs, so that opening a CV again shows at once what was
/// found on it (#1017). The answers stay in memory alone: nothing is written, and they go when the app closes.
public struct RememberedCorrections: OwnTextCorrecting {
    private let corrections: any OwnTextCorrecting
    private let memory: Memory

    /// - Parameter limit: How many answers are kept; the oldest one goes first.
    public init(_ corrections: any OwnTextCorrecting, limit: Int = 300) {
        self.corrections = corrections
        memory = Memory(limit: limit)
    }

    public func isCutOff(_ text: String, in language: DocumentLanguage?) -> Bool {
        corrections.isCutOff(text, in: language)
    }

    public func correctionLanguage(for language: DocumentLanguage?) -> DocumentLanguage? {
        corrections.correctionLanguage(for: language)
    }

    @concurrent public func correction(
        of text: String, in language: DocumentLanguage?, isEndMeant: Bool
    ) async throws(CancellationError) -> CorrectionAnswer {
        let question = Question(
            text: text, language: corrections.correctionLanguage(for: language), isEndMeant: isEndMeant)
        if let known = await memory.answer(to: question) { return known }
        let answer = try await corrections.correction(of: text, in: language, isEndMeant: isEndMeant)
        switch answer {
        case .proposal, .nothing: await memory.keep(answer, to: question)
        // The next time may go better
        case .failed, .unavailable: break
        }
        return answer
    }

    @concurrent public func correction(from written: String, to proposal: String) async -> TextCorrection {
        await corrections.correction(from: written, to: proposal)
    }
}

private struct Question: Hashable {
    let text: String
    /// The one the correction is made in: a CV that later says its region asks nothing again.
    let language: DocumentLanguage?
    let isEndMeant: Bool
}

private actor Memory {
    private let limit: Int
    private var answers: [Question: CorrectionAnswer] = [:]
    /// The questions of `answers`, the oldest first.
    private var order: [Question] = []

    init(limit: Int) { self.limit = limit }

    func answer(to question: Question) -> CorrectionAnswer? { answers[question] }

    func keep(_ answer: CorrectionAnswer, to question: Question) {
        if answers.updateValue(answer, forKey: question) == nil { order.append(question) }
        if order.count > limit { answers[order.removeFirst()] = nil }
    }
}
