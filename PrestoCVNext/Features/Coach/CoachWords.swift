import PrestoCVPresentation
import SwiftUI

// The words of the coach's chat: the view model gives catalog keys, codes and the person's own text, and only the view
// turns them into words (R13).

extension LocalizedStringResource {
    /// The words in the language of the chat, which can be another than the app's (#968).
    func words(in locale: Locale) -> String {
        var resource = self
        resource.locale = locale
        return String(localized: resource)
    }
}

extension CoachText {
    /// The words as they are shown: the catalog's in the language of the chat, or the person's own.
    func shown(in locale: Locale) -> String {
        switch self {
        case .key(let key): LocalizedStringResource(String.LocalizationValue(key)).words(in: locale)
        case .words(let words): words
        }
    }
}

extension CoachQuestion {
    /// The question's words. The one about a language's level names the language.
    func words(in locale: Locale) -> LocalizedStringResource {
        if let subject {
            let language = subject.shown(in: locale)
            return "coach.question.languageLevel \(language)"
        }
        return LocalizedStringResource(String.LocalizationValue(key))
    }

    /// Whether the person can write the answer, not only tap it.
    var isWritten: Bool {
        switch input {
        case .field, .picks: true
        case .yesNo, .pick: false
        }
    }
}

extension CoachReply {
    /// What the person's bubble says.
    func shown(in locale: Locale) -> String {
        switch self {
        case .skipped: Self.skippedWords.words(in: locale)
        case .yes: Self.yesWords.words(in: locale)
        case .no: Self.noWords.words(in: locale)
        case .texts(let texts): texts.map { $0.shown(in: locale) }.joined(separator: ", ")
        }
    }

    private static let skippedWords: LocalizedStringResource = "coach.skipped"
    private static let yesWords: LocalizedStringResource = "coach.yes"
    private static let noWords: LocalizedStringResource = "coach.no"
}

extension CoachFootnote {
    /// What the chat says of the answers written, with the names of the languages as `locale` words them.
    func words(in locale: Locale) -> LocalizedStringResource {
        switch self {
        case .asWritten: "coach.footnote"
        case .write(let language): Self.write(in: LanguageName.inSentence(language.tag, in: locale))
        case .writeJob(let job, let language):
            Self.writeJob(chosen: job, in: LanguageName.inSentence(language.tag, in: locale))
        }
    }

    private static func write(in language: String) -> LocalizedStringResource {
        "coach.footnote.writeIn \(language)"
    }

    private static func writeJob(chosen job: String, in language: String) -> LocalizedStringResource {
        "coach.footnote.writeJob \(job) \(language)"
    }
}

extension CoachProblem {
    /// Why the answer was not taken, and what to write.
    var words: LocalizedStringResource {
        switch self {
        case .notANumber: "coach.problem.notANumber"
        case .numberOutOfRange(let first, let last): "coach.problem.numberOutOfRange \(first) \(last)"
        case .notAYear: "coach.problem.notAYear"
        case .yearOutOfRange(let first, let last):
            // As text: a year takes no separator of thousands
            Self.outOfRange(firstYear: String(first), lastYear: String(last))
        case .endBeforeStart: "coach.problem.endBeforeStart"
        case .tooLong: "coach.problem.tooLong"
        case .tooManyPicks(let most): "coach.problem.tooManyPicks \(most)"
        case .repeatedPick: "coach.problem.repeatedPick"
        case .notAnEmail: "coach.problem.notAnEmail"
        case .notAPhone: "coach.problem.notAPhone"
        case .notTaken: "coach.problem.notTaken"
        }
    }

    private static func outOfRange(firstYear: String, lastYear: String) -> LocalizedStringResource {
        "coach.problem.yearOutOfRange \(firstYear) \(lastYear)"
    }
}

extension CoachField {
    /// The kind of text the field asks for, which gives its keyboard and what AutoFill offers.
    var input: FieldInput {
        switch self {
        case .words, .lines: .sentence
        case .name: .personName
        case .jobTitle: .jobTitle
        case .company: .organization
        case .city: .city
        case .phone: .phone
        case .email: .email
        case .digits: .year
        }
    }
}
