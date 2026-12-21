import Foundation
import TradeCVPage
import TradeCVs

/// A small Italian trade, its norm list and some invented people, for the tests of the page. Each line has three
/// wordings; where a test pins a text for `inv-a`, that wording is the one its seed picks.
enum PageFixtures {
    static let trade = "maintenance-technician"

    /// The form of the trade; `roleNames`, when given, is the JSON of the names of the job at each workplace.
    static func cvJSON(
        trade: String = PageFixtures.trade, shown: String? = nil,
        roleText: String = "Controllo periodico delle macchine", source: String = "https://example.org/esco/1",
        roleNames: String? = nil
    ) -> Data {
        let shown = jsonText(shown ?? "Mestiere \(trade)")
        let roleText = jsonText(roleText), source = jsonText(source), trade = jsonText(trade)
        let roleNames = roleNames.map { #""roleNames": \#($0), "# } ?? ""
        return Data("""
            {"schemaVersion": 2, "trade": "\(trade)", "market": "it-IT", "language": "it",
             \(roleNames)"names": {"shown": "\(shown)", "aliases": ["manutentore", "manutentrice"]},
             "vocabulary": {"slots": ["years", "employer"], "flags": ["plc"], "roles": ["team-lead"], "employerTypes": ["factory"],
                            "acronyms": ["PLC"]},
             "summary": [
               {"band": "junior", "sentences": [{"id": "s-j", "forms": [{"neutral": "Lavora nella manutenzione da {years} anni."},
                 {"neutral": "Da {years} anni cura la manutenzione."},
                 {"neutral": "Si occupa di manutenzione da {years} anni."}],
                 "requires": [], "origin": "written", "source": "pilot"}]},
               {"band": "experienced", "sentences": [{"id": "s-e", "forms": [{"neutral": "Segue la manutenzione da {years} anni."},
                 {"neutral": "Tiene in ordine le macchine da {years} anni."},
                 {"neutral": "Da {years} anni tiene in funzione gli impianti."}], "requires": [], "origin": "written", "source": "pilot"}]},
               {"band": "senior", "sentences": [{"id": "s-s", "forms": [{"neutral": "Cura gli impianti da {years} anni."},
                 {"neutral": "Da {years} anni garantisce la continuità degli impianti."},
                 {"neutral": "Da {years} anni ha la responsabilità della manutenzione."}], "requires": [],
                 "origin": "written", "source": "pilot"}]}],
             "roles": [
               {"id": "r1", "forms": [{"neutral": "\(roleText)"}, {"neutral": "Manutenzione ordinaria degli impianti"},
                 {"neutral": "Verifica dei quadri di comando"}], "requires": [], "origin": "ESCO", "source": "\(source)"},
               {"id": "r2", "forms": [{"masculine": "Tecnico esperto nella ricerca dei guasti",
                 "feminine": "Tecnica esperta nella ricerca dei guasti"},
                 {"masculine": "Tecnico pronto sui guasti", "feminine": "Tecnica pronta sui guasti"},
                 {"masculine": "Tecnico attento ai guasti", "feminine": "Tecnica attenta ai guasti"}],
                 "requires": [], "origin": "written", "source": "pilot"},
               {"id": "r3", "forms": [{"neutral": "Messa a punto di controllori programmabili"},
                 {"neutral": "Configurazione di logiche di controllo"},
                 {"neutral": "Programmazione di controllori logici"}],
                 "requires": ["flag:plc"], "origin": "O*NET", "source": "https://example.org/onet/2"},
               {"id": "r4", "forms": [{"neutral": "Impiego presso {employer}"},
                 {"neutral": "Attività svolta per {employer}"}, {"neutral": "Lavoro presso {employer}"}],
                 "requires": [], "origin": "written", "source": "pilot"},
               {"id": "r5", "forms": [{"neutral": "Formazione dei colleghi più giovani"},
                 {"neutral": "Affiancamento dei nuovi arrivati"}, {"neutral": "Guida dei colleghi meno esperti"}],
                 "requires": ["band:senior"], "origin": "written", "source": "pilot"}],
             "skills": [
               {"id": "k1", "name": "Schemi elettrici", "requires": [], "origin": "ROME", "source": "I1603"}],
             "norms": [{"list": "elenco-prova", "id": "N-1", "title": "Manutenzione di impianti", "name": "Norma N-1", "requires": []}],
             "provenance": {"promptVersion": "p1", "date": "2026-12-07", "inputsHash": "abc"}}
            """.utf8)
    }

    /// A text as it goes between the quotes of a JSON string.
    static func jsonText(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    static func cv(
        trade: String = PageFixtures.trade, shown: String? = nil,
        roleText: String = "Controllo periodico delle macchine", source: String = "https://example.org/esco/1",
        roleNames: String? = nil
    ) throws -> TradeCV {
        try TradeCV.decoded(
            from: cvJSON(trade: trade, shown: shown, roleText: roleText, source: source, roleNames: roleNames))
    }

    static func list(entryURL: String = "https://example.org/N-1") -> NormList {
        NormList(
            market: .italy, list: "elenco-prova", date: "2026-12-01",
            entries: [NormEntry(id: "N-1", title: "Manutenzione di impianti", url: entryURL, name: "Norma N-1")])
    }

    static func person(
        _ id: String, gender: Gender? = nil, band: Band? = .experienced, slots: [String: String] = ["years": "6"],
        flags: Set<String> = [], employerTypes: Set<String> = [], trade: String = PageFixtures.trade,
        picked: String? = nil
    ) -> Person {
        Person(
            id: id, trade: trade,
            answers: TradeAnswers(
                trade: picked ?? trade, gender: gender, band: band, slots: slots, flags: flags, roles: [],
                employerTypes: employerTypes, goals: [], qualities: []))
    }
}
