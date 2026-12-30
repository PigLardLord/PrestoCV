import SwiftUI
import Testing

/// The phone picks the app's texts by its language and region: Spain and Portugal have texts of their own, and a phone
/// in another Spanish or in Brazil's Portuguese keeps those of Latin America and Brazil (#590).
@Suite("The language of the app on a phone")
struct PhoneLanguageTests {
    @Test("Spain and Portugal get their own texts, Latin America and Brazil theirs", arguments: [
        ("es-ES", "es-ES"), ("pt-PT", "pt-PT"), ("pt-BR", "pt"), ("es-MX", "es"), ("es-AR", "es"), ("es-419", "es"),
        ("pt-AO", "pt-PT"), ("pt-MZ", "pt-PT"), ("es-US", "es"),
    ])
    func varietyOfThePhone(phone: String, texts: String) {
        let picked = Bundle.preferredLocalizations(from: Bundle.main.localizations, forPreferences: [phone])

        #expect(picked.first == texts, "A phone in `\(phone)` reads `\(picked)` of `\(Bundle.main.localizations)`")
    }
}
