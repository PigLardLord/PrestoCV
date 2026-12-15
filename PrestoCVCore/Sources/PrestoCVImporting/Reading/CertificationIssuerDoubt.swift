/// Whether the person checks the only part after a certification's name that names no organisation or school the
/// vocabulary knows (#790). Such words may be the issuer, "Food Safety – Red Cross", or words of the certification, its
/// validity, level or scope, "First Aid at Work – valid until 2027", and no list of such words is ever whole. A check
/// on every such part fell mostly on issuers that read right (Microsoft, Scrum Alliance, a TÜV), and a review list that
/// is mostly wrong is ignored. So words that are a known body's name (alone, or with a place the lists name) leave no
/// doubt; a kind of such body (a Bildungszentrum, a Regione, a Junta) leaves none unless its words read as no
/// issuer's; any other part is in doubt. A body missing from the lists costs a needless check, never a wrong value:
/// the words stay the issuer.
enum CertificationIssuerDoubt {

    /// Whether the words after the name are to be checked as its issuer.
    static func isInDoubt(_ words: Piece) -> Bool {
        let text = words.text
        guard !isAKnownBody(text) else { return false }
        return !namesAKindOfBody(text) || readsAsNoIssuer(text)
    }

    /// The most words besides a kind of body that the words may hold and still name such a body: a place or a branch,
    /// "Regione Emilia-Romagna", "Centro de Formação Alvorada". More are other text that ran into the issuer, as the
    /// next line of a PDF can ("Regione Emilia-Romagna Installazione impianti fotovoltaici").
    static let mostOtherWords = 3

    // MARK: Bodies

    /// Bodies that certify people, known by their name, as they write it, and the longer names some of them are known
    /// by ("Deutsches Rotes Kreuz", "TÜV Rheinland"); compared word by word, folded.
    private static let knownBodies: [[String]] = [
        // computing and project work
        "Microsoft", "Amazon Web Services", "AWS", "Amazon", "Google", "Cisco", "CompTIA", "Oracle", "Red Hat",
        "Salesforce", "IBM", "SAP", "VMware", "Adobe", "Apple", "Meta", "HubSpot", "Atlassian", "HashiCorp", "CNCF",
        "Linux Foundation", "Databricks", "Snowflake", "Tableau", "Huawei", "Fortinet", "Palo Alto Networks", "Juniper",
        "ISC2", "ISC", "ISACA", "EC-Council", "Offensive Security", "GIAC", "SANS", "Scrum Alliance", "Scrum.org",
        "PMI", "Project Management Institute", "IPMA", "AXELOS", "PeopleCert", "ISTQB", "IIBA", "APMG", "Coursera",
        "edX", "Udemy", "Udacity", "LinkedIn", "LinkedIn Learning", "Microsoft Learn", "Cisco Networking Academy", "DataCamp", "freeCodeCamp", "Kaggle", "Opquast", "Projet Voltaire",
        // finance and people
        "CFA Institute", "ACCA", "CIMA", "CIPD", "AAT", "ICAEW",
        // trades, safety and health
        "City & Guilds", "City and Guilds", "NEBOSH", "IOSH", "CITB", "CSCS", "NPORS", "IPAF", "PASMA", "CPCS", "RTITB", "Highfield",
        "CIEH", "RSPH", "St John Ambulance", "Pearson", "NCFE", "SQA", "TÜV", "Dekra", "IHK", "HWK", "Handwerkskammer",
        "DGUV", "Berufsgenossenschaft", "DRK", "Johanniter", "Malteser", "Arbeiter-Samariter-Bund", "DLRG", "VDE",
        "VDI", "TÜV Rheinland", "TÜV SÜD", "TÜV NORD", "Bundesagentur für Arbeit", "AICA", "Inail", "Afpa", "Afnor", "Cnam", "Apave", "Bureau Veritas", "SGS",
        "INRS", "France Travail", "Pôle emploi", "SEPE", "Fundae", "Aenor", "IEFP", "ANQEP",
        "American Heart Association", "European Resuscitation Council", "Italian Resuscitation Council",
        "Board of Certification for Emergency Nursing", "BCEN",
        "Red Cross", "Rotes Kreuz", "Croce Rossa", "Croix-Rouge", "Cruz Roja", "Cruz Vermelha", "British Red Cross",
        "American Red Cross", "Deutsches Rotes Kreuz", "Österreichisches Rotes Kreuz", "Schweizerisches Rotes Kreuz",
        "Croce Rossa Italiana", "Croix-Rouge française", "Cruz Roja Española", "Cruz Vermelha Portuguesa",
        // languages
        "Cambridge", "Cambridge English", "British Council", "ETS", "Goethe-Institut", "Instituto Cervantes", "Alliance Française",
        "Institut français", "Instituto Camões", "Dante Alighieri", "telc", "TestDaF", "France Éducation International",
    ].map { $0.words.map(\.folded) }

    /// Kinds of body that certify people, a word each: training centres, regions and their boards, chambers.
    private static let bodyKinds: Set<String> = Set([
        "bildungszentrum", "bildungswerk", "bildungsinstitut", "regione", "region", "región", "região", "junta",
        "board", "council", "alliance", "federation", "federazione", "federación", "fédération", "federação",
        "formação", "formazione", "formación", "formation", "chamber", "kammer", "cámara", "camera", "chambre",
    ].map(\.folded))

    /// Whether the words are a known body's name, in any casing: the name alone ("SANS", "red cross"), or with a known
    /// place, every other word part of a place the lists name ("Red Cross London", "IHK München"). Any other word is
    /// in doubt: "sans expiration", "Tableau de bord" and "ORACLE OF SAFETY" are words of the certification as well as
    /// they may be a body; so is a mode of work or a postal code, which stands beside any words ("oracle basics
    /// remote", #796). (Words with a legal form are an organisation, read before.)
    private static func isAKnownBody(_ text: String) -> Bool {
        let words = text.words.map(\.folded)
        return knownBodies.contains { body in
            guard words.count >= body.count else { return false }
            return (0...(words.count - body.count)).contains { start in
                guard words[start..<(start + body.count)].elementsEqual(body) else { return false }
                let others = words[..<start] + words[(start + body.count)...]
                return others.isEmpty || Places.isPlaceNameOnly(others.joined(separator: " "))
            }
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
