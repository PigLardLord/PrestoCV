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
    /// Keeps what the person decided, in place of what they had decided before. The store logs a failure.
    func keep(_ choice: ProfileChoice, for cv: CVID) async throws(CoachRecordFailure)
}

/// What the person decided on the proposals for a CV.
public struct ProfileChoice: Hashable, Sendable {
    public static let none = ProfileChoice(declined: nil, used: nil)

    /// The coach's sentences of the proposal they did not want; nil while they did not say so.
    public var declined: [String]?
    /// The profile they used, with the text it took the place of; nil when they used none, or took it back.
    public var used: UsedProfile?

    public init(declined: [String]?, used: UsedProfile?) {
        self.declined = declined
        self.used = used
    }
}

/// A profile the person used. It says something of the CV only while the CV has `text`.
public struct UsedProfile: Hashable, Sendable {
    /// The text it took the place of, which can come back; empty when the CV had none.
    public let before: String
    /// The text in the CV.
    public let text: String
    /// Whether the person changed the proposed words.
    public let isEdited: Bool

    public init(before: String, text: String, isEdited: Bool) {
        self.before = before
        self.text = text
        self.isEdited = isEdited
    }
}

/// Composes the profile of a CV as it is at each call, so a proposal follows what the person writes.
public struct ProfileComposer: Sendable {
    /// What the person decided, on an earlier visit too.
    public let choice: ProfileChoice
    private let answers: ProfileAnswers
    private let texts: ProfileTexts?
    private let isCutOff: @Sendable (String) -> Bool

    public init(answers: ProfileAnswers, choice: ProfileChoice, texts: ProfileTexts?,
                isCutOff: @escaping @Sendable (String) -> Bool) {
        self.answers = answers
        self.choice = choice
        self.texts = texts
        self.isCutOff = isCutOff
    }

    /// The profile to propose for `cv`; nil when there is none (`CV.composedProfile(from:texts:isCutOff:)`).
    public func profile(of cv: CV) -> ComposedProfile? {
        cv.composedProfile(from: answers, texts: texts, isCutOff: isCutOff)
    }
}
