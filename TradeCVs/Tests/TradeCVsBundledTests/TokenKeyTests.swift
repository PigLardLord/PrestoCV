import Foundation
import Testing
import TradeCVs
import TradeCVsBundled
import TradeCoach

/// The coach asks the questions of a trade by catalog keys made from the form's tokens (R13; coach analysis 3). A form
/// whose token has no text in one of the app's languages would show a placeholder where the question belongs, so it
/// cannot ship (#866).
@Suite("The catalog texts of the bundled forms' tokens")
struct TokenKeyTests {
    static let languages = ["de", "en", "es", "es-ES", "fr", "it", "pt", "pt-PT"]

    func form(flags: [String] = [], employerTypes: [String] = [], roles: [String] = [], slots: [String] = []) throws -> TradeCV {
        try TradeCV.decoded(from: FormFixture.json(trade: "cook", flags: flags, employerTypes: employerTypes, slots: slots, roles: roles))
    }

    /// A catalog with each key in the languages given, each with a text of its own.
    /// The catalog's languages are the ones its keys have (and its source language): `other.key` has them all, so that
    /// a test's own keys are held to them.
    func catalog(_ keys: [String: [String]], states: [String: String] = [:], blank: Set<String> = [], filler: [String] = languages) throws -> CatalogTexts {
        let entries = keys.merging(["other.key": filler]) { first, _ in first }.map { key, languages in
            let localizations = languages.map { language in
                let value = blank.contains("\(key)/\(language)") ? " " : "\(key) in \(language)"
                let state = states["\(key)/\(language)"] ?? "translated"
                return #""\#(language)": {"stringUnit": {"state": "\#(state)", "value": "\#(value)"}}"#
            }
            return #""\#(key)": {"localizations": {\#(localizations.joined(separator: ","))}}"#
        }
        return try CatalogTexts(catalog: Data(#"{"sourceLanguage": "en", "version": "1.0", "strings": {\#(entries.joined(separator: ","))}}"#.utf8))
    }

    func problems(_ form: TradeCV, _ catalog: CatalogTexts) -> [TokenProblem] {
        TokenKeyCheck.problems(of: [(file: "it-IT/cook.json", form: form)], in: catalog)
    }

    @Test("The keys come from the coach: a flag, a role and an employer type of the form, and no generic question's")
    func derivedKeys() throws {
        let form = try form(flags: ["haccp", "driving-licence"], employerTypes: ["restaurant"], roles: ["sous-chef"])
        let keys = TokenKeyCheck.keys(of: form)
        #expect(keys.contains("coach.flag.haccp"))
        #expect(keys.contains("coach.flag.driving-licence"))
        #expect(keys.contains("coach.role.sous-chef"))
        #expect(keys.contains("coach.employer.restaurant"))
        #expect(!keys.contains { $0.hasPrefix("coach.question.") || $0.hasPrefix("coach.language.") })
    }

    @Test("The required languages are the catalog's own: every language any key has, and its source language")
    func appLanguages() throws {
        #expect(try catalog([:]).languages == Self.languages)
        #expect(try catalog([:], filler: ["en", "ja"]).languages == ["en", "ja"])
        let onlySource = try CatalogTexts(catalog: Data(#"{"sourceLanguage": "en", "strings": {"a": {}}}"#.utf8))
        #expect(onlySource.languages == ["en"])
    }

    @Test("A language that only some keys have in the catalog is required for every key of a form")
    func languageOfSomeKeys() throws {
        let form = try form(flags: ["haccp"])
        let catalog = try catalog(["coach.flag.haccp": Self.languages], filler: Self.languages + ["nl"])
        #expect(problems(form, catalog) == [.noText(file: "it-IT/cook.json", key: "coach.flag.haccp", language: "nl")])
    }

    @Test("A form whose every key has a text in every language passes")
    func complete() throws {
        let form = try form(flags: ["haccp"], employerTypes: ["restaurant"])
        let catalog = try catalog(["coach.flag.haccp": Self.languages, "coach.employer.restaurant": Self.languages])
        #expect(problems(form, catalog).isEmpty)
    }

    @Test("A key that is not in the catalog at all fails in each language")
    func missingKey() throws {
        let form = try form(flags: ["haccp"])
        let problems = problems(form, try catalog([:]))
        #expect(problems == Self.languages.map { .noText(file: "it-IT/cook.json", key: "coach.flag.haccp", language: $0) })
    }

    @Test("A key with no text in one language fails, naming the key and the language")
    func missingLanguage() throws {
        let form = try form(flags: ["haccp"])
        let catalog = try catalog(["coach.flag.haccp": Self.languages.filter { $0 != "pt-PT" }])
        let missing = TokenProblem.noText(file: "it-IT/cook.json", key: "coach.flag.haccp", language: "pt-PT")
        #expect(problems(form, catalog) == [missing])
    }

    @Test("An option's key is held to the same rule as a question's")
    func missingOptionKey() throws {
        let form = try form(flags: ["haccp"], employerTypes: ["restaurant", "canteen"])
        let catalog = try catalog(["coach.flag.haccp": Self.languages, "coach.employer.restaurant": Self.languages])
        #expect(problems(form, catalog).map(\.description).allSatisfy { $0.contains("coach.employer.canteen") })
        #expect(problems(form, catalog).count == Self.languages.count)
    }

    @Test("A blank text, and a text still to be translated or reviewed, is no text")
    func notATranslation() throws {
        let form = try form(flags: ["haccp"])
        let catalog = try catalog(
            ["coach.flag.haccp": Self.languages],
            states: ["coach.flag.haccp/de": "needs_review", "coach.flag.haccp/fr": "new"], blank: ["coach.flag.haccp/es"])
        #expect(problems(form, catalog) == ["de", "es", "fr"].map { .noText(file: "it-IT/cook.json", key: "coach.flag.haccp", language: $0) })
    }

    @Test("A key that has only plural variations has no text")
    func variationsOnly() throws {
        let form = try form(flags: ["haccp"])
        let others = Self.languages.map { #""\#($0)": {"stringUnit": {"state": "translated", "value": "x"}}"# }.joined(separator: ",")
        let data = Data(#"{"strings": {"other.key": {"localizations": {\#(others)}}, "coach.flag.haccp": {"localizations": {"en": {"variations": {"plural": {}}}}}}}"#.utf8)
        #expect(problems(form, try CatalogTexts(catalog: data)).count == Self.languages.count)
    }

    @Test("A token the coach has no metadata for fails, because the coach would never ask it")
    func unaskedToken() throws {
        let form = try form(flags: ["haccp", "bell-tower-access"])
        let catalog = try catalog(["coach.flag.haccp": Self.languages])
        #expect(problems(form, catalog) == [.notAsked(file: "it-IT/cook.json", token: "flag bell-tower-access")])
    }

    @Test("A token shared by two forms has one key, and is reported for each form")
    func sharedToken() throws {
        let form = try form(flags: ["driving-licence"])
        let missing = TokenKeyCheck.problems(of: [(file: "it-IT/a.json", form: form), (file: "it-IT/b.json", form: form)], in: try catalog([:]))
        #expect(Set(missing.map(\.description)).count == 2 * Self.languages.count)
    }

    @Test("A file that is not a catalog is refused")
    func notACatalog() {
        #expect(throws: DecodingError.self) { try CatalogTexts(catalog: Data("{}".utf8)) }
    }

    // MARK: The bundled forms

    /// The app's catalog: `TradeCVs/Tests/TradeCVsBundledTests/TokenKeyTests.swift` is three folders under the repository.
    /// These tests run with `swift test`, where the repository is (Linux CI, the Mac check), and no test plan runs them (R16).
    static var catalogFile: URL {
        URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("PrestoCVNext/Resources/Localizable.xcstrings")
    }

    @Test("The app's catalog is where the check reads it, and has the app's languages")
    func catalogIsFound() throws {
        let catalog = try CatalogTexts(catalog: Data(contentsOf: Self.catalogFile))
        #expect(!catalog.texts.isEmpty)
        for language in Self.languages {
            #expect(catalog.texts.values.contains { $0[language] != nil }, "\(language)")
        }
    }

    @Test("Every qualification the coach can ask has its question in every app language, and no other is there")
    func qualificationsHaveQuestions() throws {
        let catalog = try CatalogTexts(catalog: Data(contentsOf: Self.catalogFile))
        let asked = Set(TokenKinds.standard.flags.keys.map {
            CatalogKey.question(Question(id: .flag($0), kind: .yesNo, askedWhen: .always))
        })
        let worded = catalog.texts.keys.filter { $0.hasPrefix("coach.flag.") }
        #expect(Set(worded).subtracting(asked).isEmpty)
        // The one practice of the pilot trades waits for a trade that asks it
        #expect(asked.subtracting(worded) == ["coach.flag.plc"])
        for key in worded {
            #expect(catalog.languages.allSatisfy { catalog.texts[key]?[$0] != nil }, "\(key)")
        }
    }

    @Test("Every language the app supports has a name for the coach's questions and the CV, in every app language")
    func supportedLanguagesHaveNames() throws {
        let headings = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "CVPDFExporter/Sources/CVBundledHeadings/Headings/index.json")
        let supported = try JSONDecoder().decode([String].self, from: Data(contentsOf: headings))
        let catalog = try CatalogTexts(catalog: Data(contentsOf: Self.catalogFile))
        let codes = Script.languages(supported, first: "en")
        #expect(codes.count > 1)
        for code in codes {
            let key = try #require(CatalogKey.option(.language(code)))
            #expect(catalog.languages.allSatisfy { catalog.has(key, in: $0) }, "\(key)")
        }
    }

    @Test("Every key the coach derives from a bundled form has a text in every app language")
    func bundledFormsHaveTexts() async throws {
        let listing = await BundledTradeForms().rawForms()
        #expect(listing.unreadable.isEmpty, "\(listing.unreadable)")
        let catalog = try CatalogTexts(catalog: Data(contentsOf: Self.catalogFile))
        let forms = try listing.forms.map { (file: $0.file, form: try $0.decoded()) }
        let problems = TokenKeyCheck.problems(of: forms, in: catalog)
        #expect(problems.isEmpty, "\(problems.map(\.description))")
    }
}
