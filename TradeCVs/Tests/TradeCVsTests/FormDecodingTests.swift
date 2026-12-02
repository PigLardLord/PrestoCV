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

    static func json(version: Int = 1, role: String = role, skill: String = skill) -> Data {
        Data("""
            {"schemaVersion": \(version), "trade": "piastrellista", "market": "it-IT", "language": "it",
             "vocabulary": {"slots": ["anni"], "flags": ["patente"], "roles": ["capocantiere"], "employerTypes": ["impresa"]},
             "summary": [{"band": "junior", "sentences": [{"id": "s1", "forms": [{"neutral": "Posa piastrelle da {anni} anni"},
               {"neutral": "Lavora come piastrellista da {anni} anni"}], "requires": [], "origin": "written", "source": "pilot"}]}],
             "roles": [\(role)], "skills": [\(skill)],
             "norms": [{"list": "elenco-prova", "id": "N-1", "title": "Posa di piastrelle"}],
             "provenance": {"promptVersion": "p1", "date": "2026-12-07", "inputsHash": "abc"}}
            """.utf8)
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

    @Test("A form with an unknown key, a missing field or another schema version is refused, with the path of the field",
          arguments: RefusedForm.rows)
    func refusesTheForm(row: RefusedForm) {
        let error = #expect(throws: FormError.self) { try TradeCV.decoded(from: row.json) }
        let path = error?.path
        #expect(path == row.path, "the refusal names the field that is wrong")
    }
}
