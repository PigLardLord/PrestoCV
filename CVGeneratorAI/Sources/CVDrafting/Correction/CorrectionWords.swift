/// What the check of a correction knows about a language's words. Every word is folded: small letters, no accents.
struct CorrectionWords: Sendable {
    /// Articles, prepositions, conjunctions and the pronouns that name no other person: a correction may add, drop or
    /// swap them.
    let small: Set<String>
    /// Negations and limiting words ("only", "a little", "about"): a correction may not add, drop or change them.
    let fixed: Set<String>
    /// Words often written one for the other, each group standing for one word.
    let alike: [Set<String>]
    /// A slip in writing a fixed word, or words run together, and what it stands for.
    let slips: [String: [String]]

    init(small: String, fixed: String, alike: [String] = [], slips: [String: [String]] = [:]) {
        self.small = Set(small.split(separator: " ").map(String.init))
        self.fixed = Set(fixed.split(separator: " ").map(String.init))
        self.alike = alike.map { Set($0.split(separator: " ").map(String.init)) }
        self.slips = slips
    }

    static func of(_ language: CorrectionLanguage) -> CorrectionWords {
        switch language {
        case .english: english
        case .italian: italian
        case .german: german
        case .french: french
        case .spanish: spanish
        case .portuguese: portuguese
        }
    }

    private static let english = CorrectionWords(
        small: "a an the of in on at to for from by with and or but as that which who it i me this these those so",
        fixed: "not no never without nor none only just about around almost nearly some little bit few basic mostly "
            + "sometimes yet still over under less more least most up was were",
        alike: ["am is are", "was were", "have has", "do does", "a an", "to too", "there their theyre", "since for"],
        slips: ["abit": ["a", "bit"], "alot": ["a", "lot"], "upto": ["up", "to"], "somtimes": ["sometimes"],
                "allmost": ["almost"], "dont": ["do", "not"], "doesnt": ["does", "not"], "didnt": ["did", "not"],
                "cant": ["can", "not"],
                "cannot": ["can", "not"], "couldnt": ["could", "not"], "wont": ["will", "not"],
                "wouldnt": ["would", "not"], "isnt": ["is", "not"], "arent": ["are", "not"], "wasnt": ["was", "not"],
                "werent": ["were", "not"],
                "havent": ["have", "not"], "hasnt": ["has", "not"], "hadnt": ["had", "not"], "teached": ["taught"],
                "drived": ["drove"], "buyed": ["bought"], "cutted": ["cut"], "writed": ["wrote"], "builded": ["built"],
                "sended": ["sent"], "runned": ["ran"], "selled": ["sold"], "keeped": ["kept"], "leaved": ["left"]])

    private static let italian = CorrectionWords(
        small: "il lo la i gli le l un uno una di a da in con su per tra fra del dello della dei degli delle dell al "
            + "allo alla ai agli alle all dal dallo dalla dai dagli dalle dall nel nello nella nei negli nelle nell "
            + "sul sullo sulla sui sugli sulle sull e ed o ma che chi cui mi ti si ci vi ne io mio mia miei mie questo "
            + "questa questi queste quello quella quelli quelle quel come c",
        fixed: "non no mai senza ne nessuno nessuna niente nulla solo soltanto po poco poca pochi poche quasi circa "
            + "ancora appena base scolastico scolastica meno piu almeno oltre massimo talvolta",
        alike: ["o ho", "a ha", "ai hai", "anno hanno", "e ed", "ce ci", "da dal dalla", "lo lho", "la lha"],
        slips: ["nn": ["non"], "scolastiko": ["scolastico"]])

    private static let german = CorrectionWords(
        small: "der die das den dem des ein eine einen einem einer eines und oder aber in im an am auf aus bei beim "
            + "mit von vom zu zum zur fur als wie dass so es ich mir mich mein meine meinen meinem meiner meines sich "
            + "da um uber ins ans",
        fixed: "nicht kein keine keinen keinem keiner keines nie niemals ohne nur etwas wenig wenige bisschen kaum "
            + "fast ungefahr etwa ca circa noch erst manchmal grundkenntnisse schulniveau teilweise mindestens "
            + "hochstens mehr weniger unter war waren",
        alike: ["das dass", "seid seit", "den denn", "hab habe", "war waren"],
        slips: ["nich": ["nicht"], "nciht": ["nicht"], "bischen": ["bisschen"], "bißchen": ["bisschen"],
                "ungefar": ["ungefahr"], "ungefaehr": ["ungefahr"], "grundkentnisse": ["grundkenntnisse"],
                "grundkentnissen": ["grundkenntnissen"], "fuer": ["fur"], "schulnivo": ["schulniveau"]])

    private static let french = CorrectionWords(
        small: "le la les l un une des de du d a au aux en dans sur sous chez par pour avec et ou mais que qui qu dont "
            + "ou je j me m se s y ce cet cette ces c mon ma mes comme ne n si",
        fixed: "pas jamais sans aucun aucune rien ni non seulement juste peu presque environ encore base bases "
            + "scolaire parfois moins plus quelques uniquement surtout jusqu jusque",
        alike: ["a as", "et est", "est sont", "son sont", "on ont", "ce se", "ces ses", "sa ca", "base bases"],
        slips: ["jai": ["j", "ai"], "nai": ["n", "ai"], "cest": ["c", "est"], "jamai": ["jamais"], "quil": ["qu", "il"],
                "ya": ["y", "a"], "jetais": ["j", "etais"], "seulment": ["seulement"], "seulemen": ["seulement"]])

    private static let spanish = CorrectionWords(
        small: "el la los las lo un una unos unas de del a al en con por para y e o u pero que quien como mi mis me se "
            + "te le les este esta estos estas ese esa eso yo desde",
        fixed: "no nunca jamas sin ni ningun ninguna ninguno nada solo solamente poco poca pocos pocas casi unos unas "
            + "todavia aun basico basica basicos basicas apenas menos mas aproximadamente alrededor veces hasta "
            + "era fue",
        alike: ["e he", "a ha", "as has", "ay hay ahi", "hace ace", "e y", "es son"],
        slips: ["todabia": ["todavia"], "aveces": ["a", "veces"], "nunka": ["nunca"], "basco": ["basico"]])

    private static let portuguese = CorrectionWords(
        small: "o a os as um uma uns umas de do da dos das em no na nos nas num numa a ao aos por pelo pela pelos "
            + "pelas para com e ou mas que quem como me se lhe eu meu minha meus minhas este esta estes estas esse "
            + "essa isso",
        fixed: "nao nunca jamais sem nem nenhum nenhuma nada so apenas somente pouco pouca poucos poucas quase cerca "
            + "ainda basico basica basicos basicas menos mais ate vezes uns umas era foi",
        alike: ["a ha", "esta estao"],
        slips: ["naum": ["nao"], "n": ["nao"], "asvezes": ["as", "vezes"]])
}
