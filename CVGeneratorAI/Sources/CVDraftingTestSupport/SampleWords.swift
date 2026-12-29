import CVDrafting

/// What the system's spelling checker answered on a Mac about the words of the tests, so that Linux can test the check
/// of a correction. The adapter's own tests ask the real checker again.
public enum SampleWords {
    /// Words no dictionary of the language has, in small letters or with a capital.
    public static func unknown(_ language: CorrectionLanguage) -> Set<String> {
        switch language {
        case .english: words("experiance responsable medecine licenced allways apointments swiftui rieder drived")
        case .italian: words("pasticeria ciocolatini rieder bonaldi bonardi muletto unofficcina dicianove picole "
            + "unaltra aprendiste colega carrellista mulettista pulizzia")
        case .german: words("bestelungen gearbeited fur trokner bonaldi konnen cheffin")
        case .french: words("collegue repond aprentis carelage fenetres rieder rieger macon bonaldi")
        case .spanish: words("acidente ija vien tambien rieder rieger estube bonaldi")
        case .portuguese: words("electricas portoes nocões basicas rieder rieger tambem empilhador bonaldi")
        }
    }

    /// Words the language has, which a correction may not put in place of one another.
    public static func known(_ language: CorrectionLanguage) -> Set<String> {
        switch language {
        case .english: words("licensed unlicensed paid unpaid junior senior waiter writer drive drove cook cooked "
            + "experience medicine")
        case .italian: words("esperto inesperto tornitore fornitore lavorato lavoro cassiere corriere operaio operaia "
            + "pasticceria piccole un'officina")
        case .german: words("erfahren unerfahren fuhren führen konnte könnte bezahlt unbezahlt fahren gearbeitet")
        case .french: words("vendeuse vendeur deuxième douzième travaille travaillé enfant enfants prend prends payé "
            + "impayé collègue")
        case .spanish: words("camarero camarera trabajaré trabajé cuarto cuatro experto inexperto año accidente")
        case .portuguese: words("trabalharei trabalhei pedreiro padeiro trabalhamos trabalhámos experiente "
            + "inexperiente portões")
        }
    }

    private static func words(_ text: String) -> Set<String> { Set(text.split(separator: " ").map(String.init)) }
}

/// A dictionary that has every word but the few it is given.
public struct SampleDictionary: KnownWords {
    private let unknown: @Sendable (CorrectionLanguage) -> Set<String>?

    /// Without the words of `SampleWords.unknown`.
    public init() { unknown = SampleWords.unknown }

    private init(unknown: @escaping @Sendable (CorrectionLanguage) -> Set<String>?) { self.unknown = unknown }

    /// A device without a dictionary for any language.
    public static let missing = SampleDictionary(unknown: { _ in nil })

    @concurrent
    public func known(among words: Set<String>, in language: CorrectionLanguage) async -> Set<String>? {
        guard let unknown = unknown(language) else { return nil }
        return words.filter { !unknown.contains($0.lowercased()) }
    }
}
