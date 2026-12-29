@testable import PrestoCVPresentation
import Testing

/// The languages the coach's first question offers (#968): those a CV can be made in, in the person's order.
@Suite("The languages the coach offers for the CV")
struct CoachLanguageTests {
    private static let supported = languages(["de", "en", "es", "fr", "it", "pt"])
    private static let names = [
        "de": "Tedesco", "en": "Inglese", "es": "Spagnolo", "fr": "Francese", "it": "Italiano", "pt": "Portoghese",
        "nl": "Olandese",
    ]

    private static func languages(_ tags: [String]) -> [ExportLanguage] { tags.compactMap(ExportLanguage.init) }

    private func offered(
        _ supported: [ExportLanguage] = supported, app: String, region: String?
    ) -> [CoachLanguage] {
        CoachLanguage.offered(supported, app: .preferred([app]), region: region) {
            Self.names[$0.tag, default: ""] < Self.names[$1.tag, default: ""]
        }
    }

    @Test("The app's language comes first, then English, then the others by name", arguments: [
        ("it", ["it", "en", "fr", "pt", "es", "de"]),
        ("en", ["en", "fr", "it", "pt", "es", "de"]),
        // The app's own variety is the one offered, once
        ("pt-PT", ["pt-PT", "en", "fr", "it", "es", "de"]),
    ])
    func order(app: String, expected: [String]) {
        #expect(offered(app: app, region: nil).map(\.language.tag) == expected)
    }

    @Test("A language the app gains is offered by itself, with no flag of ours")
    func gained() throws {
        let offered = offered(Self.supported + Self.languages(["nl"]), app: "it", region: "IT")
        #expect(offered.map(\.language.tag) == ["it", "en", "fr", "nl", "pt", "es", "de"])
        let dutch = try #require(offered.first { $0.language.tag == "nl" })
        #expect(dutch.country == nil)
    }

    @Test("An app's language no CV can be made in is not offered")
    func appLanguageUnsupported() {
        #expect(offered(app: "nl", region: nil).map(\.language.tag) == ["en", "fr", "it", "pt", "es", "de"])
    }

    @Test("A country's code is drawn as its flag, and no other text is", arguments: [
        ("IT", "🇮🇹"), ("GB", "🇬🇧"), ("ZZ", "🇿🇿"), ("it", nil), ("ITA", nil), ("I1", nil), ("", nil), (nil, nil),
    ] as [(String?, String?)])
    func emoji(country: String?, flag: String?) {
        #expect(CoachLanguage(language: .preferred(["it"]), country: country).flag == flag)
    }

    @Test("The flag follows the person's variety where a language has more than one", arguments: [
        ("it", "IT", ["IT", "GB", "FR", "PT", "ES", "DE"]),
        ("it", "IE", ["IT", "IE", "FR", "PT", "ES", "DE"]),
        ("en", "BR", ["GB", "FR", "IT", "BR", "ES", "DE"]),
        ("pt", "DE", ["BR", "GB", "FR", "IT", "ES", "DE"]),
        ("pt", "PT", ["PT", "GB", "FR", "IT", "ES", "DE"]),
        ("pt-PT", "DE", ["PT", "GB", "FR", "IT", "ES", "DE"]),
    ])
    func flags(app: String, region: String, expected: [String?]) {
        #expect(offered(app: app, region: region).map(\.country) == expected)
    }
}
