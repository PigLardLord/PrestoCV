import CVDrafting

/// What the system's spelling checker answered once, on a Mac, about the words of the tests, so that Linux can test the
/// check of a correction. The adapter's own tests ask the real checker again which words it has. The order of its
/// spellings is of that one time: another system, or the same one a minute later, puts others first.
public enum SampleWords {
    /// Words the dictionary of the language does not have, in small letters or with a capital, each with the
    /// spellings it offers for the word in small letters, four at most, in its order.
    public static func unknown(_ language: CorrectionLanguage) -> [String: [String]] {
        switch language {
        case .english: table("anormal>normal>a_normal>abnormal>a-normal atleast>at_least>atlas>at-least "
            + "experiance>experience itlay>Italy>inlay>it_lay>it-lay "
            + "licenced>licensed>licences>licence>licence's maneger>manager>manger>Managua>mangier "
            + "medecine>medicine sparging>sparring>sparking>sparing swiftui>swift")
        case .italian: table("aprendiste>apprendiste bonaldi>Ronaldi bonardi>bonari "
            + "bufficio>ufficio>d'ufficio>l'ufficio carre>carré>carde>carte>carri ceria>cera>cerea>cerca>cernia "
            + "ciocolatini>cioccolatini colega>collega>collage>colera>colga contabilita>contabilità>contabiàita "
            + "dicianove>diciannove fornao>fornai>forano>fornaio>forno four>fuor>tour>hour>your "
            + "lanno>panno>lanio>lanzo>lagno muletto>muleta>mulete>muretto pasticeria>pasticceria>pasticcerai "
            + "piu>più>pii>pia>pie saldatre>saldatore>saldature>saldate>saldare un'officcina>un'officina "
            + "unaltra>un'altra>un'alta>un'ultra>un'altura unofficcina>")
        case .german: table("bestelungen>Bestellungen bonaldi> fur>für>Für>nur>for gearbeited>gearbeitet "
            + "gekochtt>gekochte>gekocht gerustet>gerüstet>gepustet>gerostet>gerastet "
            + "gewartt>gewarnt>gewartet>gewahrt>gewarpt grun>grün>Grün>grub>Brun")
        case .french: table("collegue>collègue>collège>collègues "
            + "controle>contrôle>contrôlé>contrôlée>contrôles jhabite>habite>j'habite>habité>m'habite "
            + "rieder>rider>riderez>lieder rieger>raierai>piéger>siéger ripeur>ripper>riper>rimeur>riveur")
        case .spanish: table("acidente>accidente>accidenté basico>básico>basic>basic_o>básica "
            + "camion>camión>camino>camón>caminó camions>caminos>camiones estube>estibe>estuve>entube>entubé "
            + "habrir>abrir>habría peon>peón>peno>peor>peos responsavle>responsable>responsadle "
            + "rieder>riere>rider rieger>riere tambien>también>cambien "
            + "trabajava>trabajaba>trabajada>trabajara>trabajará")
        case .portuguese: table("empilhador>empilhado>empilhados "
            + "empilhadora>empilhadeira>empilhada>empilhara>empilhado estucador>esticador>estucado>estucados "
            + "nao>não>ano>noa>nas ospital>hospital portoes>portões>pontoes>portes>portos rieder>reide>reides "
            + "rieger>reger")
        }
    }

    /// Clear misspellings of `unknown`, each with the right word, which any checker of the language offers.
    public static func clear(_ language: CorrectionLanguage) -> [String: String] {
        let words = switch language {
        case .english: "experiance medecine maneger"
        case .italian: "pasticeria ciocolatini dicianove colega saldatre contabilita"
        case .german: "bestelungen gearbeited grun"
        case .french: "collegue controle"
        case .spanish: "acidente tambien responsavle camion"
        case .portuguese: "nao ospital portoes"
        }
        return unknown(language).filter { Self.words(words).contains($0.key) }.compactMapValues(\.first)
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

    private static func table(_ text: String) -> [String: [String]] {
        var table: [String: [String]] = [:]
        for word in text.split(separator: " ") {
            let parts = word.split(separator: ">").map(String.init)
            table[parts[0]] = parts.dropFirst().map { String($0.map { $0 == "_" ? " " : $0 }) }
        }
        return table
    }
}

/// A dictionary that has every word but those of `SampleWords.unknown`, and those of `SampleWords.names` with a
/// capital alone.
public struct SampleDictionary: KnownWords {
    private let isMissing: Bool
    /// What it offers for a word, in place of the sample's lists.
    private let change: @Sendable ([[String]]) -> [[String]]

    public init() { self.init(isMissing: false) }

    /// A dictionary that offers these spellings for every word, in one list for each variety of the language.
    public init(offering lists: [[String]]) { self.init(isMissing: false) { _ in lists } }

    /// A dictionary that puts this spelling before the others it offers, as the system's may on another day.
    public init(offeringFirst spelling: String) {
        self.init(isMissing: false) { $0.map { [spelling] + $0.filter { $0 != spelling } } }
    }

    private init(isMissing: Bool, change: @escaping @Sendable ([[String]]) -> [[String]]) {
        self.isMissing = isMissing
        self.change = change
    }

    private init(isMissing: Bool) { self.init(isMissing: isMissing) { $0 } }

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
    public func guesses(for word: String, in language: CorrectionLanguage) async -> [[String]] {
        isMissing ? [] : change(SampleWords.unknown(language)[word].map { [$0] } ?? [])
    }
}
