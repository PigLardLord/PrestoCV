import Foundation
import Testing
import TradeCVs

@Suite("What a person is offered from the bank")
struct BankOfferTests {
    /// The offer of the sample file to a person of `trade`.
    private func offer(
        _ trade: String, gender: Gender? = nil, holding flags: Set<String> = [], slots: [String: String] = [:],
        seed: String = "a", knowing gaps: Set<String> = ["years", "meals"],
        files: [PhraseBankFile]? = nil
    ) throws -> BankOffer? {
        let answers = TradeAnswers(
            trade: trade, gender: gender, band: nil, slots: slots, flags: flags, roles: [], employerTypes: [],
            goals: [], qualities: [])
        return try (files ?? [.decoded(from: BankSample.json())]).offer(to: answers, seed: seed, knowing: gaps)
    }

    /// The open part of the same market: the nurse under another id, the close trade, and a trade of its own.
    private func open() throws -> PhraseBankFile {
        try .decoded(from: Data("""
            {"schema": 1, "market": "it-IT", "part": "open", "minimumBuild": 7,
             "trades": [
              {"id": "esco.nurse", "names": {"shown": "Infermiere generico", "aliases": []},
               "occupations": ["\(BankSample.nurseID)"], "qualifications": [], "lines": ["open.nurse", "it.shared"]},
              {"id": "home-care-worker", "names": {"shown": "Badante", "aliases": []}, "occupations": [],
               "qualifications": [], "lines": ["open.care"]},
              {"id": "florist", "names": {"shown": "Fiorista", "aliases": []}, "occupations": [],
               "qualifications": [], "lines": ["open.florist"]}],
             "lines": [
              {"id": "open.nurse", "section": "duty", "texts": ["Rilevazione dei parametri vitali."],
               "source": "29-1141.00"},
              {"id": "it.shared", "section": "skill", "texts": ["Ascoltare il paziente"], "source": "29-1141.00"},
              {"id": "open.care", "section": "duty", "texts": ["Compagnia alla persona."], "source": "31-1122.00"},
              {"id": "open.florist", "section": "duty", "texts": ["Composizione di mazzi."],
               "source": "27-1023.00"}]}
            """.utf8))
    }

    @Test("the curated lines come first, in whatever order the parts are given, and a line of both is offered once")
    func parts() throws {
        let curated = try PhraseBankFile.decoded(from: BankSample.json())
        for files in try [[curated, open()], [open(), curated]] {
            let offer = try #require(try offer("nurse", holding: ["nursing-degree"], files: files))
            #expect(offer.trade.id == "nurse")
            #expect(offer.lines.map(\.line.id) == ["it.nurse.p1", "it.shared", "open.nurse"])
            #expect(offer.lines.map(\.part) == [.curated, .curated, .open])
        }
    }

    @Test("a trade of the open part that shares an occupation with a curated one asks for its qualification too")
    func sameOccupation() throws {
        let files = [try PhraseBankFile.decoded(from: BankSample.json()), try open()]
        let held = try #require(try offer("esco.nurse", holding: ["nursing-degree"], files: files))
        #expect(held.trade.id == "nurse")
        #expect(held.lines.map(\.line.id) == ["it.nurse.p1", "it.shared", "open.nurse"])
        let without = try #require(try offer("esco.nurse", files: files))
        #expect(without.missing == "nursing-degree")
        #expect(without.trade.id == "home-care-worker")
        #expect(without.lines.map(\.line.id) == ["it.shared", "it.care.r1", "open.care"])
    }

