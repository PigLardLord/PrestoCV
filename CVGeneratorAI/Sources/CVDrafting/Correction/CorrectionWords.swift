/// What the check of a correction knows about a language's words. Every word is folded: small letters, no accents.
struct CorrectionWords: Sendable {
    /// One word for another, accents kept and apostrophes left out.
    struct Swap: Sendable {
        let from: (exact: String, key: String)
        let to: (exact: String, key: String)
        let places: Set<String>

        init(_ pair: String, after places: Set<String>) {
            let words = pair.split(separator: ">").map(String.init)
            from = (words[0], CorrectionText.folded(words[0]))
            to = (words[1], CorrectionText.folded(words[1]))
            self.places = places
        }

        func allows(_ new: CorrectionText.Piece, for old: CorrectionText.Piece,
                    after previous: CorrectionText.Piece?) -> Bool {
            guard from.exact == old.exact, to.exact == new.exact else { return false }
            return places.isEmpty || places.contains(old.starts ? "^" : previous?.key ?? "")
        }
    }

    /// Articles, prepositions, conjunctions and pronouns: they tell the language of a text.
    let small: Set<String>
    /// Negations and limiting words ("only", "a little", "about"): a correction may not add, drop or change them.
    let fixed: Set<String>
    /// The words a correction may put in place of another word the language has, accents included. A pair is here only
    /// where the person's word cannot be what they meant; so "a" and "ha", "es" and "son", "dem" and "den" are not.
    let swaps: [Swap]
    /// Words a correction may write in one piece where the person wrote two words the language has.
    let joined: Set<String>
    /// A yes or a no in any of the languages, which a comma parts from the rest or not.
    static let answers: Set<String> = ["yes", "si", "ja", "nein", "oui", "sim"]
    /// Words after which a single letter is a grade ("patente e"), in all the languages.
    static let grades: Set<String> = [
        "patente", "patenti", "categoria", "livello", "classe", "gruppo", "serie", "tipo", "epatite", "vitamina",
        "licence", "license", "category", "class", "level", "grade", "group", "type", "hepatitis", "vitamin", "plan",
        "permis", "categorie", "niveau", "groupe", "carnet", "permiso", "nivel", "clase", "grupo", "carta",
        "klasse", "kategorie", "gruppe", "typ", "stufe", "hepatite", "vitamine",
    ]
    /// A slip in writing a fixed word, or words run together, and what it stands for.
    let slips: [String: [String]]

    /// `swaps` holds the pairs, as "from>to", under the words they may follow; "^" stands for the start of a sentence
    /// and no word at all for any place.
    init(small: String, fixed: String, swaps: [String: String], joined: Set<String> = [],
         slips: [String: [String]] = [:]) {
        self.small = Set(small.split(separator: " ").map(String.init))
        self.fixed = Set(fixed.split(separator: " ").map(String.init))
        self.swaps = swaps.flatMap { places, pairs in
            let places = Set(places.split(separator: " ").map(String.init))
            return pairs.split(separator: " ").map { Swap(String($0), after: places) }
        }
        self.joined = joined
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
        fixed: "not no never without nor none only just about around almost nearly some little bit few basic "
            + "mostly except nothing nobody sometimes yet still over under less more least most up was were",
        swaps: ["": "a>an an>a there>their", "i": "is>am are>am were>was has>have does>do",
                "we they you": "is>are was>were has>have does>do", "he she it": "are>is were>was have>has do>does",
                "more less better fewer rather": "then>than"],
        joined: ["without", "sometimes", "today", "weekend"],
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
        fixed: "non no mai senza ne nessun nessuno nessuna niente nulla tranne salvo eccetto solo soltanto po poco "
            + "poca pochi poche quasi circa ancora appena base scolastico scolastica meno piu almeno oltre "
            + "massimo talvolta",
        swaps: ["": "e>ed ed>e a>ad ad>a il>lo lo>il i>gli gli>i un>uno uno>un del>dello dello>del dei>degli degli>dei "
                    + "al>allo allo>al ai>agli agli>ai dal>dallo dallo>dal dai>dagli dagli>dai nel>nello nello>nel "
                    + "nei>negli negli>nei sul>sullo sullo>sul sui>sugli sugli>sui lo>lho ce>cè pò>po cosi>così "
                    + "pero>però gia>già eta>età",
                "^ io non che ci e": "o>ho", "^ mi ci": "anno>hanno", "non che mi ci": "e>è"],
        joined: ["perche"],
        slips: ["nn": ["non"], "scolastiko": ["scolastico"]])

