internal import PrestoCVDomain
import PrestoCVWorkflowPorts

/// What was found on the texts of the CV an editor has open, by the words of each text: a text the person changes has
/// nothing until it is asked for, and an answer that comes late, for the words before, is on no card.
struct CorrectionsRead {
    struct Question: Hashable {
        let text: String
        /// The one the correction is made in: a CV that keeps the language found in its words asks nothing again.
        let language: DocumentLanguage
        let isEndMeant: Bool

        init(_ text: OwnText, _ language: DocumentLanguage) {
            self.text = text.text
            self.language = language
            isEndMeant = text.decision?.isEndMeant ?? false
        }
    }

    let correcting: any OwnTextCorrecting
    /// The language the words of a CV that keeps none tell; the one a CV keeps comes first.
    var languageOfTheWords: DocumentLanguage?
    /// The corrections by what was asked; nil where there is nothing to propose.
    private var found: [Question: TextCorrection?] = [:]

    init(correcting: any OwnTextCorrecting) { self.correcting = correcting }

    private func language(of cv: CV) -> DocumentLanguage? { cv.language ?? languageOfTheWords }

    /// Nil for a CV in a language with no corrections.
    private func question(on text: OwnText, in cv: CV) -> Question? {
        correcting.correctionLanguage(for: language(of: cv)).map { Question(text, $0) }
    }

    func texts(of cv: CV) -> [OwnText] {
        let language = language(of: cv)
        return cv.ownTexts { correcting.isCutOff($0, in: language) }
    }

    /// The correction to decide on for `text` of `cv`.
    func correction(of text: OwnText, in cv: CV) -> TextCorrection? {
        guard text.waitsForACorrection, let question = question(on: text, in: cv) else { return nil }
        return found[question] ?? nil
    }

    /// The first text of `cv` nobody asked a correction for.
    func next(in cv: CV) -> Question? {
        texts(of: cv).lazy.filter(\.waitsForACorrection).compactMap { question(on: $0, in: cv) }
            .first { found.index(forKey: $0) == nil }
    }

    mutating func keep(_ correction: TextCorrection?, for question: Question) {
        found.updateValue(correction, forKey: question)
    }

    func counts(in cv: CV) -> CorrectionCounts {
        let texts = texts(of: cv)
        return CorrectionCounts(corrections: texts.count { correction(of: $0, in: cv) != nil },
                                cutOffs: texts.count(where: \.seemsCutOff))
    }
}
