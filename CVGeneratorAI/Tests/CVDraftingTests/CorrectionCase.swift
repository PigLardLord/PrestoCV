@testable import CVDrafting
import CVDraftingTestSupport
import Testing

/// A person's text, a correction of it and what the check says; no refusal is a correction let through.
struct CorrectionCase: Sendable, CustomTestStringConvertible {
    let language: CorrectionLanguage
    let written: String
    let corrected: String
    let refusal: CorrectionCheck.Refusal?

    init(_ language: CorrectionLanguage, _ written: String, _ corrected: String,
         _ refusal: CorrectionCheck.Refusal? = nil) {
        self.language = language
        self.written = written
        self.corrected = corrected
        self.refusal = refusal
    }

    var testDescription: String { "\(language.rawValue): \(corrected)" }

    func check(with dictionary: any KnownWords = SampleDictionary()) async {
        let check = CorrectionCheck(language: language, dictionary: dictionary)
        let found = await check.refusal(of: corrected, for: written)
        #expect(found == refusal, "\(written) -> \(corrected): \(String(describing: found))")
    }
}
