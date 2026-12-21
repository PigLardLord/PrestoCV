import Foundation
import Testing
import TradeCVs

/// A small CV in the form, as JSON, whose one line of roles, one skill and names a row may replace.
enum FormSample {
    static let role = """
        {"id": "r1", "forms": [{"neutral": "Posa di pavimenti"}, {"masculine": "Posatore attento", "feminine": "Posatrice attenta"}],
         "requires": ["!role:capocantiere", "!band:junior"], "core": true, "origin": "ESCO", "source": "esco:occupation/tiler"}
        """
    static let skill = """
        {"id": "k1", "name": "Taglio delle piastrelle", "requires": [], "origin": "model", "source": "pilot"}
        """
    static let names = #"{"shown": "Piastrellista", "aliases": ["posatore", "posatrice"]}"#
    static let acronyms = #"["DPI"]"#
    static let norm = #"{"list": "elenco-prova", "id": "N-1", "title": "Posa di piastrelle", "name": "Norma N-1", "requires": ["flag:patente"]}"#

    /// One band of the summary, with two wordings for its one sentence.
    static func band(_ band: String, id: String) -> String {
        """
        {"band": "\(band)", "sentences": [{"id": "\(id)", "forms": [{"neutral": "Posa piastrelle da {anni} anni"},
          {"neutral": "Lavora come piastrellista da {anni} anni"}], "requires": [], "origin": "written", "source": "pilot"}]}
        """
    }

    static let summary = [band("junior", id: "s1"), band("experienced", id: "s2"), band("senior", id: "s3")]

    static func json(
        version: Int = 2, market: String = "it-IT", language: String = "it", names: String = names,
        acronyms: String = acronyms, summary: [String] = summary, role: String = role, skill: String = skill, norm: String = norm
    ) -> Data {
        Data("""
            {"schemaVersion": \(version), "trade": "piastrellista", "market": "\(market)", "language": "\(language)",
             "names": \(names),
             "vocabulary": {"acronyms": \(acronyms), "slots": ["anni"], "flags": ["patente"], "roles": ["capocantiere"],
                            "employerTypes": ["impresa"]},
             "summary": [\(summary.joined(separator: ","))],
             "roles": [\(role)], "skills": [\(skill)], "norms": [\(norm)],
             "provenance": {"promptVersion": "p1", "date": "2026-12-07", "inputsHash": "abc"}}
            """.utf8)
    }