    @Test("without the qualification and a close trade, the open part offers nothing either")
    func noCloseTradeInAnyPart() throws {
        let alone = try PhraseBankFile.decoded(
            from: BankSample.json(replacing: #" "closeTrade": "home-care-worker","#, with: ""))
        let offer = try #require(try offer("nurse", files: [alone, open()]))
        #expect(offer.missing == "nursing-degree")
        #expect(offer.lines.isEmpty)
    }

    @Test("a trade only the open part has is offered, and no file offers nothing")
    func openOnly() throws {
        let files = [try PhraseBankFile.decoded(from: BankSample.json()), try open()]
        #expect(try offer("florist", files: files)?.lines.map(\.line.id) == ["open.florist"])
        #expect(try offer("nurse", files: []) == nil)
    }

    @Test("a line that joins the bank changes neither the wording nor the order of the others")
    func aNewLine() throws {
        let fewer = try PhraseBankFile.decoded(from: BankSample.json())
        let more = try PhraseBankFile.decoded(from: Data(
            BankSample.text
                .replacingOccurrences(of: #""lines": ["it.nurse.p1","#, with: #""lines": ["it.new", "it.nurse.p1","#)
                .replacingOccurrences(of: #"{"id": "it.nurse.p1","#, with: #"""
                    {"id": "it.new", "section": "duty", "texts": ["Turni di notte."], "source": "prestocv"},
                    {"id": "it.nurse.p1",
                    """#).utf8))
        for seed in 0..<20 {
            let before = try #require(try offer("nurse", holding: ["nursing-degree"], seed: "\(seed)", files: [fewer]))
            let after = try #require(try offer("nurse", holding: ["nursing-degree"], seed: "\(seed)", files: [more]))
            #expect(after.lines.map(\.line.id) == ["it.new", "it.nurse.p1", "it.shared"])
            #expect(Array(after.lines.dropFirst()) == before.lines)
        }
    }

    @Test("a trade the bank does not have has no offer")
    func unknownTrade() throws {
        #expect(try offer("cook") == nil)
    }

    @Test("who holds the trade's qualification is offered its lines in their order, but the one that needs another")
    func ownTrade() throws {
        let offer = try #require(try offer("nurse", holding: ["nursing-degree"]))
        #expect(offer.trade.id == "nurse")
        #expect(offer.missing == nil)
        #expect(offer.lines.map(\.line.id) == ["it.nurse.p1", "it.shared"])
        let both = try #require(try self.offer("nurse", holding: ["nursing-degree", "bls-d"]))
        #expect(both.lines.map(\.line.id) == ["it.nurse.p1", "it.nurse.r1", "it.shared"])
    }

    @Test("who does not hold it is offered the close trade's lines, and is told what is missing")
    func closeTrade() throws {
        let offer = try #require(try offer("nurse", holding: ["bls-d"]))
        #expect(offer.trade.id == "home-care-worker")
        #expect(offer.missing == "nursing-degree")
        #expect(offer.lines.map(\.line.id) == ["it.shared", "it.care.r1"])
    }

    @Test("what the person said of the trade they picked, such as its years, is no answer in the close trade's lines")
    func closeTradeAnswers() throws {
        let offer = try #require(try offer("nurse", slots: ["years": "6", "meals": "tre pasti"]))
        let duty = try #require(offer.lines.last)
        #expect(duty.line.id == "it.care.r1")
        #expect(duty.filled.pieces.contains(.gap(.plain("meals"))))
    }

    @Test("with no close trade, who does not hold it is offered no line")
    func noCloseTrade() throws {
        let alone = try PhraseBankFile.decoded(
            from: BankSample.json(replacing: #" "closeTrade": "home-care-worker","#, with: ""))
        let offer = try #require(try offer("nurse", files: [alone]))
        #expect(offer.trade.id == "nurse")
        #expect(offer.missing == "nursing-degree")
        #expect(offer.lines.isEmpty)
    }

    @Test("a line holds the person's answer, or the gap that waits for it")
    func gaps() throws {
        let slot = FilledLine.Slot.plain("meals")
        let words: [FilledLine.Piece] = [.text("Preparazione di "), .gap(slot), .text(" al giorno.")]
        let empty = try #require(try offer("home-care-worker"))
        #expect(empty.lines.last?.filled.pieces == words)
        let answered = try #require(try offer("home-care-worker", slots: ["meals": "tre pasti"]))
        #expect(answered.lines.last?.filled.text == "Preparazione di tre pasti al giorno.")
    }

    @Test("a line with a gap the app cannot ask for is not offered")
    func unknownGap() throws {
        let offer = try #require(try offer("home-care-worker", knowing: ["years"]))
        #expect(offer.lines.map(\.line.id) == ["it.shared"])
    }

    @Test("a line that counts the years is not offered to who has none, whatever the wording", arguments: [
        ("0", false), ("00", false), (" 0 ", false), ("1", true), ("10", true), ("", true),
    ])
    func noYears(_ years: String, _ isOffered: Bool) throws {
        let ids = isOffered ? ["it.nurse.p1", "it.shared"] : ["it.shared"]
        for gender in [Gender?.none, .masculine, .feminine] {
            let offer = try #require(
                try offer("nurse", gender: gender, holding: ["nursing-degree"], slots: ["years": years]))
            #expect(offer.lines.map(\.line.id) == ids)
        }
    }

    @Test("a line with one wording that counts is hidden from who has no years for every seed, not for some")
    func noYearsInOneWording() throws {
        let mixed = try PhraseBankFile.decoded(from: BankSample.json(
            replacing: "In reparto da {years|anno|anni}.", with: "Esperienza in reparto."))
        for seed in 0..<20 {
            let offer = try #require(try offer(
                "nurse", holding: ["nursing-degree"], slots: ["years": "0"], seed: "\(seed)", files: [mixed]))
            #expect(offer.lines.map(\.line.id) == ["it.shared"])
        }
    }

    @Test("a line that counts only in its gendered wordings is hidden from every gender")
    func noYearsInAGenderedWording() throws {
        let texts = #"["{years|anno|anni} di esperienza in reparto.","#
        let gendered = try PhraseBankFile.decoded(from: Data(BankSample.text
            .replacingOccurrences(of: texts, with: #"["Lavoro in reparto.","#)
            .replacingOccurrences(of: "In reparto da {years|anno|anni}.", with: "Esperienza in reparto.").utf8))
        for gender in [Gender?.none, .masculine, .feminine] {
            let offer = try #require(try offer(
                "nurse", gender: gender, holding: ["nursing-degree"], slots: ["years": "0"], files: [gendered]))
            #expect(offer.lines.map(\.line.id) == ["it.shared"])
        }
    }

    @Test("no years in the trade they picked hides no line of its close trade, which asks for its own")
    func noYearsAndTheCloseTrade() throws {
        let counting = try PhraseBankFile.decoded(from: BankSample.json(
            replacing: "Preparazione di {meals} al giorno.", with: "Assistenza da {years|anno|anni}."))
        let offer = try #require(try offer("nurse", slots: ["years": "0"], files: [counting]))
        #expect(offer.lines.map(\.line.id) == ["it.shared", "it.care.r1"])
        #expect(offer.lines.last?.filled.pieces.contains(.gap(.counted("years", one: "anno", other: "anni"))) == true)
    }

    @Test("a line the curated part hides for its zero does not come back from the open part")
    func noYearsInOnePart() throws {
        let curated = try PhraseBankFile.decoded(from: BankSample.json())
        let open = try PhraseBankFile.decoded(from: Data("""
            {"schema": 1, "market": "it-IT", "part": "open", "minimumBuild": 7,
             "trades": [{"id": "nurse", "names": {"shown": "Infermiere", "aliases": []}, "occupations": [],
               "qualifications": [], "lines": ["it.nurse.p1"]}],
             "lines": [{"id": "it.nurse.p1", "section": "profile", "texts": ["Lavoro in reparto."],
               "source": "29-1141.00"}]}
            """.utf8))
        let offer = try #require(try offer(
            "nurse", holding: ["nursing-degree"], slots: ["years": "0"], files: [curated, open]))
        #expect(offer.lines.map(\.line.id) == ["it.shared"])
    }

    @Test("a zero hides only the lines that count it: a slot printed as given keeps its line")
    func zeroInAPlainSlot() throws {
        let offer = try #require(try offer("home-care-worker", slots: ["years": "0", "meals": "0"]))
        #expect(offer.lines.map(\.line.id) == ["it.shared", "it.care.r1"])
    }

    @Test("who gave a gender reads the line in it, and who gave none a neutral one", arguments: [
        (Gender?.some(.feminine), ["Infermiera con 6 anni di esperienza."]),
        (.some(.masculine), ["Infermiere con 6 anni di esperienza."]),
        (nil, ["6 anni di esperienza in reparto.", "In reparto da 6 anni."]),
    ])
    func gender(_ gender: Gender?, _ wordings: [String]) throws {
        let offer = try #require(try offer("nurse", gender: gender, holding: ["nursing-degree"], slots: ["years": "6"]))
        #expect(wordings.contains(try #require(offer.lines.first).filled.text))
    }

    @Test("the seed picks the wording: the same for one CV, not the same for all")
    func seed() throws {
        let texts = try (0..<20).map { seed in
            let offers = try (0..<2).map { _ in try offer("nurse", holding: ["nursing-degree"], seed: "\(seed)") }
            #expect(offers[0] == offers[1])
            return try #require(offers[0]?.lines.first).filled.wording
        }
        #expect(Set(texts) == [0, 1])
    }
}

/// A trade of a small file, with one line of its own named after it and the lines it shares.
private struct SmallTrade {
    var id: String
    var occupations: [String] = []
    var needs: String?
    var closeTrade: String?
}

/// What the law reserves to who holds a qualification never reaches anyone else, whatever the two parts of a market
/// say of one trade: a part written apart from the other may leave the need out.
@Suite("A regulated trade's lines and who may not do the trade")
struct RegulatedOfferTests {
    private func file(_ part: String, _ trades: [SmallTrade], sharedNeed: String? = nil) throws -> PhraseBankFile {
        let listed = trades.map { trade in
            let needs = trade.needs.map { #""needs": "\#($0)", "# } ?? ""
            let close = trade.closeTrade.map { #""closeTrade": "\#($0)", "# } ?? ""
            let addresses = trade.occupations.map { #""http://data.europa.eu/esco/occupation/\#($0)""# }
            let held = Set([trade.needs, sharedNeed].compactMap { $0 }).sorted().map { #""\#($0)""# }
            return """
                {"id": "\(trade.id)", "names": {"shown": "Mestiere", "aliases": []}, \(needs)\(close)
                 "occupations": [\(addresses.joined(separator: ", "))],
                 "qualifications": [\(held.joined(separator: ", "))], "lines": ["\(part).\(trade.id)", "shared"]}
                """
        }
        let need = sharedNeed.map { #""needs": "\#($0)", "# } ?? ""
        let lines = trades.map { ("\(part).\($0.id)", "") } + [("shared", need)]
        let written = lines.map { id, need in
            #"{"id": "\#(id)", "section": "duty", "texts": ["Lavoro."], \#(need)"source": "29-1141.00"}"#
        }
        return try .decoded(from: Data("""
            {"schema": 1, "market": "it-IT", "part": "\(part)", "minimumBuild": 1,
             "trades": [\(listed.joined(separator: ",\n"))], "lines": [\(written.joined(separator: ",\n"))]}
            """.utf8))
    }

    private func offer(
        _ trade: String, holding flags: Set<String> = [], _ files: [PhraseBankFile]
    ) throws -> BankOffer {
        let answers = TradeAnswers(
            trade: trade, gender: nil, band: nil, slots: [:], flags: flags, roles: [], employerTypes: [], goals: [],
            qualities: [])
        return try #require(files.offer(to: answers, seed: "a", knowing: []))
    }

    private static let nurse = "5dbb9cf0-b226-402c-a295-2f42ef05ff8b"
    private static let care = "6dbb9cf0-b226-402c-a295-2f42ef05ff8b"
    private let curated = [
        SmallTrade(id: "nurse", occupations: [nurse], needs: "degree", closeTrade: "care"),
        SmallTrade(id: "care", occupations: [care]),
    ]

    @Test("an open trade that is both the regulated one and its close trade is not offered without it", arguments: [
        "nurse", "care",
    ])
    func overlapping(_ picked: String) throws {
        let open = try file("open", [SmallTrade(id: "both", occupations: [Self.nurse, Self.care])])
        let files = [try file("curated", curated), open]
        #expect(try offer(picked, files).lines.map(\.line.id) == ["curated.care", "shared"])
        #expect(try offer("nurse", holding: ["degree"], files).lines.map(\.line.id)
            == ["curated.nurse", "shared", "open.both"])
    }

    @Test("a close trade that needs a qualification in the other part offers nothing without it")
    func regulatedCloseTrade() throws {
        let open = try file("open", [SmallTrade(id: "aide", occupations: [Self.care], needs: "aide-course")])
        let files = [try file("curated", curated), open]
        let without = try offer("nurse", files)
        #expect(without.missing == "degree")
        #expect(without.lines.isEmpty)
        #expect(try offer("nurse", holding: ["aide-course"], files).lines.map(\.line.id)
            == ["curated.care", "shared", "open.aide"])
    }

    @Test("without a close trade nothing is offered, not even another trade the picked one is part of")
    func noCloseTradeForAnOverlappingOne() throws {
        let care = SmallTrade(id: "care", occupations: [Self.care])
        let nurse = SmallTrade(id: "nurse", occupations: [Self.nurse], needs: "degree")
        let both = SmallTrade(id: "both", occupations: [Self.nurse, Self.care])
        let offer = try offer("both", [file("curated", [care, nurse]), file("open", [both])])
        #expect(offer.missing == "degree")
        #expect(offer.lines.isEmpty)
    }

    @Test("a line that needs a qualification in one part is hidden without it in both")
    func neededLine() throws {
        let trade = [SmallTrade(id: "care", occupations: [Self.care])]
        let files = [try file("curated", trade, sharedNeed: "first-aid"), try file("open", trade)]
        #expect(try offer("care", files).lines.map(\.line.id) == ["curated.care", "open.care"])
        #expect(try offer("care", holding: ["first-aid"], files).lines.map(\.line.id)
            == ["curated.care", "shared", "open.care"])
    }

    @Test("the close trade is the one of the trade whose qualification is missing")
    func closeTradeOfTheMissingNeed() throws {
        let open = try file("open", [
            SmallTrade(id: "nurse", needs: "register", closeTrade: "orderly"), SmallTrade(id: "orderly"),
        ])
        let offer = try offer("nurse", holding: ["degree"], [file("curated", curated), open])
        #expect(offer.missing == "register")
        #expect(offer.trade.id == "orderly")
    }
}
