import CVDrafting
@testable import CVDraftingFoundationModels
import FoundationModels
import Testing

/// The adapter without the model, which no test runs: the probe measured what it answers (ADR 0047, "The gates").
@Suite("The on-device corrector")
struct FoundationModelsCorrectorTests {
    @Test("Each language has instructions of its own")
    func instructions() {
        let all = CorrectionLanguage.allCases.map(CorrectionInstructions.of)
        #expect(Set(all).count == CorrectionLanguage.allCases.count)
    }

    private func reason(_ error: LanguageModelSession.GenerationError) -> CorrectionError {
        FoundationModelsCorrector.reason(for: error)
    }

    @Test("The framework's errors read as the port's")
    func errors() {
        let context = LanguageModelSession.GenerationError.Context(debugDescription: "")
        #expect(reason(.guardrailViolation(context)) == .refused)
        #expect(reason(.assetsUnavailable(context)) == .unavailable)
        #expect(reason(.unsupportedLanguageOrLocale(context)) == .unavailable)
        #expect(reason(.rateLimited(context)) == .failed)
        #expect(FoundationModelsCorrector.reason(for: CancellationError()) == .failed)
    }
}