    private static let german = CorrectionWords(
        small: "der die das den dem des ein eine einen einem einer eines und oder aber in im an am auf aus bei beim "
            + "mit von vom zu zum zur fur als wie dass so es ich mir mich mein meine meinen meinem meiner meines sich "
            + "da um uber ins ans",
        fixed: "nicht kein keine keinen keinem keiner keines nie niemals nichts niemand ohne ausser nur etwas "
            + "wenig wenige bisschen kaum fast ungefahr etwa ca circa noch erst manchmal grundkenntnisse "
            + "schulniveau teilweise mindestens hochstens mehr weniger unter war waren",
        swaps: ["": "das>dass dass>das seid>seit hab>habe wahrend>während schweissen>schweißen strasse>straße",
                "wir": "war>waren", "ich": "waren>war"],
        slips: ["kan": ["kann"], "uber": ["über"],
                "nich": ["nicht"], "nciht": ["nicht"], "bischen": ["bisschen"], "bißchen": ["bisschen"],
                "ungefar": ["ungefahr"], "ungefaehr": ["ungefahr"], "grundkentnisse": ["grundkenntnisse"],
                "grundkentnissen": ["grundkenntnissen"], "fuer": ["fur"], "schulnivo": ["schulniveau"]])

    private static let french = CorrectionWords(
        small: "le la les l un une des de du d a au aux en dans sur sous chez par pour avec et ou mais que qui qu dont "
            + "ou je j me m se s y ce cet cette ces c mon ma mes comme ne n si",
        fixed: "pas jamais sans sauf aucun aucune rien ni non seulement juste peu presque environ encore base "
            + "bases scolaire parfois moins plus quelques uniquement surtout jusqu jusque",
        swaps: ["": "j>je je>j d>de de>d l>le le>l l>la la>l m>me me>m n>ne ne>n s>se se>s qu>que que>qu "
                    + "boite>boîte cafe>café etais>étais etait>était etaient>étaient equipe>équipe ecole>école "
                    + "etude>étude etudes>études electricien>électricien epicerie>épicerie apres>après hotel>hôtel",
                "il elle on qui c": "et>est", "ils elles": "son>sont on>ont",
                "il elle on ils elles": "ce>se"],
        slips: ["jai": ["j", "ai"], "nai": ["n", "ai"], "cest": ["c", "est"], "jamai": ["jamais"], "quil": ["qu", "il"],
                "ya": ["y", "a"], "jetais": ["j", "etais"], "seulment": ["seulement"], "seulemen": ["seulement"]])

    private static let spanish = CorrectionWords(
        small: "el la los las lo un una unos unas de del a al en con por para y e o u pero que quien como mi mis me se "
            + "te le les este esta estos estas ese esa eso yo desde",
        fixed: "no nunca jamas sin ni nadie salvo excepto ningun ninguna ninguno nada solo solamente poco poca "
            + "pocos pocas casi unos unas todavia aun basico basica basicos basicas apenas menos mas "
            + "aproximadamente alrededor veces hasta era fue",
        swaps: ["": "e>y y>e ay>hay ace>hace asta>hasta solo>sólo sólo>solo mas>más jamas>jamás ademas>además "
                    + "aprendi>aprendí ingles>inglés frances>francés dias>días ninos>niños tecnico>técnico "
                    + "tenia>tenía practicas>prácticas maquina>máquina maquinas>máquinas",
                "^ yo no nunca y que": "e>he", "he e ha a": "echo>hecho",
                "^ yo": "trabaje>trabajé estudie>estudié lleve>llevé limpie>limpié cuide>cuidé ayude>ayudé "
                    + "prepare>preparé cocine>cociné"],
        joined: ["porque", "tambien"],
        slips: ["todabia": ["todavia"], "aveces": ["a", "veces"], "nunka": ["nunca"]])

    private static let portuguese = CorrectionWords(
        small: "o a os as um uma uns umas de do da dos das em no na nos nas num numa a ao aos por pelo pela pelos "
            + "pelas para com e ou mas que quem como me se lhe eu meu minha meus minhas este esta estes estas esse "
            + "essa isso",
        fixed: "nao nunca jamais sem nem ninguem salvo exceto nenhum nenhuma nada so apenas somente pouco pouca "
            + "poucos poucas quase cerca ainda basico basica basicos basicas menos mais ate vezes uns umas era "
            + "foi",
        swaps: ["": "ha>há ate>até ja>já so>só cafe>café experiencia>experiência maquina>máquina maquinas>máquinas "
                    + "moveis>móveis saude>saúde historia>história tecnico>técnico apos>após frances>francês "
                    + "amanha>amanhã",
                "que nao": "e>é", "uma na numa da": "fabrica>fábrica pratica>prática"],
        joined: ["porque"],
        slips: ["naum": ["nao"], "n": ["nao"], "asvezes": ["as", "vezes"]])
}
