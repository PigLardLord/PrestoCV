import CVDrafting
import Foundation
import FoundationModels

/// Corrects a text with the system's on-device model (ADR 0047). Each text has a session of its own, so nothing of one
/// field reaches the next. The time limit is the use case's, which cancels the task.
public struct FoundationModelsCorrector: TextCorrecting {
    /// In tokens, as in the probe: a longer answer is cut, and the check then stops it for the words it lost.
    private static let longestAnswer = 300

    public init() {}

    @concurrent
    public func corrected(_ request: CorrectionRequest) async throws -> String {
        // The default guardrails refuse ordinary sentences of a CV ("3 new girls"); these are the system's own for a
        // text that the person wrote and the model only transforms.
        let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
        guard case .available = model.availability,
              model.supportsLocale(Locale(identifier: request.language.rawValue)) else {
            throw CorrectionError.unavailable
        }
        do {
            let session = LanguageModelSession(model: model, instructions: CorrectionInstructions.of(request.language))
            let options = GenerationOptions(samplingMode: .greedy, maximumResponseTokens: Self.longestAnswer)
            return try await session.respond(to: request.text, options: options).content
        } catch {
            try Task.checkCancellation()
            throw Self.reason(for: error)
        }
    }

    /// The port's error for one of the framework's. iOS 27 and macOS 27 throw other types than 26 does.
    static func reason(for error: any Error) -> CorrectionError {
        if #available(iOS 27.0, macOS 27.0, *), let reason = reasonOnSystem27(for: error) { return reason }
        guard let error = error as? LanguageModelSession.GenerationError else { return .failed }
        switch error {
        case .guardrailViolation, .refusal: return .refused
        case .assetsUnavailable, .unsupportedLanguageOrLocale: return .unavailable
        default: return .failed
        }
    }

    @available(iOS 27.0, macOS 27.0, *)
    private static func reasonOnSystem27(for error: any Error) -> CorrectionError? {
        if let error = error as? LanguageModelError {
            switch error {
            case .guardrailViolation, .refusal: return .refused
            case .unsupportedLanguageOrLocale: return .unavailable
            default: return .failed
            }
        }
        if let error = error as? SystemLanguageModel.Error, case .assetsUnavailable = error { return .unavailable }
        return nil
    }
}