    /// The sample with the names of the job at each workplace, `roleNames`, written before the trade's names.
    static func json(roleNames: String) -> Data {
        json(replacing: #""names": "#, with: #""roleNames": \#(roleNames), "names": "#)
    }

    /// The sample with `old` replaced by `new` in its text: a key added to one object, or a value changed.
    static func json(version: Int = 2, replacing old: String, with new: String) -> Data {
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
                {"id": "k1", "name": "Taglio delle piastrelle", "requires": [], "source": "pilot"}
                """),
            path: "skills[0].origin"),
        RefusedForm(name: "another schema version", json: FormSample.json(version: 3), path: "schemaVersion"),
        RefusedForm(name: "the first schema version, which is no longer read", json: FormSample.json(version: 1), path: "schemaVersion"),
        RefusedForm(
            name: "another schema version, with a key the form does not have",
            json: FormSample.json(version: 3, replacing: #""trade":"#, with: #""extra": 1, "trade":"#), path: "schemaVersion"),
        RefusedForm(
            name: "a skill written with wordings, as a line", json: FormSample.json(skill: """
                {"id": "k1", "forms": [{"neutral": "Taglio"}], "requires": [], "origin": "model", "source": "pilot"}
                """),
            path: "skills[0].forms"),
        RefusedForm(
            name: "a core that is not true or false", json: FormSample.json(replacing: #""core": true"#, with: #""core": "yes""#),
            path: "roles[0].core"),
        RefusedForm(name: "names missing", json: FormSample.json(replacing: #""names": "#, with: #""nomi": "#), path: "nomi"),
        RefusedForm(
            name: "a blank shown name", json: FormSample.json(names: #"{"shown": "  ", "aliases": []}"#), path: "names.shown"),
        RefusedForm(
            name: "a blank alias", json: FormSample.json(names: #"{"shown": "Piastrellista", "aliases": ["posatore", ""]}"#),
            path: "names.aliases[1]"),
        RefusedForm(
            name: "an alias that repeats the shown name in other capitals",
            json: FormSample.json(names: #"{"shown": "Piastrellista", "aliases": ["PIASTRELLISTA"]}"#), path: "names.aliases[0]"),
        RefusedForm(
            name: "a masculine name without its feminine",
            json: FormSample.json(names: #"{"shown": "Posatore/posatrice", "masculine": "Posatore", "aliases": []}"#),
            path: "names.feminine"),
        RefusedForm(
            name: "a feminine name without its masculine",
            json: FormSample.json(names: #"{"shown": "Posatore/posatrice", "feminine": "Posatrice", "aliases": []}"#),
            path: "names.masculine"),
        RefusedForm(
            name: "a blank masculine name",
            json: FormSample.json(
                names: #"{"shown": "Posatore/posatrice", "masculine": " ", "feminine": "Posatrice", "aliases": []}"#),
            path: "names.masculine"),
        RefusedForm(
            name: "an acronym with a lowercase letter", json: FormSample.json(acronyms: #"["DPI", "Plc"]"#),
            path: "vocabulary.acronyms[1]"),
        RefusedForm(name: "an acronym of one letter", json: FormSample.json(acronyms: #"["D"]"#), path: "vocabulary.acronyms[0]"),
        RefusedForm(
            name: "an acronym of seven letters", json: FormSample.json(acronyms: #"["ABCDEFG"]"#), path: "vocabulary.acronyms[0]"),
        RefusedForm(name: "an acronym with a digit", json: FormSample.json(acronyms: #"["UNI11"]"#), path: "vocabulary.acronyms[0]"),
        RefusedForm(
            name: "the vocabulary with no acronyms",
            json: FormSample.json(replacing: #""acronyms": ["DPI"], "#, with: ""), path: "vocabulary.acronyms"),
        RefusedForm(
            name: "a norm with no short name",
            json: FormSample.json(norm: #"{"list": "elenco-prova", "id": "N-1", "title": "Posa di piastrelle", "requires": []}"#),
            path: "norms[0].name"),
        RefusedForm(
            name: "a norm with no requirements",
            json: FormSample.json(norm: #"{"list": "elenco-prova", "id": "N-1", "title": "Posa di piastrelle", "name": "N"}"#),
            path: "norms[0].requires"),
        RefusedForm(
            name: "a norm on a requirement of no known kind",
            json: FormSample.json(replacing: #""requires": ["flag:patente"]"#, with: #""requires": ["corso:patente"]"#),
            path: "norms[0].requires[0]"),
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
                {"id": "s2", "name": "Taglio", "requires": [], "origin": "model", "source": "pilot"}
                """),
            path: "skills[0].id"),
        // The names of the job at a workplace
        RefusedForm(
            name: "a blank name of the job at a workplace",
            json: FormSample.json(roleNames: #"{"impresa": {"shown": " "}}"#), path: "roleNames.impresa.shown"),
        RefusedForm(
            name: "a masculine name of the job without its feminine",
            json: FormSample.json(roleNames: #"{"impresa": {"shown": "Mosaicista", "masculine": "Mosaicista"}}"#),
            path: "roleNames.impresa.feminine"),
        RefusedForm(
            name: "a blank feminine name of the job",
            json: FormSample.json(
                roleNames: #"{"impresa": {"shown": "Mosaicista", "masculine": "Mosaicista", "feminine": ""}}"#),
            path: "roleNames.impresa.feminine"),
        RefusedForm(
            name: "aliases of the job at a workplace, which only the trade has",
            json: FormSample.json(roleNames: #"{"impresa": {"shown": "Mosaicista", "aliases": []}}"#),
            path: "roleNames.impresa.aliases"),
        RefusedForm(
            name: "a name of the job written as a text, not as names",
            json: FormSample.json(roleNames: #"{"impresa": "Mosaicista"}"#), path: "roleNames.impresa"),
    ]
}

@Suite("Reading the form of a trade's CV")
struct FormDecodingTests {
    @Test("A CV in the form of schema version 2 is read whole: names, acronyms, requirements, core, skills and norms")
    func readsTheForm() throws {
        let cv = try TradeCV.decoded(from: FormSample.json())

        let role = try #require(cv.roles.first)
        #expect(cv.market == .italy)
        #expect(cv.names == TradeNames(shown: "Piastrellista", aliases: ["posatore", "posatrice"]))
        #expect(cv.vocabulary.acronyms == ["DPI"])
        #expect(role.requires == [Requirement(.role, "capocantiere", negated: true), Requirement(.band, "junior", negated: true)])
        #expect(role.forms == [.neutral("Posa di pavimenti"), .gendered(masculine: "Posatore attento", feminine: "Posatrice attenta")])
        #expect(role.core, "the role is the core of the trade")
        #expect(cv.skills == [Line(
            id: "k1", forms: [.neutral("Taglio delle piastrelle")], requires: [], core: false, origin: .model, source: "pilot")],
                "a skill's name is its one neutral wording, and a skill with no core is not the core")
        #expect(cv.norms == [NormRef(
            list: "elenco-prova", id: "N-1", title: "Posa di piastrelle", name: "Norma N-1",
            requires: [Requirement(.flag, "patente", negated: false)])])
    }

