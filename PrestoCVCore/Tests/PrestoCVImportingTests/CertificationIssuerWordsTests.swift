import Foundation
import Testing
import PrestoCVDomain
@testable import PrestoCVImporting

/// A certification's line that goes on after a dash or a comma with words that name no organisation or school the
/// vocabulary knows (#790): "First Aid at Work – valid until 2027", "Forklift operator, counterbalance trucks",
/// "Safety course – high risk". Such words may be the issuer, "Food Safety – Red Cross", or tell the certification's
/// validity, level or scope, and nothing tells which: they stay the issuer, as before, and the person checks the
/// certification, unless they are the name of a body that certifies people (alone or with a place, in any casing), or a
/// kind of such body with words that read as a name. An organisation or a school the vocabulary knows stays the issuer,
/// unchecked. Every value here is invented but the names of well-known bodies.
@Suite("Words after a certification's name that name no organisation")
struct CertificationIssuerWordsTests {

    private func read(_ lines: [String]) -> Findings {
        let (document, sections) = pasted((["Certifications"] + lines).joined(separator: "\n"))
        var findings = Findings(document: document)
        for section in sections where section.kind == .certifications {
            CertificationReader.read(section, into: &findings)
        }
        return findings
    }

    private func imported(_ text: String) throws -> ImportResult {
        try ImportCV(pdfReader: ScriptedPDFReader(), limits: .standard).importText(text)
    }

    /// The certifications the review list asks the person to check.
    private func checked(_ result: ImportResult) -> [ReviewItem] {
        result.reviewList.filter { item in
            if case .certification = item.field { return true }
            return false
        }
    }

    private static let separators = [" – ", " - ", ", ", " | "]

    private static func cased(_ text: String, _ casing: String) -> String {
        switch casing {
        case "upper": text.uppercased()
        case "lower": text.lowercased()
        case "sentence": text.prefix(1).uppercased() + text.dropFirst()
        case "title": text.split(separator: " ", omittingEmptySubsequences: false)
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
        default: text
        }
    }

    // MARK: The issue's example

