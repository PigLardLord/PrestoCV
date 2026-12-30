import PrestoCVDomain

/// The app's fixed texts of a composed profile (#993), by the language a CV is written in.
public protocol ProfileTextsReading: Sendable {
    /// The texts of the BCP 47 `tag`: those of the full tag, else those of its language. Nil when the app has none,
    /// never those of another language (R13).
    func texts(for tag: String) async -> ProfileTexts?
}

/// What a profile is composed with, besides the CV: what the person told the coach, the fixed texts of the CV's
/// language and the rule that finds a text cut off. And what they decided, which outlives the editor.
public protocol ProfileComposing: Sendable {
    /// Nil for a CV that was not made with the coach, and in a build that does not offer it.
    func composer(for cv: CV) async -> ProfileComposer?
    /// Keeps the coach's `sentences` of a proposal the person did not want, or with nil forgets that they did not. The
    /// store logs a failure.
    func keepDeclined(_ sentences: [String]?, for cv: CVID) async throws(CoachRecordFailure)
}

/// Composes the profile of a CV as it is at each call, so a proposal follows what the person writes.
public struct ProfileComposer: Sendable {
    /// The coach's sentences of the proposal the person did not want, on an earlier visit too.
    public let declined: [String]?
    private let answers: ProfileAnswers
    private let texts: ProfileTexts?
    private let isCutOff: @Sendable (String) -> Bool

    public init(answers: ProfileAnswers, declined: [String]?, texts: ProfileTexts?,
                isCutOff: @escaping @Sendable (String) -> Bool) {
        self.answers = answers
        self.declined = declined
        self.texts = texts
        self.isCutOff = isCutOff
    }

    /// The profile to propose for `cv`; nil when there is none (`CV.composedProfile(from:texts:isCutOff:)`).
    public func profile(of cv: CV) -> ComposedProfile? {
        cv.composedProfile(from: answers, texts: texts, isCutOff: isCutOff)
    }
}
