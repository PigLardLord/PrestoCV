/// The endings the word before asks for: "des client" can only be "des clients", "je prend" only "je prends". They are
/// the one way a correction may change a word the language has, so each list holds only pairs that leave the person,
/// and the time as the word before tells them. A number asks for nothing: "level 3 electrician" is one electrician.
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
        return rules.contains { rule in
            rule.before.contains(previous.key) && rule.endings.contains { from, to in
                old.exact.hasSuffix(from) && new.exact.hasSuffix(to)
                    && old.exact.dropLast(from.count) == new.exact.dropLast(to.count)
            }
        }
    }

    private static let english: CorrectionAgreement = {
        let plural = [("", "s"), ("", "es"), ("y", "ies")]
        return CorrectionAgreement(
            rules: [Rule("i we they", [("s", ""), ("es", ""), ("ies", "y")]), Rule("these those several many", plural)])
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
                // Not "suis", which a trade follows: "je suis aide cuisinier".
                Rule("ai as avons avez ont", [("er", "é"), ("e", "é")]),
                Rule("pour sans", [("é", "er")]),
                Rule("par", [("jours", "jour"), ("semaines", "semaine")]),
            ])
    }()

    private static let spanish: CorrectionAgreement = {
        let plural = [("", "s"), ("", "es")]
        return CorrectionAgreement(
            rules: [Rule("los las unos unas estos estas mis sus varios varias", plural)])
    }()

    private static let portuguese: CorrectionAgreement = {
        let plural = [("", "s"), ("", "es"), ("m", "ns")]
        return CorrectionAgreement(
            rules: [Rule("os as dos das aos nas uns umas estes estas meus minhas varios varias", plural)])
    }()
}
