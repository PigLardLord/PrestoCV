import Foundation
import Testing
import TradeCVs

/// A small CV in the form, as JSON, whose one line of roles and one line of skills a row may replace.
enum FormSample {
    static let role = """
        {"id": "r1", "forms": [{"neutral": "Posa di pavimenti"}, {"masculine": "Posatore attento", "feminine": "Posatrice attenta"}],
         "requires": ["!role:capocantiere"], "origin": "ESCO", "source": "esco:occupation/tiler"}
        """
    static let skill = """
        {"id": "k1", "forms": [{"neutral": "Taglio delle piastrelle"}], "requires": [], "origin": "model", "source": "pilot"}
        """

    /// One band of the summary, with two wordings for its one sentence.
    static func band(_ band: String, id: String) -> String {
        """
        {"band": "\(band)", "sentences": [{"id": "\(id)", "forms": [{"neutral": "Posa piastrelle da {anni} anni"},
          {"neutral": "Lavora come piastrellista da {anni} anni"}], "requires": [], "origin": "written", "source": "pilot"}]}
        """
    }

    static let summary = [band("junior", id: "s1"), band("experienced", id: "s2"), band("senior", id: "s3")]

    static func json(
        version: Int = 1, market: String = "it-IT", language: String = "it", summary: [String] = summary, role: String = role, skill: String = skill
    ) -> Data {
        Data("""
            {"schemaVersion": \(version), "trade": "piastrellista", "market": "\(market)", "language": "\(language)",
             "vocabulary": {"slots": ["anni"], "flags": ["patente"], "roles": ["capocantiere"], "employerTypes": ["impresa"]},
             "summary": [\(summary.joined(separator: ","))],
             "roles": [\(role)], "skills": [\(skill)],
             "norms": [{"list": "elenco-prova", "id": "N-1", "title": "Posa di piastrelle"}],
             "provenance": {"promptVersion": "p1", "date": "2026-12-07", "inputsHash": "abc"}}
            """.utf8)
    }

    /// The sample with `old` replaced by `new` in its text: a key added to one object, or a value changed.
    static func json(version: Int = 1, replacing old: String, with new: String) -> Data {
        Data(String(decoding: json(version: version), as: UTF8.self).replacingOccurrences(of: old, with: new).utf8)
    }
}

/// A form that must be refused, and the path of the field the refusal names.
struct RefusedForm: Sendable, CustomTestStringConvertible {
    let name: String
    let json: Data
    let path: String

    var testDescription: String { name }

