#if DEBUG
import CVDrafting

/// Invented answers of the on-device model and of the system's spelling checker, for the tests of the corrections' card
/// and page (#993): the use case and its check are the app's own, and no model runs. They hold no one's data. They
/// exist in Debug builds only (`ReleaseHygieneTests`) and are chosen by the composition from a launch argument
/// (`LaunchFixtures`).
struct InventedCorrections: TextCorrecting, KnownWords {
    /// What each invented text of the tests becomes; any other text comes back as it is
    private static let corrected = [
        "preparo gli ordini con il lettore di codici perche sono precisa":
            "Preparo gli ordini con il lettore di codici perché sono precisa.",
        "Controllo le bolle e gestisco il magazino.": "Controllo le bolle e gestisco il magazzino.",
    ]
    /// The words the invented dictionary has not, with the spelling it offers
    private static let misspelled = ["perche": "perché", "magazino": "magazzino"]

    @concurrent func corrected(_ request: CorrectionRequest) async throws -> String {
        Self.corrected[request.text] ?? request.text
    }

    @concurrent func known(among words: Set<String>, in language: CorrectionLanguage) async -> Set<String>? {
        words.filter { Self.misspelled[$0.lowercased()] == nil }
    }

    @concurrent func guesses(for word: String, in language: CorrectionLanguage) async -> [[String]] {
        Self.misspelled[word].map { [[$0]] } ?? []
    }
}
#endif
