import Foundation
import TradeCVs
import TradeCoach

/// The texts of the app's string catalog: for each key, the text of each language that has one. A text that is blank, or
/// whose state is not `translated`, is no text; a key that holds only variations (plurals) has none either.
struct CatalogTexts: Equatable {
    let texts: [String: [String: String]]
    /// The catalog's own languages, sorted: its source language and every language that has a localization of any key
    /// (even an untranslated one). A form's key is required in each of them, whatever the coach's script lists.
    let languages: [String]

    private struct File: Decodable {
        struct Entry: Decodable {
            struct Localization: Decodable {
                struct Unit: Decodable {
                    let state: String?
                    let value: String?
                }

                let stringUnit: Unit?
            }

            let localizations: [String: Localization]?
        }

        let sourceLanguage: String?
        let strings: [String: Entry]
    }

    /// Reads a catalog as Xcode writes it; throws for a file that is not one.
    init(catalog data: Data) throws {
        let file = try JSONDecoder().decode(File.self, from: data)
        languages = Set(file.strings.values.flatMap { ($0.localizations ?? [:]).keys } + [file.sourceLanguage].compactMap { $0 }).sorted()
        texts = file.strings.mapValues { entry in
            (entry.localizations ?? [:]).compactMapValues { localization in
                guard let unit = localization.stringUnit, unit.state ?? "translated" == "translated",
                      let value = unit.value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                return value
            }
        }
    }

    func has(_ key: String, in language: String) -> Bool { texts[key]?[language] != nil }
}

/// A key of a bundled form that the catalog cannot give in every app language, or a token the coach cannot ask.
enum TokenProblem: Equatable, CustomStringConvertible {
    case noText(file: String, key: String, language: String)
    /// A token with no metadata in code: the coach does not ask it, so its CV would never be answerable.
    case notAsked(file: String, token: String)

    var description: String {
        switch self {
        case .noText(let file, let key, let language): "\(file): the key \(key) has no text in \(language)"
        case .notAsked(let file, let token): "\(file): the coach does not ask \(token): it has no metadata in code (TokenKinds)"
        }
    }
}

enum TokenKeyCheck {
    /// The keys the coach derives from a form's own vocabulary: the question of each role, flag and slot it asks, and the
    /// key of each employer type it offers. Made from the script and `CatalogKey`, never from a rule of its own. The
    /// generic questions are the coach's, not the form's.
    static func keys(of form: TradeCV) -> [String] {
        let questions = CoachSession(script: Script(form: form, languages: [])).path
        var keys: [String] = []
        for question in questions {
            switch question.id {
            case .role, .flag, .slot: keys.append(CatalogKey.question(question))
            default: break
            }
            keys += options(of: question.kind).compactMap { choice in
                if case .employerType = choice { CatalogKey.option(choice) } else { nil }
            }
        }
        return keys
    }

    static func problems(of forms: [(file: String, form: TradeCV)], in catalog: CatalogTexts) -> [TokenProblem] {
        var problems: [TokenProblem] = []
        for (file, form) in forms.sorted(by: { $0.file < $1.file }) {
            problems += Script(form: form, languages: []).unasked.map { .notAsked(file: file, token: $0) }
            for key in keys(of: form).uniqued {
                problems += catalog.languages.filter { !catalog.has(key, in: $0) }.map { .noText(file: file, key: key, language: $0) }
            }
        }
        return problems
    }

    private static func options(of kind: QuestionKind) -> [Choice] {
        switch kind {
        case .pick(let options, _), .multiPick(let options, _, _): options
        case .open, .number, .year, .yesNo: []
        }
    }
}

extension Array where Element: Hashable {
    /// The elements in order, each once.
    var uniqued: [Element] {
        var seen: Set<Element> = []
        return filter { seen.insert($0).inserted }
    }
}
