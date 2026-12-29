import CVDrafting

/// What the system's spelling checker answered on a Mac about the words of the tests, so that Linux can test the check
/// of a correction. The adapter's own tests ask the real checker again.
public enum SampleWords {
    /// Words the dictionary of the language does not have, in small letters or with a capital, each with the first
    /// spelling it offers for the word in small letters.
    public static func unknown(_ language: CorrectionLanguage) -> [String: Set<String>] {
        switch language {
        case .english: table("experiance>experience medecine>medicine licenced>licensed maneger>manager "
            + "sparging>sparring itlay>Italy swiftui>swift anormal>normal "
            + "atleast>at_least")
        case .italian: table("pasticeria>pasticceria ciocolatini>cioccolatini bonaldi>Ronaldi bonardi>bonari "
            + "muletto>muleta dicianove>diciannove unaltra>un'altra lanno>panno aprendiste>apprendiste "
            + "colega>collega saldatre>saldatore fornao>fornai bufficio>ufficio ceria>cera carre>carré four>fuor "
            + "piu>più contabilita>contabilità unofficcina> un'officcina>un'officina")
        case .german: table("bestelungen>Bestellungen gearbeited>gearbeitet fur>für bonaldi> gerustet>gerüstet "
            + "gewartt>gewarnt gekochtt>gekochte grun>grün")
        case .french: table("collegue>collègue rieder>rider rieger>raierai ripeur>ripper controle>contrôle "
            + "jhabite>habite")
        case .spanish: table("acidente>accidente tambien>también rieder>riere rieger>riere estube>estibe "
            + "responsavle>responsable peon>peón trabajava>trabajaba camion>camión camions>caminos basico>básico "
            + "habrir>abrir")
        case .portuguese: table("portoes>portões rieder>reide rieger>reger empilhador>empilhado nao>não "
            + "empilhadora>empilhadeira estucador>esticador ospital>hospital")
        }
    }

    /// Words the dictionary has with a capital alone: names and, in German, nouns.
    public static func names(_ language: CorrectionLanguage) -> Set<String> {
        switch language {
        case .english: words("italy austria australia")
        case .italian: words("conad conan mario carrefour")
        case .german: words("bestellungen rieder rieger monteur monteure")
        case .french: words("equipe")
        case .spanish: words("dias carpinteria")
        case .portuguese: []
        }
    }

    /// Words the language has, which a correction may not put in place of one another.
    public static func known(_ language: CorrectionLanguage) -> Set<String> {
        switch language {
        case .english: words("licensed unlicensed paid unpaid junior senior waiter writer drive drove cook cooked "
            + "experience medicine manger sparing resigned without")
        case .italian: words("esperto inesperto tornitore fornitore lavorato lavoro cassiere corriere operaio operaia "
            + "pasticceria piccole saldare forno lotto l'otto l'anno un'altra faro farò")
        case .german: words("erfahren unerfahren fuhren führen konnte könnte bezahlt unbezahlt fahren gearbeitet "
            + "mochte möchte gerostet gewarnt")
        case .french: words("vendeuse vendeur deuxième douzième travaille travaillé enfant enfants prend prends payé "
            + "impayé collègue aide aidé boucher bouché pêcheur pécheur taches tâches lune rieur contrôlé cote côtés")
        case .spanish: words("camarero camarera trabajaré trabajé cuarto cuatro experto inexperto año accidente "
            + "publico público secretaria secretaría ingles inglés trabaje mas más pelón estibe")
        case .portuguese: words("trabalharei trabalhei pedreiro padeiro trabalhamos trabalhámos experiente "
            + "inexperiente portões pais país fabrica fábrica maquinas máquinas educador gerentes")
        }
    }

    private static func words(_ text: String) -> Set<String> { Set(text.split(separator: " ").map(String.init)) }

    private static func table(_ text: String) -> [String: Set<String>] {
        var table: [String: Set<String>] = [:]
        for word in text.split(separator: " ") {
            let parts = word.split(separator: ">").map(String.init)
            table[parts[0]] = Set(parts.dropFirst().map { String($0.map { $0 == "_" ? " " : $0 }) })
        }
        return table
    }
}

/// A dictionary that has every word but those of `SampleWords.unknown`, and those of `SampleWords.names` with a
/// capital alone.
public struct SampleDictionary: KnownWords {
    private let isMissing: Bool

    public init() { isMissing = false }

    private init(isMissing: Bool) { self.isMissing = isMissing }

    /// A device without a dictionary for any language.
    public static let missing = SampleDictionary(isMissing: true)

    @concurrent
    public func known(among words: Set<String>, in language: CorrectionLanguage) async -> Set<String>? {
        guard !isMissing else { return nil }
        let unknown = SampleWords.unknown(language)
        let names = SampleWords.names(language)
        return words.filter { unknown[$0.lowercased()] == nil && !names.contains($0) }
    }

    @concurrent
    public func guesses(for word: String, in language: CorrectionLanguage) async -> Set<String> {
        isMissing ? [] : SampleWords.unknown(language)[word] ?? []
    }
}
