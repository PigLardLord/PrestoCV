/// The name of an organisation, by its shape alone, on a line that holds only the issuer of the certification above it
/// and a year: "Northgate Training Centre, 2023" (#789). No lead word says the line is an issuer
/// (`CertificationIssuerLead`), and a word of an organisation or a school is no evidence either: a course's name holds
/// such words too ("ITIL Foundation", "Summer School", "Leadership Academy", "Universidad de verano"). Only the shapes
/// no course's name holds count, so that joining the line to the certification above never joins two certifications:
/// - a legal form ends the name: "Northgate Ltd", "Brenner GmbH", "Formazione Rossi S.r.l.";
/// - the name is a training centre's: "Northgate Training Centre", "Bildungszentrum Nord", "Centro di formazione
///   Aurora";
/// - the name is a university's or a college's: "Riverside College", "University of Lakewood", "Hochschule für
///   Gesundheit", "Universidad de Alameda".
///
/// The other words of the name, one to four, are none of the function words of the six languages ("Buchhaltung für die
/// GmbH", "Running a Training Centre", "Preparing for College" name a course) and no season ("Summer University",
/// "Université d'été" name a course too). Any other line stays a certification of its own (split rather than merge).
enum CertificationIssuerName {

    /// Whether the piece is, by its shape, an organisation's name and no course's.
    static func isOrganisation(_ piece: Piece) -> Bool {
        endsWithLegalForm(piece.text) || namesATrainingCentre(piece.words.map(\.folded))
            || namesAUniversity(piece.words.map(\.folded))
    }

    // MARK: The shapes

    /// The most words of a name besides its legal form, its training centre's or its university's words.
    private static let mostOtherWords = 4

    /// A name that ends with a legal form, the form written as one token, with or without its last dot: "Brenner GmbH",
    /// "Aurora S.p.A.", "Harlow Safety Inc".
    private static func endsWithLegalForm(_ text: String) -> Bool {
        guard let token = text.split(separator: " ").last else { return false }
        let form = token.folded
        guard legalForms.contains(form.hasSuffix(".") ? String(form.dropLast()) : form) else { return false }
        return isAName(text.dropLast(token.count).words.map(\.folded))
    }

    /// A name that is a training centre's: its words open with the centre ("Centro di formazione Aurora") or end with
    /// it ("Northgate Training Centre"), or a German compound for one opens or ends it ("Bildungszentrum Nord").
    private static func namesATrainingCentre(_ words: [String]) -> Bool {
        for centre in trainingCentres {
            if words.starts(with: centre), isAName(Array(words.dropFirst(centre.count))) { return true }
            if words.reversed().starts(with: centre.reversed()), isAName(Array(words.dropLast(centre.count))) {
                return true
            }
        }
        return false
    }

    /// A name that is a university's or a college's: "Riverside College", "Lakewood University", "University of
    /// Lakewood"; in German the school's word anywhere, with "für", "der" or "des" after it ("Technische Hochschule
    /// Nordstadt", "Hochschule für Gesundheit"); in the other languages the school's word first, then "di", "de", "du",
    /// "da", "do" or "d'" ("Università di Lindenau", "Université d'Avignon").
    private static func namesAUniversity(_ words: [String]) -> Bool {
        guard let first = words.first, let last = words.last else { return false }
        if englishSchools.contains(last), isAName(Array(words.dropLast())) { return true }
        if words.starts(with: ["university", "of"]), isAName(Array(words.dropFirst(2))) { return true }
        if let at = words.firstIndex(where: germanSchools.contains) {
            let after = words[(at + 1)...]
            let linked = after.first.map(germanLinks.contains) == true
            if isAName(Array(words[..<at] + (linked ? after.dropFirst() : after))) { return true }
        }
        return romanceSchools.contains(first) && isANameAfterALink(Array(words.dropFirst()))
    }

    /// Whether the words are a link, then a name: "di Lindenau", "d'Avignon".
    private static func isANameAfterALink(_ words: [String]) -> Bool {
        guard let link = words.first else { return false }
        if romanceLinks.contains(link) { return isAName(Array(words.dropFirst())) }
        guard let elided = elision(of: link), romanceLinks.contains(elided.function) else { return false }
        return isAName([elided.word] + words.dropFirst())
    }

