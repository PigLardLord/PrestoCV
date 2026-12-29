/// The endings the word before asks for: "des client" can only be "des clients", "je prend" only "je prends". They are
/// the one way a correction may change a word the language has, so each list holds only pairs that leave the person,
/// the time and the count as the word before tells them.
struct CorrectionAgreement: Sendable {
    /// Words before, folded, and the endings that may change after them, accents kept.
    private struct Rule: Sendable {
        let before: Set<String>
        let endings: [(String, String)]

        init(_ before: String, _ endings: [(String, String)]) {
            self.before = Set(before.split(separator: " ").map(String.init))
            self.endings = endings
        }
    }

    private let rules: [Rule]
    /// The plural endings after a number of two or more.
    private let plurals: [(String, String)]

    private init(rules: [Rule], plurals: [(String, String)] = []) {
        self.rules = rules
        self.plurals = plurals
    }

    static func of(_ language: CorrectionLanguage) -> CorrectionAgreement {
        switch language {
        case .english: english
        case .italian: italian
        case .german: CorrectionAgreement(rules: [])
        case .french: french
        case .spanish: spanish
        case .portuguese: portuguese
        }
    }

    /// Whether `new` is `old` with the ending that `previous`, the word before both, asks for.
    func asks(for new: CorrectionText.Piece, insteadOf old: CorrectionText.Piece,
              after previous: CorrectionText.Piece?) -> Bool {
        guard let previous else { return false }
        if previous.isNumber {
            // A number of four digits is often a year ("nel 2019 lavoro").
            guard let count = Double(previous.key), count >= 2, count < 1000 else { return false }
            return Self.changes(old, to: new, in: plurals)
        }
        return rules.contains { $0.before.contains(previous.key) && Self.changes(old, to: new, in: $0.endings) }
    }

    private static func changes(_ old: CorrectionText.Piece, to new: CorrectionText.Piece,
                                in endings: [(String, String)]) -> Bool {
        endings.contains { from, to in
            old.exact.hasSuffix(from) && new.exact.hasSuffix(to)
                && old.key.dropLast(from.count) == new.key.dropLast(to.count)
                && (old.key == from || old.key.count > from.count + 1)
        }
    }

    private static let english: CorrectionAgreement = {
        let plural = [("", "s"), ("", "es"), ("y", "ies")]
        return CorrectionAgreement(
            rules: [Rule("i we they", [("s", ""), ("es", ""), ("ies", "y")]), Rule("these those several many", plural)],
            plurals: plural)
    }()

    /// "Le" and "gli" are left out: before a verb they are pronouns, and "gli porto" would become "gli porti".
    private static let italian = CorrectionAgreement(rules: [
        Rule("i dei ai nei sui dai degli agli negli sugli dagli", [("e", "i"), ("o", "i")]),
        Rule("delle alle nelle sulle dalle", [("a", "e")]),
    ])

    private static let french: CorrectionAgreement = {
        let plural = [("", "s"), ("", "x")]
        return CorrectionAgreement(
            rules: [
                Rule("des les ces mes tes ses nos vos leurs aux plusieurs quelques", plural),
                // Written otherwise, said the same. Not "ai" to "ais", which would make a promise a wish.
                Rule("je j", [("t", "s"), ("d", "ds"), ("oi", "ois"), ("ni", "nis"), ("ui", "uis"), ("ail", "aille")]),
                Rule("ai as avons avez ont suis", [("er", "é"), ("e", "é")]),
                Rule("pour sans", [("é", "er")]),
                Rule("par", [("jours", "jour"), ("semaines", "semaine")]),
            ],
            plurals: plural)
    }()

    private static let spanish: CorrectionAgreement = {
        let plural = [("", "s"), ("", "es")]
        return CorrectionAgreement(
            rules: [Rule("los las unos unas estos estas mis sus varios varias", plural)], plurals: plural)
    }()

    private static let portuguese: CorrectionAgreement = {
        let plural = [("", "s"), ("", "es"), ("m", "ns")]
        return CorrectionAgreement(
            rules: [Rule("os as dos das aos nas uns umas estes estas meus minhas varios varias", plural)],
            plurals: plural)
    }()
}
