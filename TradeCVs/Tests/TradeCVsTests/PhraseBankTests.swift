import Foundation
import Testing
import TradeCVs

/// A small file of the bank: a regulated trade, its close trade and four lines.
enum BankSample {
    static let nurseID = "http://data.europa.eu/esco/occupation/5dbb9cf0-b226-402c-a295-2f42ef05ff8b"
    static let trades = """
        [
          {"id": "nurse", "names": {"shown": "Infermiere/a", "masculine": "Infermiere", "feminine": "Infermiera",
           "aliases": ["infermieri"]},
           "occupations": ["\(nurseID)"], "needs": "nursing-degree", "closeTrade": "home-care-worker",
           "qualifications": ["nursing-degree", "bls-d"], "lines": ["it.nurse.p1", "it.nurse.r1", "it.shared"]},
          {"id": "home-care-worker", "names": {"shown": "Badante", "aliases": []}, "occupations": [],
           "qualifications": ["driving-licence"], "lines": ["it.shared", "it.care.r1"]}]
        """
    static let text = """
        {"schema": 1, "market": "it-IT", "part": "curated", "minimumBuild": 7,
         "trades": \(trades),
         "qualificationNames": {"bls-d": "Attestato BLSD"},
         "lines": [
          {"id": "it.nurse.p1", "section": "profile", "texts": ["{years|anno|anni} di esperienza in reparto.",
             "In reparto da {years|anno|anni}."],
           "gendered": [{"m": "Infermiere con {years|anno|anni} di esperienza.",
             "f": "Infermiera con {years|anno|anni} di esperienza."}],
           "source": "prestocv"},
          {"id": "it.nurse.r1", "section": "duty", "texts": ["Primo soccorso in reparto."],
           "needs": "bls-d", "source": "prestocv"},
          {"id": "it.shared", "section": "skill", "texts": ["Ascolto del paziente"],
           "source": "29-1141.00"},
          {"id": "it.care.r1", "section": "duty", "texts": ["Preparazione di {meals} al giorno."],
           "source": "prestocv"}]}
        """

    /// The sample with the one place that holds `old` changed to `new`.
    static func json(replacing old: String = "", with new: String = "") -> Data {
        guard !old.isEmpty else { return Data(text.utf8) }
        precondition(text.components(separatedBy: old).count == 2, "the sample holds \(old) not once")
        return Data(text.replacingOccurrences(of: old, with: new).utf8)
    }
}

@Suite("The printed names of the qualifications in a file of the bank")
struct QualificationNamesTests {
    @Test("A file gives the words its CVs print, and may leave them out")
    func optional() throws {
        #expect(try PhraseBankFile.decoded(from: BankSample.json()).qualificationNames == ["bls-d": "Attestato BLSD"])
        let without = BankSample.json(replacing: #""qualificationNames": {"bls-d": "Attestato BLSD"},"#)
        #expect(try PhraseBankFile.decoded(from: without).qualificationNames.isEmpty)
    }
}

/// One change of the sample and the field its refusal names.
struct RefusedBank: Sendable, CustomTestStringConvertible {
    let name: String
    let old: String
    let new: String
    let path: String

    var testDescription: String { name }

    init(_ name: String, _ old: String, _ new: String, at path: String) {
        self.name = name; self.old = old; self.new = new; self.path = path
    }

