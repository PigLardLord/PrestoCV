/// Whether the person checks the only part after a certification's name that names no organisation or school the
/// vocabulary knows (#790). Such words may be the issuer, "Food Safety – Red Cross", or words of the certification, its
/// validity, level or scope, "First Aid at Work – valid until 2027", and no list of such words is ever whole. A check
/// on every such part fell mostly on issuers that read right (Microsoft, Scrum Alliance, a TÜV), and a review list that
/// is mostly wrong is ignored. So a body that certifies people, known by its name, leaves no doubt; a kind of such
/// body (a Bildungszentrum, a Regione, a Junta) leaves none unless its words read as no issuer's; any other part is in
/// doubt. A body missing from the lists costs a needless check, never a wrong value: the words stay the issuer.
enum CertificationIssuerDoubt {

    /// Whether the words after the name are to be checked as its issuer.
    static func isInDoubt(_ words: Piece) -> Bool {
        let text = words.text
        guard !namesAKnownBody(text) else { return false }
        return !namesAKindOfBody(text) || readsAsNoIssuer(text)
    }

    /// The most words besides a body's own that the words may hold and still name that body: a country, a place or a
    /// branch, "Deutsches Rotes Kreuz", "Regione Emilia-Romagna", "IHK München und Oberbayern". More are other text
    /// that ran into the issuer, as the next line of a PDF can ("Deutsches Rotes Kreuz Hygieneschulung nach IfSG").
    static let mostOtherWords = 3

    // MARK: Bodies

    /// Bodies that certify people, known by their name, as they are usually written; compared word by word, folded.
    private static let knownBodies: [[String]] = [
        // computing and project work
        "Microsoft", "Amazon Web Services", "AWS", "Amazon", "Google", "Cisco", "CompTIA", "Oracle", "Red Hat",
        "Salesforce", "IBM", "SAP", "VMware", "Adobe", "Apple", "Meta", "HubSpot", "Atlassian", "HashiCorp", "CNCF",
        "Linux Foundation", "Databricks", "Snowflake", "Tableau", "Huawei", "Fortinet", "Palo Alto Networks", "Juniper",
        "ISC2", "ISC", "ISACA", "EC-Council", "Offensive Security", "GIAC", "SANS", "Scrum Alliance", "Scrum.org",
        "PMI", "Project Management Institute", "IPMA", "AXELOS", "PeopleCert", "ISTQB", "IIBA", "APMG", "Coursera",
        "edX", "Udemy", "Udacity", "LinkedIn", "DataCamp", "freeCodeCamp", "Kaggle", "Opquast", "Projet Voltaire",
        // finance and people
        "CFA Institute", "ACCA", "CIMA", "CIPD", "AAT", "ICAEW",
        // trades, safety and health
        "City & Guilds", "NEBOSH", "IOSH", "CITB", "CSCS", "NPORS", "IPAF", "PASMA", "CPCS", "RTITB", "Highfield",
        "CIEH", "RSPH", "St John Ambulance", "Pearson", "NCFE", "SQA", "TÜV", "DEKRA", "IHK", "HWK", "Handwerkskammer",
        "DGUV", "Berufsgenossenschaft", "DRK", "Johanniter", "Malteser", "Arbeiter-Samariter-Bund", "DLRG", "VDE",
        "VDI", "Bundesagentur für Arbeit", "AICA", "INAIL", "AFPA", "AFNOR", "CNAM", "APAVE", "Bureau Veritas", "SGS",
        "INRS", "France Travail", "Pôle emploi", "SEPE", "FUNDAE", "AENOR", "IEFP", "ANQEP",
        "American Heart Association", "European Resuscitation Council", "Italian Resuscitation Council",
        "Board of Certification for Emergency Nursing", "BCEN",
        "Red Cross", "Rotes Kreuz", "Croce Rossa", "Croix-Rouge", "Cruz Roja", "Cruz Vermelha",
        // languages
        "Cambridge", "British Council", "ETS", "Goethe-Institut", "Instituto Cervantes", "Alliance Française",
        "Institut français", "Instituto Camões", "Dante Alighieri", "telc", "TestDaF", "France Éducation International",
    ].map { $0.words.map(\.folded) }

    /// Kinds of body that certify people, a word each: training centres, regions and their boards, chambers.
    private static let bodyKinds: Set<String> = Set([
        "bildungszentrum", "bildungswerk", "bildungsinstitut", "regione", "region", "región", "região", "junta",
        "board", "council", "alliance", "federation", "federazione", "federación", "fédération", "federação",
        "formação", "formazione", "formación", "formation", "chamber", "kammer", "cámara", "camera", "chambre",
    ].map(\.folded))

    /// Whether the words hold the name of a known body, with at most `mostOtherWords` other words.
    private static func namesAKnownBody(_ text: String) -> Bool {
        let words = text.words.map(\.folded)
        return knownBodies.contains { body in
            words.count >= body.count && words.count - body.count <= mostOtherWords
                && (0...(words.count - body.count)).contains { Array(words[$0..<($0 + body.count)]) == body }
        }
    }

    /// Whether the words hold a kind of body, with at most `mostOtherWords` other words.
    private static func namesAKindOfBody(_ text: String) -> Bool {
        let words = text.words
        return words.count - 1 <= mostOtherWords && words.contains { bodyKinds.contains($0.folded) }
    }

    // MARK: Words that read as no issuer's

    /// Whether the words read as no issuer's name: they open in lower case ("formazione generale"), hold a number
    /// ("Bildungszentrum Kurs 3"), or are a sentence, three words or more ending with a full stop.
    private static func readsAsNoIssuer(_ text: String) -> Bool {
        if text.first(where: \.isLetter)?.isLowercase == true { return true }
        if text.contains(where: \.isNumber) { return true }
        return text.hasSuffix(".") && text.words.count >= 3
    }
}
