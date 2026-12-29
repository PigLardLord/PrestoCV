import Foundation
import Testing
import TradeCVs

@Suite("Phrase bank - the written form and the changes")
struct PhraseBankWritingTests {
    /// Every field a file may have, with the lines in another order than the trades offer them.
    private let source = """
        { "lines": [
            {"id": "l2", "section": "skill", "texts": ["Uso di \\"mole\\""], "source": "prestocv", "machine": false},
            {"source": "prestocv", "id": "l1", "section": "duty", "needs": "ticket",
             "texts": ["Lavoro per {years|anno|anni}", "Perch\\u00e9 s\\u00ec"],
             "gendered": [{"f": "Cuoca", "m": "Cuoco"}]} ],
          "trades": [
            {"id": "cook", "names": {"aliases": ["chef"], "shown": "Cuoco/a", "feminine": "Cuoca", "masculine": "Cuoco"},
             "occupations": ["http://data.europa.eu/esco/occupation/05f321f8-055b-407d-bf19-e0ddabda56b7"],
             "needs": "ticket", "closeTrade": "aid", "qualifications": ["ticket", "haccp"], "lines": ["l1", "l2"]},
            {"id": "aid", "names": {"shown": "Aiuto", "aliases": []}, "occupations": [], "qualifications": [],
             "lines": ["l2"]} ],
          "minimumBuild": 7, "part": "curated", "qualificationNames": {"ticket": "Patentino", "haccp": "HACCP"},
          "market": "it-IT", "schema": 1 }
        """

    /// Written by hand: the bytes are signed, so a change of them is a decision.
    private let written = """
        {"schema":1,"market":"it-IT","part":"curated","minimumBuild":7,"trades":[\
        {"id":"cook","names":{"shown":"Cuoco/a","masculine":"Cuoco","feminine":"Cuoca","aliases":["chef"]},\
        "occupations":["http://data.europa.eu/esco/occupation/05f321f8-055b-407d-bf19-e0ddabda56b7"],\
        "needs":"ticket","closeTrade":"aid","qualifications":["ticket","haccp"],"lines":["l1","l2"]},\
        {"id":"aid","names":{"shown":"Aiuto","aliases":[]},"occupations":[],"qualifications":[],"lines":["l2"]}],\
        "qualificationNames":{"haccp":"HACCP","ticket":"Patentino"},\
        "lines":[{"id":"l1","section":"duty","texts":["Lavoro per {years|anno|anni}","Perché sì"],\
        "gendered":[{"m":"Cuoco","f":"Cuoca"}],"needs":"ticket","source":"prestocv"},\
        {"id":"l2","section":"skill","texts":["Uso di \\"mole\\""],"source":"prestocv"}]}
        """

    @Test("A file has one written form, which reads back as the same file")
    func writtenForm() throws {
        let file = try PhraseBankFile.decoded(from: Data(source.utf8))
        #expect(String(decoding: file.written(), as: UTF8.self) == written)
        let again = try PhraseBankFile.decoded(from: file.written())
        #expect(again == file)
        #expect(again.written() == file.written())
    }