    static let rows: [RefusedForm] = [
        RefusedForm(
            name: "an unknown key",
            json: FormSample.json(role: """
                {"id": "r1", "forms": [{"neutral": "Posa di pavimenti"}], "requires": [], "origin": "ESCO", "source": "esco",
                 "note": "a key the form does not have"}
                """),
            path: "roles[0].note"),
        RefusedForm(
            name: "a missing field",
            json: FormSample.json(skill: """
                {"id": "k1", "forms": [{"neutral": "Taglio delle piastrelle"}], "requires": [], "source": "pilot"}
                """),
            path: "skills[0].origin"),
        RefusedForm(name: "another schema version", json: FormSample.json(version: 2), path: "schemaVersion"),
        RefusedForm(
            name: "another schema version, with a key the form does not have",
            json: FormSample.json(version: 2, replacing: #""trade":"#, with: #""extra": 1, "trade":"#), path: "schemaVersion"),
        RefusedForm(name: "a language that is not the market's", json: FormSample.json(language: "de"), path: "language"),
        RefusedForm(name: "a market whose language is not written", json: FormSample.json(market: "de-DE"), path: "language"),
        RefusedForm(
            name: "a wording that is neutral and gendered at once",
            json: FormSample.json(role: """
                {"id": "r1", "forms": [{"neutral": "Posa", "masculine": "Posatore", "feminine": "Posatrice"}], "requires": [],
                 "origin": "ESCO", "source": "esco"}
                """),
            path: "roles[0].forms[0].neutral"),
        RefusedForm(
            name: "a requirement of no known kind",
            json: FormSample.json(role: """
                {"id": "r1", "forms": [{"neutral": "Posa di pavimenti"}], "requires": ["skill:posa"], "origin": "ESCO",
                 "source": "esco"}
                """),
            path: "roles[0].requires[0]"),
        RefusedForm(
            name: "an unknown key in the vocabulary", json: FormSample.json(replacing: #""employerTypes": ["impresa"]"#,
                with: #""employerTypes": ["impresa"], "extra": []"#),
            path: "vocabulary.extra"),
        RefusedForm(
            name: "an unknown key in a band of the summary",
            json: FormSample.json(replacing: #""band": "junior","#, with: #""band": "junior", "extra": 1,"#),
            path: "summary[0].extra"),
        RefusedForm(
            name: "an unknown key in a wording", json: FormSample.json(role: """
                {"id": "r1", "forms": [{"neutral": "Posa", "extra": "x"}], "requires": [], "origin": "ESCO", "source": "esco"}
                """),
            path: "roles[0].forms[0].extra"),
        RefusedForm(
            name: "an unknown key in a norm",
            json: FormSample.json(replacing: #""id": "N-1","#, with: #""id": "N-1", "extra": 1,"#), path: "norms[0].extra"),
        RefusedForm(
            name: "an unknown key in the provenance",
            json: FormSample.json(replacing: #""inputsHash": "abc""#, with: #""inputsHash": "abc", "extra": 1"#),
            path: "provenance.extra"),
        RefusedForm(
            name: "a wording whose neutral text is null beside gendered ones", json: FormSample.json(role: """
                {"id": "r1", "forms": [{"masculine": "Posatore", "feminine": "Posatrice", "neutral": null}], "requires": [],
                 "origin": "ESCO", "source": "esco"}
                """),
            path: "roles[0].forms[0].neutral"),
        RefusedForm(
            name: "a band of the summary given twice",
            json: FormSample.json(summary: [
                FormSample.band("junior", id: "s1"), FormSample.band("junior", id: "s2"), FormSample.band("senior", id: "s3"),
            ]),
            path: "summary[1].band"),
        RefusedForm(
            name: "a band of the summary left out",
            json: FormSample.json(summary: [FormSample.band("junior", id: "s1"), FormSample.band("senior", id: "s3")]),
            path: "summary"),
        RefusedForm(
            name: "a line with no wording", json: FormSample.json(role: """
                {"id": "r1", "forms": [], "requires": [], "origin": "ESCO", "source": "esco"}
                """),
            path: "roles[0].forms"),
        RefusedForm(
            name: "two roles with the same id", json: FormSample.json(role: """
                {"id": "r1", "forms": [{"neutral": "Posa"}], "requires": [], "origin": "ESCO", "source": "esco"},
                {"id": "r1", "forms": [{"neutral": "Taglio"}], "requires": [], "origin": "ESCO", "source": "esco"}
                """),
            path: "roles[1].id"),
        RefusedForm(
            name: "a skill with the id of a summary sentence", json: FormSample.json(skill: """
                {"id": "s2", "forms": [{"neutral": "Taglio"}], "requires": [], "origin": "model", "source": "pilot"}
                """),
            path: "skills[0].id"),
    ]
}

@Suite("Reading the form of a trade's CV")
struct FormDecodingTests {
    @Test("A CV in the form of schema version 1 is read whole, its requirements and wordings included")
    func readsTheForm() throws {
        let cv = try TradeCV.decoded(from: FormSample.json())

        let role = try #require(cv.roles.first)
        #expect(cv.market == .italy)
        #expect(role.requires == [Requirement(.role, "capocantiere", negated: true)])
        #expect(role.forms == [.neutral("Posa di pavimenti"), .gendered(masculine: "Posatore attento", feminine: "Posatrice attenta")])
        #expect(cv.norms == [NormRef(list: "elenco-prova", id: "N-1", title: "Posa di piastrelle")])
    }

    @Test("A CV is read for each of the seven markets", arguments: Market.allCases)
    func readsEveryMarket(market: Market) throws {
        let language = String(market.rawValue.prefix(2))
        let cv = try TradeCV.decoded(from: FormSample.json(market: market.rawValue, language: language))

        #expect(cv.market == market, "the market of the form is the one written")
    }

    @Test("A requirement that is not written as flag:x, role:x or had:type is refused without echoing a long value")
    func truncatesTheValueItEchoes() {
        let long = String(repeating: "x", count: 100)
        let json = FormSample.json(role: """
            {"id": "r1", "forms": [{"neutral": "Posa"}], "requires": ["\(long)"], "origin": "ESCO", "source": "esco"}
            """)

        let error = #expect(throws: FormError.self) { try TradeCV.decoded(from: json) }

        #expect(error?.path == "roles[0].requires[0]")
        #expect(error?.reason == "\(String(repeating: "x", count: 40))… is not flag:x, role:x or had:type", "40 characters and an ellipsis")
    }

    @Test("A value the form quotes in a reason or a path is cut to 40 characters and an ellipsis")
    func cutsEveryValueItQuotes() {
        let long = String(repeating: "x", count: 5000)
        let cut = String(repeating: "x", count: 40) + "…"
        let unknownKey = FormSample.json(role: """
            {"id": "r1", "forms": [{"neutral": "Posa"}], "requires": [], "origin": "ESCO", "source": "esco", "\(long)": 1}
            """)
        let twiceId = FormSample.json(role: """
            {"id": "\(long)", "forms": [{"neutral": "Posa"}], "requires": [], "origin": "ESCO", "source": "esco"},
            {"id": "\(long)", "forms": [{"neutral": "Taglio"}], "requires": [], "origin": "ESCO", "source": "esco"}
            """)
        let origin = FormSample.json(role: """
            {"id": "r1", "forms": [{"neutral": "Posa"}], "requires": [], "origin": "\(long)", "source": "esco"}
            """)

        let key = #expect(throws: FormError.self) { try TradeCV.decoded(from: unknownKey) }
        let id = #expect(throws: FormError.self) { try TradeCV.decoded(from: twiceId) }
        let value = #expect(throws: FormError.self) { try TradeCV.decoded(from: origin) }
        let gender = #expect(throws: FormError.self) { try TradeAnswers.decoded(from: Data(#"{"trade": "t", "gender": "\#(long)"}"#.utf8)) }
        let slot = #expect(throws: FormError.self) { try TradeAnswers.decoded(from: Data(#"{"trade": "t", "slots": {"\#(long)": 1}}"#.utf8)) }

        #expect(key?.path == "roles[0]." + cut)
        #expect(key?.reason == "the form has no key " + cut)
        #expect(id?.reason == "the id \(cut) is already the id of another line")
        #expect(value?.reason == "\(cut) is not an origin")
        #expect(gender?.reason == "\(cut) is not a gender")
        #expect(slot?.path == "slots." + cut)
    }

    @Test("A form with an unknown key, a missing field or another schema version is refused, with the path of the field",
          arguments: RefusedForm.rows)
    func refusesTheForm(row: RefusedForm) {
        let error = #expect(throws: FormError.self) { try TradeCV.decoded(from: row.json) }
        let path = error?.path
        #expect(path == row.path, "the refusal names the field that is wrong")
    }
}