    /// Whether the words left beside the shape's own words name an organisation: one to four words, none a function
    /// word of the six languages and none a season.
    private static func isAName(_ words: [String]) -> Bool {
        (1...mostOtherWords).contains(words.count) && !words.contains { isFunctionWord($0) || seasons.contains($0) }
    }

    private static func isFunctionWord(_ word: String) -> Bool {
        if functionWords.contains(word) { return true }
        guard let elided = elision(of: word) else { return false }
        return functionWords.contains(elided.function)
    }

    /// A word that an elided function word opens, "d'été", "dell'arte": the function word and the word after it.
    private static func elision(of word: String) -> (function: String, word: String)? {
        guard let apostrophe = word.firstIndex(of: "'") else { return nil }
        return (String(word[..<apostrophe]), String(word[word.index(after: apostrophe)...]))
    }

    // MARK: The words, folded

    /// The legal forms that end a firm's name and no course's, folded and without their last dot: not "AG" (a
    /// school's club in German), "SA", "SL", "SAS" or "SpA" without their dots, "PLC" or "Group", which name a course's
    /// subject as well.
    private static let legalForms: Set<String> = [
        "ltd", "limited", "inc", "llc", "llp",
        "gmbh", "ggmbh", "kg", "ohg", "kgaa", "e.v",
        "srl", "srls", "s.r.l", "s.r.l.s", "s.p.a", "s.n.c", "s.a.s",
        "sarl", "s.a.r.l", "sasu",
        "s.l", "s.l.u", "s.a",
        "lda", "ltda",
    ]

    private static let trainingCentres: [[String]] = [
        ["training", "centre"], ["training", "center"],
        ["bildungszentrum"], ["schulungszentrum"], ["ausbildungszentrum"], ["weiterbildungszentrum"],
        ["trainingszentrum"],
        ["centro", "di", "formazione"], ["centro", "formazione"], ["ente", "di", "formazione"],
        ["centro", "de", "formacion"], ["centre", "de", "formation"], ["centro", "de", "formacao"],
    ]

    private static let englishSchools: Set<String> = ["university", "college"]
    private static let germanSchools: Set<String> = ["universitat", "hochschule", "fachhochschule"]
    private static let germanLinks: Set<String> = ["fur", "der", "des"]
    private static let romanceSchools: Set<String> = [
        "universita", "universidad", "universite", "universidade", "politecnico",
    ]
    private static let romanceLinks: Set<String> = ["di", "de", "du", "da", "do", "d"]

    /// The articles, prepositions, conjunctions and possessives of the six languages: a closed class, folded.
    private static let functionWords: Set<String> = Set([
        "a", "an", "the", "of", "for", "to", "in", "on", "at", "by", "with", "from", "and", "or", "your", "my", "our",
        "own",
        "der", "die", "das", "den", "dem", "des", "ein", "eine", "einer", "einem", "einen", "eines", "für", "von",
        "vom", "zu", "zur", "zum", "mit", "im", "am", "auf", "aus", "bei", "und", "oder", "ihre", "ihrer", "seine",
        "meine", "eigene", "eigenen",
        "il", "lo", "la", "i", "gli", "le", "un", "uno", "una", "di", "del", "dello", "della", "dei", "degli", "delle",
        "da", "dal", "dalla", "per", "nel", "nella", "con", "su", "al", "alla", "e", "ed", "o", "tua", "tuo", "propria",
        "proprio", "dell", "dall", "nell", "sull", "all",
        "el", "los", "las", "de", "para", "por", "en", "y", "u", "sus", "tu", "propia", "propio",
        "les", "l", "une", "du", "d", "pour", "par", "dans", "avec", "au", "aux", "et", "ou", "sa", "son", "ses",
        "votre", "propre",
        "os", "as", "um", "uma", "do", "dos", "no", "na", "em", "com", "sua", "seu",
    ].map(\.folded))

    private static let seasons: Set<String> = Set([
        "summer", "winter", "spring", "autumn", "sommer", "fruhling", "herbst", "estate", "estiva", "estivo", "inverno",
        "invernale", "primavera", "autunno", "verano", "invierno", "otono", "ete", "hiver", "printemps", "automne",
        "verao", "outono",
    ].map(\.folded))
}