    /// A new field of the file needs its place in `written()` and in `PhraseBankChanges`: without them a publication
    /// would lose it, or change it with nothing in the report. Then it is added here, and to
    /// `changedFields` in the tests of the app that signs.
    @Test("Every field of a file is one that the written form and the changes know")
    func everyField() throws {
        let file = try PhraseBankFile.decoded(from: Data(source.utf8)), trade = try #require(file.trades.first)
        func fields(_ value: Any) -> [String] { Mirror(reflecting: value).children.compactMap(\.label).sorted() }
        #expect(fields(file) == ["market", "minimumBuild", "part", "qualificationNames", "trades"])
        #expect(fields(trade)
            == ["closeTrade", "id", "lines", "names", "needs", "occupations", "qualifications"])
        #expect(fields(try #require(file.lines.first))
            == ["gendered", "id", "machine", "needs", "origin", "section", "source", "texts"])
    }

    @Test("A machine translation says so in the written form")
    func machine() throws {
        let open = source.replacingOccurrences(of: "\"machine\": false", with: "\"machine\": true")
            .replacingOccurrences(of: "\"curated\"", with: "\"open\"")
        let file = try PhraseBankFile.decoded(from: Data(open.utf8))
        let text = String(decoding: file.written(), as: UTF8.self)
        #expect(text.contains(#""texts":["Uso di \"mole\""],"machine":true,"source""#))
        #expect(try PhraseBankFile.decoded(from: file.written()) == file)
    }

    @Test("A text is written with only the escapes that JSON asks for")
    func strings() {
        #expect(BankJSON.string("a/\"\\\n\u{1}é\u{202F}") == "\"a/\\\"\\\\\\n\\u0001é\u{202F}\"")
    }

    // MARK: Changes

    private func file(_ lines: [(id: String, text: String)], trade: String = "cook", name: String = "Cuoco/a") throws
        -> PhraseBankFile {
        let ids = lines.map { "\"\($0.id)\"" }.joined(separator: ",")
        let table = lines.map {
            "{\"id\":\"\($0.id)\",\"section\":\"duty\",\"texts\":[\"\($0.text)\"],\"source\":\"prestocv\"}"
        }.joined(separator: ",")
        return try PhraseBankFile.decoded(from: Data("""
            {"schema":1,"market":"it-IT","part":"curated","minimumBuild":7,"trades":[{"id":"\(trade)",
             "names":{"shown":"\(name)","aliases":[]},"occupations":[],"qualifications":[],"lines":[\(ids)]}],
             "lines":[\(table)]}
            """.utf8))
    }

    @Test("Lines are added, changed and removed by their id")
    func lineChanges() throws {
        let old = try file([("l1", "Uno"), ("l2", "Due"), ("l3", "Tre")])
        let new = try file([("l4", "Quattro"), ("l2", "Due volte"), ("l1", "Uno")])
        let changes = PhraseBankChanges(from: old, to: new)
        #expect(changes.added.map(\.id) == ["l4"])
        #expect(changes.changed.map(\.old.texts) == [["Due"]])
        #expect(changes.changed.map(\.new.texts) == [["Due volte"]])
        #expect(changes.removed.map(\.id) == ["l3"])
        #expect(changes.changedTrades.map(\.id) == ["cook"])
        let trade = try #require(changes.changedTrades.first)
        #expect(trade.fields == [.lines])
        #expect(trade.addedLines == ["l4"] && trade.removedLines == ["l3"])
        #expect(trade.lineOrder?.old == ["l1", "l2"] && trade.lineOrder?.new == ["l2", "l1"])
        #expect(trade.old == old.trades.first && trade.new == new.trades.first)
    }

    @Test("The words of a line change no trade, and a name or the order of the lines does")
    func tradeChanges() throws {
        let old = try file([("l1", "Uno"), ("l2", "Due")])
        #expect(PhraseBankChanges(from: old, to: try file([("l1", "Una"), ("l2", "Due")])).changedTrades.isEmpty)
        let renamed = PhraseBankChanges(from: old, to: try file([("l1", "Uno"), ("l2", "Due")], name: "Cuochi"))
        #expect(renamed.changedTrades.map(\.fields) == [[.names]])
        #expect(renamed.changed.isEmpty)
        #expect(renamed.changedTrades.map(\.old.names.shown) == ["Cuoco/a"])
        #expect(renamed.changedTrades.map(\.new.names.shown) == ["Cuochi"])
        let turned = PhraseBankChanges(from: old, to: try file([("l2", "Due"), ("l1", "Uno")]))
        #expect(turned.changedTrades.map(\.fields) == [[.lines]])
        #expect(turned.tradeOrder == nil)
        let other = PhraseBankChanges(from: old, to: try file([("l1", "Uno"), ("l2", "Due")], trade: "chef"))
        #expect(other.addedTrades.map(\.trade.id) == ["chef"] && other.addedTrades.map(\.place) == [1])
        #expect(other.removedTrades == old.trades)
    }

    @Test("From no file everything is added, and to none everything is removed")
    func nothing() throws {
        let one = try file([("l1", "Uno")])
        let first = PhraseBankChanges(from: nil, to: one), last = PhraseBankChanges(from: one, to: nil)
        #expect(first.added.map(\.id) == ["l1"] && first.removed.isEmpty)
        #expect(first.addedTrades.map(\.trade) == one.trades)
        #expect(last.removed.map(\.id) == ["l1"] && last.removedTrades == one.trades && last.added.isEmpty)
        #expect(PhraseBankChanges(from: one, to: one) == PhraseBankChanges(from: nil, to: nil))
    }
}
