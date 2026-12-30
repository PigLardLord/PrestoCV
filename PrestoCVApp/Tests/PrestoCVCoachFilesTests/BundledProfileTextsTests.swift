import DiagnosticLoggingTestSupport
import Foundation
import PrestoCVCoachFiles
import PrestoCVDomain
import Testing
import TradeCoach

@Suite("#993 · the fixed texts of a composed profile, by language")
struct BundledProfileTextsTests {
    /// The app's languages and varieties.
    static let languages = ["de", "en", "es", "es-ES", "fr", "it", "pt", "pt-PT"]

    /// The qualities the coach offers.
    private func offeredQualities() throws -> [String] {
        let script = Script.withoutForm(searchedFor: "campanaro", languages: Self.languages)
        let question = try #require(CoachSession(script: script).path.first { $0.id == .qualities })
        guard case .multiPick(let options, _, _) = question.kind else { return [] }
        return options.compactMap { if case .quality(let token) = $0 { token } else { nil } }
    }

    @Test("every language has both sentences on the years, and a text for each quality the coach offers",
          arguments: languages)
    func complete(language: String) async throws {
        let logger = RecordingLogger()
        let texts = try #require(await BundledProfileTexts(logger: logger).texts(for: language))
        let qualities = try offeredQualities()
        #expect(qualities.count == 5 && Set(texts.qualities.keys) == Set(qualities))
        #expect(texts.qualities.values.allSatisfy { !$0.isEmpty && !$0.hasSuffix(".") } && !texts.and.isEmpty)
        for sentence in [texts.oneYear, texts.years] {
            #expect(sentence.contains(ProfileTexts.yearsPlaceholder) && sentence.hasSuffix("."))
            let words = sentence.lowercased().split { !$0.isLetter }.map(String.init)
            #expect(!texts.yearWords.isDisjoint(with: words), "a profile with this sentence says the years")
        }
        #expect(logger.entries("coach.profile.textsUnreadable").isEmpty)
    }

    /// An age in each language, and years of experience said with the same words.
    static let ages: [(language: String, age: String, experience: String)] = [
        ("de", "Ich bin 45 Jahre alt.", "Ich habe 5 Jahre Erfahrung."),
        ("en", "I am 45 years old.", "I have 5 years of experience."),
        ("es", "Tengo 45 años.", "Tengo 5 años de experiencia."),
        ("es-ES", "Tengo 45 años y vivo en Soria.", "Tengo 5 años de experiencia."),
        ("fr", "J’ai 45 ans.", "J’ai 5 ans d’expérience."), ("it", "Ho 45 anni.", "Ho 5 anni di esperienza."),
        ("pt", "Tenho 45 anos de idade.", "Tenho 5 anos de experiência."),
        ("pt-PT", "Tenho 45 anos.", "Tenho 5 anos de experiência."),
    ]

    @Test("in every language an age leaves the years of experience to say, and experience does not", arguments: ages)
    func ageIsNoExperience(language: String, age: String, experience: String) async throws {
        let texts = try #require(await BundledProfileTexts(logger: RecordingLogger()).texts(for: language))
        let answers = ProfileAnswers(years: 5, yearsSlot: "years", qualities: [], aboutThem: nil)
        func profile(_ summary: String) -> ComposedProfile? {
            CV(id: CVID(UUID()), personal: PersonalDetails(fullName: "Ada", summary: summary))
                .composedProfile(from: answers, texts: texts, isCutOff: { _ in false })
        }
        #expect(profile(age)?.sentences.map(\.source) == [.years, .text])
        #expect(profile(experience) == nil, "one sentence that says the years leaves nothing to join")
    }

    @Test("a German line that ends with an article goes on in the next one, though the noun has a capital",
          arguments: ["Ich suche eine\nStelle im Lager", "Ich arbeite gern mit den\nKollegen"])
    func germanLineBreak(summary: String) async throws {
        let texts = try #require(await BundledProfileTexts(logger: RecordingLogger()).texts(for: "de"))
        let answers = ProfileAnswers(years: 5, yearsSlot: "years", qualities: [], aboutThem: nil)
        let profile = CV(id: CVID(UUID()), personal: PersonalDetails(fullName: "Ada", summary: summary))
            .composedProfile(from: answers, texts: texts, isCutOff: { _ in false })
        #expect(profile?.sentences.last?.text == summary.replacing("\n", with: " ") + ".")
        #expect(texts.goesOnAfter.isDisjoint(with: ["ein", "das", "die", "mit"]), "a sentence can end with these")
    }

    @Test("a tag reads its own variety, else its language, and a language the app lacks has no texts")
    func lookup() async {
        let texts = BundledProfileTexts(logger: RecordingLogger())
        let portugal = await texts.texts(for: "pt-PT"), brazil = await texts.texts(for: "pt-BR")
        let portuguese = await texts.texts(for: "pt")
        #expect(portugal?.qualities["teamwork"] == "trabalho em equipa")
        #expect(brazil?.qualities["teamwork"] == "trabalho em equipe" && brazil == portuguese)
        let none = await texts.texts(for: "nl"), outside = await texts.texts(for: "../ProfileTexts/it")
        #expect(none == nil && outside == nil)
    }

    @Test("a file that does not read gives no texts, and is logged")
    func unreadable() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("profile-texts-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("[]".utf8).write(to: root.appendingPathComponent("it.json"))
        let logger = RecordingLogger()
        let texts = await BundledProfileTexts(root: root, logger: logger).texts(for: "it-IT")
        #expect(texts == nil && logger.entries("coach.profile.textsUnreadable").count == 1)
    }
}