    @Test("The names may give the trade's name for a man and for a woman, both or neither")
    func genderedNames() throws {
        let names = #"{"shown": "Posatore/posatrice", "masculine": "Posatore", "feminine": "Posatrice", "#
            + #""aliases": ["piastrellista"]}"#
        let both = try TradeCV.decoded(from: FormSample.json(names: names))
        let neither = try TradeCV.decoded(from: FormSample.json())

        #expect(both.names == TradeNames(
            shown: "Posatore/posatrice", gendered: GenderedName(masculine: "Posatore", feminine: "Posatrice"),
            aliases: ["piastrellista"]))
        #expect(neither.names.gendered == nil, "a trade whose name has no gender, as in English, leaves both out")
    }

    @Test("A trade may name the job at a workplace otherwise, by employer type and as it names itself; by default none")
    func roleNames() throws {
        let named = try TradeCV.decoded(from: FormSample.json(roleNames: """
            {"impresa": {"shown": "Posatore/posatrice", "masculine": "Posatore", "feminine": "Posatrice"},
             "cantiere": {"shown": "Mosaicista"}}
            """))
        let none = try TradeCV.decoded(from: FormSample.json())

        #expect(named.roleNames == [
            "impresa": RoleName(
                shown: "Posatore/posatrice", gendered: GenderedName(masculine: "Posatore", feminine: "Posatrice")),
            "cantiere": RoleName(shown: "Mosaicista"),
        ], "the reading takes any key: the check holds the keys to the vocabulary's employer types")
        #expect(none.roleNames.isEmpty, "a trade whose job has the trade's name at every workplace leaves the map out")
    }

    @Test("A CV is read for each of the seven markets", arguments: Market.allCases)
    func readsEveryMarket(market: Market) throws {
        let language = String(market.rawValue.prefix(2))
        let cv = try TradeCV.decoded(from: FormSample.json(market: market.rawValue, language: language))

        #expect(cv.market == market, "the market of the form is the one written")
    }

    @Test("A line may need the person's one workplace, negated or not, and is written back as it was read (#864)")
    func onlyWorkplaceRoundTrip() throws {
        let written = ["only:impresa", "!only:impresa"]
        let json = FormSample.json(role: """
            {"id": "r1", "forms": [{"neutral": "Posa"}], "requires": ["only:impresa", "!only:impresa"],
             "origin": "ESCO", "source": "esco"}
            """)

        let role = try #require(try TradeCV.decoded(from: json).roles.first)
        let encoded = try JSONDecoder().decode([String].self, from: JSONEncoder().encode(role.requires))

        #expect(role.requires.map(\.written) == written, "read as written, the negation kept")
        #expect(encoded == written, "written back in the same spelling")
    }

    @Test("A workplace condition spelt otherwise is refused, and the reason names the kinds the form has",
          arguments: ["Only:impresa", "only-impresa", "solo:impresa", "only:"])
    func refusesAnotherSpellingOfOnly(spelling: String) {
        let json = FormSample.json(role: """
            {"id": "r1", "forms": [{"neutral": "Posa"}], "requires": ["\(spelling)"], "origin": "ESCO",
             "source": "esco"}
            """)

        let error = #expect(throws: FormError.self) { try TradeCV.decoded(from: json) }

        #expect(error?.path == "roles[0].requires[0]")
        #expect(error?.reason == "\(spelling) is not flag:x, role:x, had:type, only:type or band:b")
    }

    @Test("A requirement that is not written as one of the kinds is refused without echoing a long value")
    func truncatesTheValueItEchoes() {
        let long = String(repeating: "x", count: 100)
        let json = FormSample.json(role: """
            {"id": "r1", "forms": [{"neutral": "Posa"}], "requires": ["\(long)"], "origin": "ESCO", "source": "esco"}
            """)

        let error = #expect(throws: FormError.self) { try TradeCV.decoded(from: json) }

        #expect(error?.path == "roles[0].requires[0]")
        let cut = String(repeating: "x", count: 40) + "…"
        #expect(error?.reason == "\(cut) is not flag:x, role:x, had:type, only:type or band:b", "cut, with an ellipsis")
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

    @Test("The refusals of the names and the acronyms say what is wrong, quoting the value")
    func namesAndAcronymsSayWhy() {
        let alias = #expect(throws: FormError.self) {
            try TradeCV.decoded(from: FormSample.json(names: #"{"shown": "Piastrellista", "aliases": ["posatore", "Posatore"]}"#))
        }
        let acronym = #expect(throws: FormError.self) { try TradeCV.decoded(from: FormSample.json(acronyms: #"["Plc"]"#)) }

        #expect(alias?.reason == "Posatore is already a name of the trade")
        #expect(acronym?.reason == "Plc is not two to six capital letters")
    }
}