    @Test("The issue's example: the words after the dash or the comma stay the issuer, and all three are checked")
    func issueExample() throws {
        let text = "Lena Marsh\nlena@example.org\n\nCertifications\nFirst Aid at Work – valid until 2027\n"
            + "Forklift operator, counterbalance trucks\nSafety course – high risk\n"
        let result = try imported(text)
        let certifications = result.cv.certifications
        #expect(certifications.map(\.name.value) == ["First Aid at Work", "Forklift operator", "Safety course"])
        #expect(certifications.map { $0.issuer?.value } == ["valid until", "counterbalance trucks", "high risk"])
        #expect(certifications.map { $0.year?.value } == [2027, nil, nil])
        #expect(checked(result).map(\.reason) == [.issuerUnsure, .issuerUnsure, .issuerUnsure])
        #expect(checked(result).map(\.text) == [
            "First Aid at Work — valid until", "Forklift operator — counterbalance trucks", "Safety course — high risk",
        ])
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    // MARK: Words that name no organisation: the issuer, checked

    /// Validity, level, scope, machine-type, place and language-level words after the name, in the six languages.
    private static let tails: [(name: String, words: String)] = [
        ("First Aid at Work", "valid until"), ("Forklift licence", "counterbalance and reach trucks"),
        ("Food Hygiene", "Level 2"), ("IELTS Academic", "C1"), ("Fire Safety", "refresher"),
        ("Erste Hilfe am Arbeitsplatz", "gültig bis"), ("Staplerschein", "nur innerbetrieblich"),
        ("Corso sicurezza sul lavoro", "rischio alto"), ("Patentino carrellista", "carrelli frontali"),
        ("Sauveteur secouriste du travail", "recyclage"), ("CACES R489", "chariots frontaux"),
        ("Primeros auxilios", "nivel básico"), ("Prevención de riesgos laborales", "Madrid"),
        ("Primeiros socorros", "expira em"), ("Operador de empilhadora", "empilhadores frontais"),
    ]

    @Test("Words after the name that name no organisation stay the issuer, and the person checks it",
          arguments: tails, ["as", "upper", "title"])
    func tailIsTheIssuerChecked(tail: (name: String, words: String), casing: String) {
        for separator in Self.separators {
            let name = Self.cased(tail.name, casing)
            let words = Self.cased(tail.words, casing)
            let found = read(["\(name)\(separator)\(words)"])
            #expect(found.cv.certifications.map(\.name.value) == [name], "\(separator)")
            #expect(found.cv.certifications.map { $0.issuer?.value } == [words], "\(separator)")
            #expect(found.cv.certifications.map(\.check) == [.issuerUnsure], "\(name)\(separator)\(words)")
            #expect(found.unplaced.isEmpty, "\(found.unplaced.map(\.text))")
        }
    }

    /// Issuers no list names, in the six languages: training centres, firms with no legal form, and people.
    private static let unknownIssuers = [
        "Northgate Training Centre", "Brightwell Safety", "Lindenau Sicherheitstechnik", "Sicurezza Aurora",
        "Prévention Belvédère", "Seguridad Alameda", "Alvorada Segurança", "Dr. James Carter", "Dott. Marco Bellini",
        "Claire Dubois",
    ]

    @Test("An issuer no list names stays the issuer with its year, and the person checks it",
          arguments: unknownIssuers, ["as", "upper", "title"])
    func unknownIssuer(issuer: String, casing: String) {
        for separator in Self.separators {
            let name = Self.cased("Food Safety", casing)
            let named = Self.cased(issuer, casing)
            let found = read(["\(name)\(separator)\(named) (2021)"])
            #expect(found.cv.certifications.map(\.name.value) == [name], "\(separator)")
            #expect(found.cv.certifications.map { $0.issuer?.value } == [named], "\(separator)")
            #expect(found.cv.certifications.map { $0.year?.value } == [2021], "\(separator)")
            #expect(found.cv.certifications.map(\.check) == [.issuerUnsure], "\(name)\(separator)\(named)")
            #expect(found.unplaced.isEmpty, "\(found.unplaced.map(\.text))")
        }
    }

    // MARK: A body that certifies people: the issuer, unchecked

    /// Bodies known by their name, or by a longer name some are known by, alone or with a known place.
    private static let bodies = [
        "Red Cross", "Deutsches Rotes Kreuz", "Croce Rossa Italiana", "Croix-Rouge française", "Cruz Roja Española",
        "Cruz Vermelha Portuguesa", "Microsoft", "Scrum Alliance", "Coursera", "edX", "telc", "TÜV Rheinland",
        "TUV Rheinland", "City & Guilds", "City and Guilds", "IHK München", "Red Cross London", "London Red Cross",
        "Board of Certification for Emergency Nursing", "Apave", "Inail", "DEKRA", "SANS", "SANS London", "CIMA",
        "Pole emploi", "Cisco Networking Academy", "Cambridge English", "Croce Rossa Milano", "Croix-Rouge Paris",
        "Cruz Roja Madrid España", "Cruz Vermelha Lisboa", "DRK Berlin", "Red Cross London United Kingdom",
    ]

    @Test("A known body's name, alone or with a place, stays the issuer with its year, unchecked, in any casing",
          arguments: bodies, ["as", "lower", "upper", "title"])
    func body(issuer: String, casing: String) {
        for separator in Self.separators {
            let name = Self.cased("Food Safety", casing)
            let named = Self.cased(issuer, casing)
            let found = read(["\(name)\(separator)\(named) (2021)"])
            #expect(found.cv.certifications.map(\.name.value) == [name], "\(separator)")
            #expect(found.cv.certifications.map { $0.issuer?.value } == [named], "\(separator)")
            #expect(found.cv.certifications.map { $0.year?.value } == [2021], "\(separator)")
            #expect(found.cv.certifications.map(\.check) == [nil], "\(name)\(separator)\(named)")
        }
    }

    /// Kinds of body with a place or a branch: words that read as a name.
    private static let kinds = [
        "Bildungszentrum Nord", "Centro de Formação Alvorada", "Regione Emilia-Romagna", "Junta de Alameda",
    ]

    @Test("A kind of body whose words read as a name stays the issuer with its year, unchecked",
          arguments: kinds, ["as", "upper", "title"])
    func kind(issuer: String, casing: String) {
        body(issuer: issuer, casing: casing)
    }

    // MARK: A body's name with other words: checked

    @Test("Review of #790: a body's name with other words stays the issuer, and the person checks it", arguments: [
        ("Certifications\nPremiers secours – sans expiration", "Premiers secours", "sans expiration"),
        ("Certifications\nPremiers secours – SANS EXPIRATION", "Premiers secours", "SANS EXPIRATION"),
        ("CERTIFICATIONS\nPREMIERS SECOURS – SANS EXPIRATION", "PREMIERS SECOURS", "SANS EXPIRATION"),
        ("Certifications\nBureautique – Tableau de bord", "Bureautique", "Tableau de bord"),
        ("Certifications\nBureautique – Tableau De Bord", "Bureautique", "Tableau De Bord"),
    ])
    func reviewInputs(text: String, name: String, words: String) throws {
        let result = try imported(text)
        let certifications = result.cv.certifications
        #expect(certifications.map(\.name.value) == [name])
        #expect(certifications.map { $0.issuer?.value } == [words])
        #expect(certifications.map { $0.year?.value } == [nil])
        #expect(checked(result).map(\.reason) == [.issuerUnsure], "\(text)")
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    /// A body's name among validity, level, scope and description words, or with words that are no place.
    private static let namesWithOtherWords: [(name: String, words: String)] = [
        ("Premiers secours", "sans expiration"), ("Cloud Fundamentals", "oracle basics"), ("First Aid", "oracle of safety"),
        ("Safety course", "cambridge level"), ("Project Management", "pmi hours"), ("Bureautique", "tableau de bord"),
        ("First Aid at Work", "red cross renewal due"), ("Erste Hilfe am Arbeitsplatz", "ihk ohne ablauf"),
        ("Informatica di base", "base sap"), ("Primeros auxilios", "meta anual"),
        ("Informática básica", "curso básico google"), ("Erste Hilfe", "deutsches rotes kreuz kreisverband nord"),
    ]

    @Test("A body's name with other words stays the issuer, and the person checks it, in any casing",
          arguments: namesWithOtherWords, ["as", "sentence", "title", "upper"])
    func bodyWithOtherWords(tail: (name: String, words: String), casing: String) {
        let name = casing == "upper" ? tail.name.uppercased() : tail.name
        let words = Self.cased(tail.words, casing)
        let found = read(["\(name) – \(words)"])
        #expect(found.cv.certifications.map(\.name.value) == [name])
        #expect(found.cv.certifications.map { $0.issuer?.value } == [words])
        #expect(found.cv.certifications.map(\.check) == [.issuerUnsure], "\(name) – \(words)")
    }

    // MARK: A body's name with a mode of work or a postal code: checked

    @Test("#796: a body's name with other words and a mode of work puts the issuer in the review list, in any casing",
          arguments: ["oracle basics remote", "Oracle Basics Remote", "ORACLE BASICS REMOTE"])
    func bodyWithWordsAndAModeOfWork(words: String) throws {
        let result = try imported("Lena Marsh\nlena@example.org\n\nCertifications\nCloud Fundamentals – \(words)\n")
        #expect(result.cv.certifications.map(\.name.value) == ["Cloud Fundamentals"])
        #expect(result.cv.certifications.map { $0.issuer?.value } == [words])
        #expect(checked(result).map(\.reason) == [.issuerUnsure], "\(words)")
        #expect(checked(result).map(\.text) == ["Cloud Fundamentals — \(words)"])
        #expect(Coverage.lost(result).isEmpty, "\(Coverage.describe(Coverage.lost(result)))")
    }

    @Test("#796: a body's own name, alone or with the town it is in, imports with no check", arguments: [
        ("First Aid – Red Cross London", "First Aid", "Red Cross London"),
        ("Azure Fundamentals – Microsoft", "Azure Fundamentals", "Microsoft"),
    ])
    func bodyAloneOrWithItsTown(line: String, name: String, issuer: String) throws {
        let result = try imported("Lena Marsh\nlena@example.org\n\nCertifications\n\(line)\n")
        #expect(result.cv.certifications.map(\.name.value) == [name])
        #expect(result.cv.certifications.map { $0.issuer?.value } == [issuer])
        #expect(checked(result).isEmpty, "\(checked(result).map(\.text))")
    }

    /// A body's name with other words and a mode of work or a postal code, in the six languages: a mode of work or a
    /// postal code stands beside any words, so neither tells that the other words are a place (#796).
    private static let namesWithAModeOrACode: [(name: String, words: String)] = [
        ("Cloud Fundamentals", "remote oracle basics"), ("First Aid", "red cross course hybrid"),
        ("Project Management", "pmi hours 10115"), ("Erste Hilfe", "drk kurs homeoffice"),
        ("Erste Hilfe am Arbeitsplatz", "ihk grundkurs 80331"), ("Corso sicurezza", "inail base da remoto"),
        ("Primo soccorso", "croce rossa corso 20121"), ("Bureautique", "afpa bases télétravail"),
        ("Premiers secours", "croix-rouge recyclage 75001"), ("Primeros auxilios", "cruz roja curso híbrido"),
        ("Prevención de riesgos", "fundae básico 28001"), ("Primeiros socorros", "cruz vermelha curso remoto"),
        ("Informática básica", "iefp curso 1000-001"),
    ]

    @Test("#796: a body's name with other words and a mode of work or a postal code is checked, in any casing",
          arguments: namesWithAModeOrACode, ["as", "sentence", "title", "upper"])
    func bodyWithWordsAndAModeOrACode(tail: (name: String, words: String), casing: String) {
        let name = casing == "upper" ? tail.name.uppercased() : tail.name
        let words = Self.cased(tail.words, casing)
        let found = read(["\(name) – \(words)"])
        #expect(found.cv.certifications.map(\.name.value) == [name])
        #expect(found.cv.certifications.map { $0.issuer?.value } == [words])
        #expect(found.cv.certifications.map(\.check) == [.issuerUnsure], "\(name) – \(words)")
    }

    @Test("Words that read as no issuer's are checked even beside a kind of body", arguments: [
        "formazione generale", "Bildungszentrum Kurs 3",
    ])
    func kindWithWordsOfNoIssuer(words: String) {
        let found = read(["Corso sicurezza – \(words)"])
        #expect(found.cv.certifications.map { $0.issuer?.value } == [words])
        #expect(found.cv.certifications.map(\.check) == [.issuerUnsure], "\(words)")
    }

    /// A pasted sentence after a name is marked first as a possible description; in a layout that cuts it into a cell
    /// of its own beside the name (a two-column paste), only the doubt about the issuer marks it.
    @Test("A sentence beside a kind of body reads as no issuer's, and a name does not", arguments: [
        ("Formazione dei nuovi colleghi.", true), ("Formazione Aurora.", false), ("Formazione Aurora", false),
    ])
    func sentence(words: String, inDoubt: Bool) {
        let piece = Piece(text: words, span: SourceSpan(0, words.unicodeScalars.count))
        #expect(CertificationIssuerDoubt.isInDoubt(piece) == inDoubt)
    }

    @Test("A kind of body with more than three other words, or a body with words, is other text: the person checks it",
          arguments: [
              ("Deutsches Rotes Kreuz Kreisverband Nord", CheckReason.issuerUnsure),
              ("Deutsches Rotes Kreuz Hygieneschulung nach IfSG", .issuerUnsure),
              ("Centro de Formação Alvorada", nil),
              ("Regione Emilia-Romagna Installazione impianti fotovoltaici", CheckReason.issuerUnsure),
          ])
    func bodyAmongOtherWords(words: String, check: CheckReason?) {
        let found = read(["Erste Hilfe – \(words)"])
        #expect(found.cv.certifications.map { $0.issuer?.value } == [words])
        #expect(found.cv.certifications.map(\.check) == [check], "\(words)")
    }

    @Test("Dates after the dash stay as the reader reads them, and the person checks the certification", arguments: [
        ("First Aid at Work – valid until 03/2027", "valid until", 2027),
        ("First Aid at Work, 2021 – valid until 2024", "valid until", 2024),
        ("Suporte básico de vida (BLS) - expira em Setembro de 2030", "expira em", 2030),
        ("Erste Hilfe – gültig bis März 2026", "gültig bis", 2026),
        ("Safety course – high risk, 2021", "high risk", 2021),
    ])
    func datesAfterTheDash(line: String, issuer: String, year: Int) {
        let found = read([line])
        #expect(found.cv.certifications.map { $0.issuer?.value } == [issuer])
        #expect(found.cv.certifications.map { $0.year?.value } == [year])
        #expect(found.cv.certifications.map(\.check) == [.issuerUnsure])
    }

    @Test("Words in a cell of their own after the name are checked as its issuer")
    func cell() {
        let found = read(["Forklift operator\tcounterbalance trucks"])
        #expect(found.cv.certifications.map(\.name.value) == ["Forklift operator"])
        #expect(found.cv.certifications.map { $0.issuer?.value } == ["counterbalance trucks"])
        #expect(found.cv.certifications.map(\.check) == [.issuerUnsure])
    }

    @Test("Words beside a link stay the issuer, the link is read, and the person checks the certification")
    func besideALink() {
        let found = read(["Swift Basics – online course https://example.org/swift-basics"])
        #expect(found.cv.certifications.map(\.name.value) == ["Swift Basics"])
        #expect(found.cv.certifications.map { $0.issuer?.value } == ["online course"])
        #expect(found.cv.certifications.map { $0.link?.value.value } == ["https://example.org/swift-basics"])
        #expect(found.cv.certifications.map(\.check) == [.issuerUnsure])
    }

    @Test("In a PDF the words stay the issuer as in text, and the person checks them")
    func pdf() async throws {
        var sketch = PageSketch()
        sketch.put("Lena Marsh", x: 46, y: 50, size: 20, bold: true)
        sketch.put("Certifications", x: 46, y: 130, size: 11, bold: true)
        sketch.put("Forklift operator, counterbalance trucks", x: 46, y: 150, size: 9.5)
        sketch.put("Food Safety – Dr. James Carter, 2022", x: 46, y: 164, size: 9.5)
        sketch.put("Food Hygiene – Red Cross, 2021", x: 46, y: 178, size: 9.5)
        let reader = ScriptedPDFReader(layout: .pages([sketch.page]))
        let result = try await ImportCV(pdfReader: reader, limits: .standard).importPDF(Data([1]))
        #expect(result.cv.certifications.map(\.name.value) == ["Forklift operator", "Food Safety", "Food Hygiene"])
        #expect(result.cv.certifications.map { $0.issuer?.value }
            == ["counterbalance trucks", "Dr. James Carter", "Red Cross"])
        #expect(result.cv.certifications.map(\.check) == [.issuerUnsure, .issuerUnsure, nil])
    }

    // MARK: Guards: what stays as it was

    /// Organisations and schools the vocabulary knows, in the six languages.
    private static let organisations = [
        "Brenner GmbH", "Riverside College", "Universität Lindenau", "Formazione Rossi S.r.l.",
        "Université de Belvédère", "Universidad de Alameda", "Alvorada Formação Lda.", "E-Learning Academy",
        "Hochschule für Gesundheit",
    ]

    @Test("An organisation or a school after the name stays the issuer, unchecked",
          arguments: organisations, ["as", "upper", "title"])
    func organisation(issuer: String, casing: String) {
        for separator in Self.separators {
            let name = Self.cased("Food Safety", casing)
            let named = Self.cased(issuer, casing)
            let found = read(["\(name)\(separator)\(named), 2021"])
            #expect(found.cv.certifications.map(\.name.value) == [name], "\(separator)")
            #expect(found.cv.certifications.map { $0.issuer?.value } == [named], "\(separator)")
            #expect(found.cv.certifications.map { $0.year?.value } == [2021], "\(separator)")
            #expect(found.cv.certifications.map(\.check) == [nil], "\(name)\(separator)\(named)")
        }
    }

    @Test("A line with no words after the name has nothing to check", arguments: [
        "First Aid at Work", "First Aid at Work, 2021", "First Aid at Work (03/2021)", "2021 First Aid at Work",
    ])
    func nameAlone(line: String) {
        let found = read([line])
        #expect(found.cv.certifications.map(\.name.value) == ["First Aid at Work"])
        #expect(found.cv.certifications.map(\.check) == [nil])
    }

    @Test("With two parts after the name, the organisation is the issuer and the rest is text not imported")
    func twoParts() {
        let found = read(["First Aid at Work, high risk, Brenner GmbH", "Safety course – high risk – online"])
        #expect(found.cv.certifications.map(\.name.value) == ["First Aid at Work", "Safety course"])
        #expect(found.cv.certifications.map { $0.issuer?.value } == ["Brenner GmbH", nil])
        #expect(found.cv.certifications.map(\.check) == [nil, nil])
        #expect(found.unplaced.map(\.text) == ["high risk", "high risk", "online"])
    }
}