    static let first = #""texts": ["Primo soccorso in reparto."]"#
    static let rows = [
        RefusedBank("another schema", #""schema": 1"#, #""schema": 2"#, at: "schema"),
        RefusedBank(
            "a key of the file it does not know",
            #""part": "curated""#, #""part": "curated", "note": "x""#, at: "note"),
        RefusedBank(
            "a key of a trade it does not know",
            #""id": "nurse""#, #""id": "nurse", "core": true"#, at: "trades[0].core"),
        RefusedBank("a key of a line it does not know", first, first + #", "band": "junior""#, at: "lines[1].band"),
        RefusedBank("a part that is no layer", #""part": "curated""#, #""part": "draft""#, at: "part"),
        RefusedBank("a build of zero", #""minimumBuild": 7"#, #""minimumBuild": 0"#, at: "minimumBuild"),
        RefusedBank(
            "a build JSON does not carry exactly",
            #""minimumBuild": 7"#, #""minimumBuild": 9007199254740992"#, at: "minimumBuild"),
        RefusedBank("a line given twice", #""id": "it.shared""#, #""id": "it.nurse.r1""#, at: "lines[2].id"),
        RefusedBank("a line no trade offers", #", "it.care.r1"]"#, "]", at: "lines[3].id"),
        RefusedBank(
            "a line that is not in the file", #""it.care.r1"]"#, #""it.care.r1", "it.lost"]"#, at: "trades[1].lines"),
        RefusedBank(
            "a line twice in a trade", #""it.care.r1"]"#, #""it.care.r1", "it.shared"]"#, at: "trades[1].lines"),
        RefusedBank("a trade with no line", #"["it.shared", "it.care.r1"]"#, "[]", at: "trades[1].lines"),
        RefusedBank("a trade given twice", #""id": "home-care-worker""#, #""id": "nurse""#, at: "trades[1].id"),
        RefusedBank(
            "an occupation of two trades",
            #""occupations": []"#, #""occupations": ["\#(BankSample.nurseID)"]"#, at: "trades[1].occupations"),
        RefusedBank(
            "an occupation that is no address of ESCO",
            #""occupations": []"#, #""occupations": ["nurse"]"#, at: "trades[1].occupations"),
        RefusedBank(
            "a trade's need its qualifications leave out",
            #"["nursing-degree", "bls-d"]"#, #"["bls-d"]"#, at: "trades[0].needs"),
        RefusedBank(
            "a line's need its trade leaves out",
            #"["nursing-degree", "bls-d"]"#, #"["nursing-degree"]"#, at: "trades[0].qualifications"),
        RefusedBank(
            "a qualification given twice",
            #"["driving-licence"]"#, #"["driving-licence", "driving-licence"]"#, at: "trades[1].qualifications"),
        RefusedBank(
            "a close trade that is not in the file",
            #""closeTrade": "home-care-worker""#, #""closeTrade": "carer""#, at: "trades[0].closeTrade"),
        RefusedBank(
            "a trade close to itself",
            #""closeTrade": "home-care-worker""#, #""closeTrade": "nurse""#, at: "trades[0].closeTrade"),
        RefusedBank(
            "a close trade with a need of its own", #""qualifications": ["driving-licence"]"#,
            #""needs": "driving-licence", "qualifications": ["driving-licence"]"#, at: "trades[0].closeTrade"),
        RefusedBank(
            "a close trade of a trade open to all",
            #""occupations": []"#, #""occupations": [], "closeTrade": "nurse""#, at: "trades[1].closeTrade"),
        RefusedBank("a need written as null", #""needs": "nursing-degree""#, #""needs": null"#, at: "trades[0].needs"),
        RefusedBank(
            "an id that is no identifier", #""id": "home-care-worker""#, #""id": "Home care""#, at: "trades[1].id"),
        RefusedBank(
            "a printed name of a qualification no trade lists",
            #"{"bls-d": "#, #"{"haccp": "#, at: "qualificationNames"),
        RefusedBank("a printed name that is blank", "Attestato BLSD", " ", at: "qualificationNames"),
        RefusedBank("a printed name with an address", "Attestato BLSD", "www.blsd.it", at: "qualificationNames"),
        RefusedBank("printed names written as null", #"{"bls-d": "Attestato BLSD"}"#, "null", at: "qualificationNames"),
        RefusedBank("a file with no trade", BankSample.trades, "[]", at: "trades"),
        RefusedBank("a line's id that is none", #""id": "it.shared""#, #""id": "it shared""#, at: "lines[2].id"),
        RefusedBank(
            "an id of 65 characters", #""id": "it.shared""#, #""id": "\#(String(repeating: "a", count: 65))""#,
            at: "lines[2].id"),
        RefusedBank(
            "a qualification that is no identifier", #"["driving-licence"]"#, #"["Driving licence"]"#,
            at: "trades[1].qualifications"),
        RefusedBank("a line's need written as null", #""needs": "bls-d""#, #""needs": null"#, at: "lines[1].needs"),
        RefusedBank(
            "a woman's name the text rule refuses", #""feminine": "Infermiera""#, #""feminine": "Infermiera <b>""#,
            at: "trades[0].names"),
        RefusedBank(
            "a man's name the text rule refuses", #""masculine": "Infermiere""#, #""masculine": "Infermiere <b>""#,
            at: "trades[0].names"),
        RefusedBank("a line with no wording", first, #""texts": []"#, at: "lines[1].texts"),
        RefusedBank(
            "a line with four wordings", first, #""texts": ["Uno", "Due", "Tre", "Quattro"]"#, at: "lines[1].texts"),
        RefusedBank("a wording given twice", first, #""texts": ["Uno", "Uno"]"#, at: "lines[1].texts"),
        RefusedBank("gendered wordings left empty", first, first + #", "gendered": []"#, at: "lines[1].gendered"),
        RefusedBank(
            "a wording for a man alone", first, first + #", "gendered": [{"m": "Uno"}]"#, at: "lines[1].gendered[0].f"),
        RefusedBank(
            "a gendered wording the text rule refuses",
            first, first + #", "gendered": [{"m": "Uno", "f": "Una <b>"}]"#, at: "lines[1].gendered"),
        RefusedBank(
            "a machine translation in the curated part", first, first + #", "machine": true"#, at: "lines[1].machine"),
        RefusedBank("a source of no origin", "29-1141.00", "29-1141", at: "lines[2].source"),
        RefusedBank(
            "a name the text rule refuses",
            #""shown": "Badante""#, #""shown": "Badante www.example""#, at: "trades[1].names"),
        RefusedBank(
            "another name the text rule refuses", #"["infermieri"]"#, #"["infermieri@"]"#, at: "trades[0].names"),
    ]
}

/// A wording and whether the text rule takes it.
struct WordingRow: Sendable, CustomTestStringConvertible {
    let text: String
    let isTaken: Bool

    var testDescription: String { text.isEmpty ? "(empty)" : String(text.prefix(40)) }

    static let taken = [
        "Lavori a regola d'arte: 100%, «finito»!", "Reinigung großer Flächen",
        "Año 1º, ¿turnos?", "Travail d’équipe\u{202F}: 5 m²",
        "Gestão de ações", "C++ & C#", "Preparazione di {meals|pasto|pasti}.", String(repeating: "a", count: 300),
    ]
    static let refused = [
        "", "   ", " Uno", "Uno ", String(repeating: "a", count: 301), "e\u{301}quipe",
        "Uno\u{200B}due", "Uno\u{202E}due", "Uno\ndue",
        "Uno\tdue", "<b>Uno</b>", "Uno\\due", "`Uno`", "Привет", "nome@posta",
        "ftp://uno", "WWW.uno", "www. uno", "uno.°rg", "1.º", "scrivi a uno.it", "norma 3.4",
        "uno.{years}", "{years}.it", "Uno {", "Uno }", "{}", "{Years}", "{years|anno}",
        "Uno 😀", "\u{212B}ngstrom", "3 × 4", "3 ÷ 4",
        "{years|привет|anni}", "{years|anno|привет}",
    ]
    static let rows = taken.map { Self(text: $0, isTaken: true) } + refused.map { Self(text: $0, isTaken: false) }
}

@Suite("A file of the phrase bank")
struct PhraseBankTests {
    static func file(_ json: Data = BankSample.json()) throws -> PhraseBankFile {
        try PhraseBankFile.decoded(from: json)
    }

    static func reads(_ json: Data) -> Bool {
        do { return try !file(json).trades.isEmpty } catch { return false }
    }

    @Test("a whole file is read, its trades and lines in the order of the file")
    func readsAFile() throws {
        let file = try Self.file()
        #expect(file.market == .italy)
        #expect(file.part == .curated)
        #expect(file.minimumBuild == 7)
        #expect(file.trades.map(\.id) == ["nurse", "home-care-worker"])
        let nurse = file.trades[0]
        #expect(nurse.names.gendered == GenderedName(masculine: "Infermiere", feminine: "Infermiera"))
        #expect(nurse.occupations == [BankSample.nurseID])
        #expect(nurse.closeTrade == "home-care-worker")
        #expect(nurse.gaps == ["years"])
        let lines = nurse.lines(holding: ["nursing-degree", "bls-d"], knowing: ["years"])
        #expect(lines.map(\.id) == ["it.nurse.p1", "it.nurse.r1", "it.shared"])
        #expect(lines[0].gendered.first?.feminine == "Infermiera con {years|anno|anni} di esperienza.")
        #expect(lines[2].origin == .onet)
        #expect(!lines[2].machine)
    }

    @Test("a trade that needs a qualification offers nothing before the person's yes")
    func hidesARegulatedTrade() throws {
        let nurse = try Self.file().trades[0]
        #expect(nurse.lines(holding: [], knowing: ["years"]).isEmpty)
        #expect(nurse.lines(holding: ["bls-d"], knowing: ["years"]).isEmpty)
        #expect(nurse.lines(holding: ["nursing-degree"], knowing: ["years"]).map(\.id) == ["it.nurse.p1", "it.shared"])
    }

    @Test("a qualification this version does not know refuses no file, and its lines are never shown")
    func hidesAnUnknownQualification() throws {
        let known: Set = ["nursing-degree", "bls-d", "driving-licence"]
        // The sample names each qualification twice: where it is needed and where the trade lists it.
        let line = BankSample.text.replacingOccurrences(of: "bls-d", with: "new-card")
        let nurse = try Self.file(Data(line.utf8)).trades[0]
        #expect(nurse.lines(holding: known, knowing: ["years"]).map(\.id) == ["it.nurse.p1", "it.shared"])

        let trade = BankSample.text.replacingOccurrences(of: "nursing-degree", with: "new-card")
        #expect(try Self.file(Data(trade.utf8)).trades[0].lines(holding: known, knowing: ["years"]).isEmpty)
    }

    @Test("a line with a gap this version does not know is left out alone")
    func hidesAnUnknownGap() throws {
        let carer = try Self.file().trades[1]
        #expect(carer.lines(holding: [], knowing: ["years"]).map(\.id) == ["it.shared"])
        #expect(carer.lines(holding: [], knowing: ["meals"]).map(\.id) == ["it.shared", "it.care.r1"])
    }

    @Test("a gap of a gendered wording alone counts")
    func readsTheGapsOfGenderedWordings() throws {
        let gendered = RefusedBank.first + #", "gendered": [{"m": "Uno", "f": "Una {ward}"}]"#
        let json = BankSample.json(replacing: RefusedBank.first, with: gendered)
        #expect(try Self.file(json).trades[0].gaps == ["years", "ward"])
    }

    @Test("a file that breaks a rule is refused at its field", arguments: RefusedBank.rows)
    func refuses(row: RefusedBank) {
        let json = BankSample.json(replacing: row.old, with: row.new)
        let error = #expect(throws: FormError.self) { try Self.file(json) }
        #expect(error?.path == row.path)
    }

    @Test("a machine translation is read in the open part")
    func readsAMachineTranslation() throws {
        let json = BankSample.text.replacingOccurrences(of: #""part": "curated""#, with: #""part": "open""#)
            .replacingOccurrences(of: #""source": "29-1141.00""#, with: #""source": "29-1141.00", "machine": true"#)
        #expect(try Self.file(Data(json.utf8)).trades[1].lines(holding: [], knowing: []).map(\.machine) == [true])
    }

    @Test("the text rule", arguments: WordingRow.rows)
    func textRule(row: WordingRow) throws {
        let wording = String(decoding: try JSONEncoder().encode(row.text), as: UTF8.self)
        let json = BankSample.json(replacing: RefusedBank.first, with: #""texts": [\#(wording)]"#)
        #expect(Self.reads(json) == row.isTaken)
    }

    @Test("every allowed character is left as it is by NFC")
    func allowedTextIsNFC() throws {
        var taken = 0
        for value in UInt32(0x20)...0x24FF {
            guard let scalar = Unicode.Scalar(value) else { continue }
            let text = "a\(Character(scalar))a"
            let wording = String(decoding: try JSONEncoder().encode(text), as: UTF8.self)
            let json = BankSample.json(replacing: RefusedBank.first, with: #""texts": [\#(wording)]"#)
            guard Self.reads(json) else { continue }
            taken += 1
            let composed = text.precomposedStringWithCanonicalMapping
            #expect(Array(composed.unicodeScalars) == Array(text.unicodeScalars), "U+\(String(value, radix: 16))")
        }
        #expect(taken > 200)
    }

    @Test("a source is read as the entry of its origin, or refused", arguments: [
        ("http://data.europa.eu/esco/skill/5dbb9cf0-b226-402c-a295-2f42ef05ff8b", BankOrigin.esco),
        (BankSample.nurseID, .esco), ("47-2111.00", .onet), ("F1602", .rome), ("72200", .noc),
        ("ncs:electrician", .nationalCareers), ("ncs:3d-printing-technician", .nationalCareers),
        ("prestocv", .prestoCV), ("electrician", nil), ("f1602", nil), ("presto-cv", nil), ("prestocv.1", nil),
        (BankSample.nurseID + "0", nil), ("http://example.org/esco/skill/5dbb9cf0-b226-402c-a295-2f42ef05ff8b", nil),
        ("http://data.europa.eu/esco/skill/5DBB9CF0-b226-402c-a295-2f42ef05ff8b", nil),
        ("47-2111", nil), ("47-2111.0a", nil), ("f-1602-", nil), ("7220", nil), ("Electrician job", nil), ("", nil),
        ("ncs:", nil), ("ncs:a--b", nil), ("NCS:electrician", nil),
    ])
    func sources(source: String, origin: BankOrigin?) {
        let json = BankSample.json(replacing: "29-1141.00", with: source)
        let read: BankOrigin?
        do {
            read = try Self.file(json).trades[1].lines(holding: [], knowing: []).first?.origin
        } catch {
            read = nil
        }
        #expect(read == origin)
    }
}
