import TradeCVs

// MARK: - A question of the coach

/// One question of the coach: what it asks, how it is answered and when it is asked. It holds no words: the view shows
/// the text of the catalog key that `CatalogKey` names for it (R13; coach analysis 3).
public struct Question: Sendable, Equatable {
    public let id: QuestionID
    public let kind: QuestionKind
    /// The condition on earlier answers under which the question is on the path.
    public let askedWhen: Condition

    public init(id: QuestionID, kind: QuestionKind, askedWhen: Condition) {
        self.id = id
        self.kind = kind
        self.askedWhen = askedWhen
    }
}

/// What a question asks, which is also the key its answer is kept under (coach analysis 2.2 and 5.2).
public enum QuestionID: Hashable, Sendable {
    /// "Come ti chiami?"
    case name
    /// How the job's role reads: one of the trade's names or the person's own words; with no trade, "Che lavoro fai?".
    case roleForm
    /// The job the CV names when the person picked a trade of the phrase bank and does not hold a qualification it
    /// needs: the close trade's name or their own words.
    case roleWithout
    /// "Da quanti anni fai questo lavoro?": the band and the slot `years`.
    case years
    /// Where the latest job is or was: the job's company and the slot `employer`.
    case employer
    case jobCity
    case startYear
    /// "Ci lavori ancora?", a gate: skipped, it counts as No.
    case stillThere
    case endYear
    /// What the person does on a typical day of the latest job: with the two questions after it, what the CV says of
    /// the job, in the person's own words (ADR 0047).
    case jobTasks
    /// The tools, machines or programs of the latest job.
    case jobTools
    /// Something of the latest job that went well.
    case jobResult
    /// "Che tipo di posto è?", with the employer types of the trade.
    case employerType
    /// A role of the trade's vocabulary, as a yes or no.
    case role(String)
    /// A flag of the trade's vocabulary, as a yes or no.
    case flag(String)
    /// A slot of the trade's vocabulary that no generic question answers.
    case slot(String)
    /// "Hai fatto altri lavori prima?", a gate.
    case earlierJobs
    /// A field of the earlier job of that number, counted from 1.
    case earlierJob(Int, JobField)
    /// "Ancora un lavoro?" after the earlier job of that number, a gate.
    case anotherJob(Int)
    case degree
    case school
    /// The year the studies ended.
    case studyYear
    case languages
    /// The level of a language the person picked or wrote.
    case languageLevel(LanguageName)
    case qualities
    case goals
    /// "Le righe del CV: al maschile o al femminile?"
    case gender
    case phone
    case email
    case homeCity

    /// Whether the open answer is a name or a contact, which reads the same in every language (#968).
    var asksForAName: Bool {
        switch self {
        case .name, .employer, .jobCity, .school, .phone, .email, .homeCity,
             .earlierJob(_, .company), .earlierJob(_, .city): true
        default: false
        }
    }
}

/// A field of an earlier job, in the order asked. An earlier job is asked what the person did and what went well, not
/// its tools: with those too, the longest session could keep more texts beside the CV than a section holds.
public enum JobField: String, Sendable, CaseIterable {
    case role, company, city, from, to, tasks, result

    var kind: QuestionKind {
        switch self {
        case .role, .company, .city, .tasks, .result: .open
        case .from, .to: .year
        }
    }
}

/// A language the person speaks: one of the options, by its code, or one they wrote.
public enum LanguageName: Hashable, Sendable {
    case code(String)
    case written(String)
}

// MARK: - How a question is answered

/// How a question is answered.
public enum QuestionKind: Sendable, Equatable {
    /// Words, kept as written.
    case open
    /// A whole number in the range, typed as digits.
    case number(ClosedRange<Int>)
    /// A year of four digits, from 1900 to the year it is.
    case year
    case yesNo
    /// One of the options, or the person's own words where `allowsOwn`.
    case pick(options: [Choice], allowsOwn: Bool)
    /// Some of the options and, where `allowsOwn`, words of the person's own; at most `max` in all when it is set.
    case multiPick(options: [Choice], max: Int?, allowsOwn: Bool)
}

/// An option of a pick. It holds a token, never words: the view shows the text of its catalog key, or for a trade's
/// name the form's own words.
public enum Choice: Hashable, Sendable {
    /// One of the names of the trade, or of its close trade (`Script.names(for:)`), as the role reads.
    case roleName(RoleName)
    case employerType(String)
    /// "Un altro posto": no employer type of the trade.
    case anotherPlace
    /// A language by its code, such as `it`.
    case language(String)
    case level(LanguageLevel)
    case quality(String)
    case gender(Gender)
}

/// Which of the trade's names the role reads as.
public enum RoleName: String, Sendable, CaseIterable {
    /// The name for a man, which also sets the masculine wordings.
    case masculine
    /// The name for a woman, which also sets the feminine wordings.
    case feminine
    /// The shown name of a trade with one name for both, which sets no gender.
    case shown
}

/// The level of a language, as the editor's levels: the CEFR levels and native.
public enum LanguageLevel: String, Sendable, CaseIterable {
    case a1, a2, b1, b2, c1, c2, native
}

// MARK: - When a question is asked

/// The condition on the answers before a question under which it is on the path. A question it names must be on the
/// path before it; a question not answered yet meets no condition but `always`.
public enum Condition: Sendable, Equatable {
    case always
    /// The gate was answered Yes.
    case yes(QuestionID)
    /// The gate was answered No or skipped: a skipped gate counts as No (coach analysis 2.4).
    case no(QuestionID)
    /// The question was answered in the person's own words.
    case ownWords(QuestionID)
    /// The person does not hold one of these qualifications: they answered No, or skipped it.
    case notHeld([String])
    /// The person picked one of the trade's names for the role, and does not hold one of these qualifications.
    case pickedNotHeld([String])
    /// The person picked or wrote this language.
    case languagePicked(LanguageName)
}
