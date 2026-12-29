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
        let script = Script.withoutForm(searchedFor: "campanaro")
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
