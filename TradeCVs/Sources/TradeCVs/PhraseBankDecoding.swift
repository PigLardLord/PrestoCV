import Foundation

// MARK: - Reading a file of the phrase bank

extension PhraseBankFile {
    /// Reads a file strictly: an unknown key, a missing field, another schema, a text the rule refuses or a reference
    /// that leads nowhere refuses the whole file, with the path of the field. The caller has already bounded its size.
    /// A qualification or a gap this version does not know refuses nothing: `BankTrade.lines(holding:knowing:)` hides
    /// it. A key written twice is not seen here: whoever publishes a file compares its bytes with the tool's own.
    public static func decoded(from json: Data) throws(FormError) -> PhraseBankFile {
        try strictlyDecoded(PhraseBankFile.self, from: json)
    }
}

extension PhraseBankFile.Part: Decodable {
    public init(from decoder: any Decoder) throws {
        self = try decodeChoice(Self.self, noun: "a part of the bank", from: decoder)
    }
}

extension BankLine.Section: Decodable {
    public init(from decoder: any Decoder) throws {
        self = try decodeChoice(Self.self, noun: "a section", from: decoder)
    }
}

extension PhraseBankFile: Decodable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case schema, market, part, minimumBuild, trades, lines, qualificationNames
    }

    public init(from decoder: any Decoder) throws {
        let versioned = try decoder.container(keyedBy: CodingKeys.self)
        let schema = try versioned.decode(Int.self, forKey: .schema)
        try versioned.require(schema == Self.schema, at: .schema, "schema \(schema) is not \(Self.schema)")
        let container = try decoder.strictContainer(keyedBy: CodingKeys.self)
        let part = try container.decode(Part.self, forKey: .part)
        let minimumBuild = try container.decode(Int.self, forKey: .minimumBuild)
        try container.require(Self.minimumBuilds.contains(minimumBuild), at: .minimumBuild, "the build is out of range")
        let lines = try container.decode([BankLine].self, forKey: .lines)
        let written = try container.decode([WrittenTrade].self, forKey: .trades)
        try container.require(!written.isEmpty, at: .trades, "the file has no trade")

        var linesByID: [String: BankLine] = [:]
        for (index, line) in lines.enumerated() {
            try container.require(
                linesByID.updateValue(line, forKey: line.id) == nil, at: .lines, index, "id",
                "the id is already the id of another line")
            try container.require(
                part == .open || !line.machine, at: .lines, index, "machine",
                "a curated line is not a machine translation")
        }
        try Self.check(written, in: container)
        var used: Set<String> = []
        let trades = try written.enumerated().map { index, trade in
            let listed = Set(trade.qualifications)
            return BankTrade(
                id: trade.id, names: trade.names, occupations: trade.occupations, needs: trade.needs,
                closeTrade: trade.closeTrade, qualifications: trade.qualifications,
                lines: try trade.lines.map { id in
                    guard let line = linesByID[id] else {
                        throw container.fault(
                            at: .trades, index, "lines", "\(FormError.shortened(id)) is not a line of the file")
                    }
                    try container.require(
                        line.needs.map(listed.contains) ?? true, at: .trades, index, "qualifications",
                        "the line \(id) needs a qualification the trade does not list")
                    used.insert(id)
                    return line
                })
        }
        if let index = lines.firstIndex(where: { !used.contains($0.id) }) {
            throw container.fault(at: .lines, index, "id", "no trade offers the line")
        }
        let names = try container.presentValue([String: String].self, forKey: .qualificationNames) ?? [:]
        try Self.check(names, of: trades, in: container)
        self.init(
            market: try container.decode(Market.self, forKey: .market), part: part, minimumBuild: minimumBuild,
            trades: trades, qualificationNames: names)
    }

    /// Each printed name follows the text rule and is of a qualification some trade lists.
    private static func check(
        _ names: [String: String], of trades: [BankTrade], in container: KeyedDecodingContainer<CodingKeys>
    ) throws {
        let listed = Set(trades.flatMap(\.qualifications))
        for (token, name) in names.sorted(by: { $0.key < $1.key }) {
            try container.require(
                listed.contains(token), at: .qualificationNames,
                "no trade lists the qualification \(FormError.shortened(token))")
            if let fault = BankText.fault(of: name) { throw container.fault(at: .qualificationNames, fault) }
        }
    }

    /// The rules between trades: each id and each occupation once, and a close trade that a person without the
    /// qualification can take.
    private static func check(_ trades: [WrittenTrade], in container: KeyedDecodingContainer<CodingKeys>) throws {
        var byID: [String: WrittenTrade] = [:]
        var occupations: Set<String> = []
        for (index, trade) in trades.enumerated() {
            try container.require(
                byID.updateValue(trade, forKey: trade.id) == nil, at: .trades, index, "id",
                "the id is already the id of another trade")
            try container.require(
                trade.occupations.allSatisfy { occupations.insert($0).inserted }, at: .trades, index, "occupations",
                "an occupation is given twice in the file")
        }
        for (index, trade) in trades.enumerated() {
            guard let close = trade.closeTrade else { continue }
            guard let target = byID[close] else {
                throw container.fault(
                    at: .trades, index, "closeTrade", "\(FormError.shortened(close)) is not a trade of the file")
            }
            try container.require(
                close != trade.id, at: .trades, index, "closeTrade", "a trade is not close to itself")
            try container.require(
                target.needs == nil, at: .trades, index, "closeTrade", "the close trade has a need of its own")
        }
    }
}

/// A trade as the file writes it, with the ids of its lines.
private struct WrittenTrade: Decodable {
    let id: String
    let names: TradeNames
    let occupations: [String]
    let needs: String?
    let closeTrade: String?
    let qualifications: [String]
    let lines: [String]

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, names, occupations, needs, closeTrade, qualifications, lines
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.strictContainer(keyedBy: CodingKeys.self)
        id = try container.identifier(forKey: .id)
        names = try container.decode(TradeNames.self, forKey: .names)
        let gendered = names.gendered.map { [$0.masculine, $0.feminine] } ?? []
        for name in [names.shown] + gendered + names.aliases {
            if let fault = BankText.fault(of: name) { throw container.fault(at: .names, fault) }
        }
        occupations = try container.decode([String].self, forKey: .occupations)
        try container.require(
            occupations.allSatisfy(BankOrigin.isOccupation), at: .occupations, "an occupation is no address of ESCO")
        needs = try container.identifierIfPresent(forKey: .needs)
        closeTrade = try container.identifierIfPresent(forKey: .closeTrade)
        qualifications = try container.decode([String].self, forKey: .qualifications)
        try container.require(
            qualifications.allSatisfy(BankText.isIdentifier), at: .qualifications, "a qualification is no identifier")
        try container.require(
            Set(qualifications).count == qualifications.count, at: .qualifications, "a qualification is given twice")
        try container.require(
            needs.map(qualifications.contains) ?? true, at: .needs, "the trade does not list the qualification")
        try container.require(closeTrade == nil || needs != nil, at: .closeTrade, "a close trade asks for a need")
        lines = try container.decode([String].self, forKey: .lines)
        try container.require(!lines.isEmpty, at: .lines, "the trade has no line")
        try container.require(Set(lines).count == lines.count, at: .lines, "a line is given twice")
    }
}

extension BankLine: Decodable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, section, texts, gendered, needs, machine, source
    }

    /// The most wordings of one kind in a line.
    static let maximumWordings = 3

    /// `gendered`, `needs` and `machine` may be left out.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.strictContainer(keyedBy: CodingKeys.self)
        let texts = try container.decode([String].self, forKey: .texts)
        let pairs = try container.presentValue([WrittenPair].self, forKey: .gendered)?.map(\.pair)
        for (key, count) in [(CodingKeys.texts, texts.count), (.gendered, pairs?.count ?? 1)] {
            try container.require(
                (1...Self.maximumWordings).contains(count), at: key,
                "a line has one to \(Self.maximumWordings) wordings")
        }
        try container.require(Set(texts).count == texts.count, at: .texts, "a wording is given twice")
        let genderedTexts = (pairs ?? []).flatMap { [$0.masculine, $0.feminine] }
        for (key, wordings) in [(CodingKeys.texts, texts), (.gendered, genderedTexts)] {
            for wording in wordings {
                if let fault = BankText.fault(ofWording: wording) { throw container.fault(at: key, fault) }
            }
        }
        let source = try container.decode(String.self, forKey: .source)
        guard let origin = BankOrigin(source: source) else {
            throw container.fault(at: .source, "\(FormError.shortened(source)) is an entry of no origin of the bank")
        }
        self.init(
            id: try container.identifier(forKey: .id), section: try container.decode(Section.self, forKey: .section),
            texts: texts, gendered: pairs ?? [], needs: try container.identifierIfPresent(forKey: .needs),
            machine: try container.presentValue(Bool.self, forKey: .machine) ?? false, origin: origin, source: source)
    }
}

/// A wording for a man and for a woman, as the file writes it.
private struct WrittenPair: Decodable {
    let pair: GenderedName

    enum CodingKeys: String, CodingKey, CaseIterable {
        case masculine = "m", feminine = "f"
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.strictContainer(keyedBy: CodingKeys.self)
        pair = GenderedName(
            masculine: try container.decode(String.self, forKey: .masculine),
            feminine: try container.decode(String.self, forKey: .feminine))
    }
}

// MARK: - Refusals with their place

private extension KeyedDecodingContainer {
    /// A refusal at a field.
    func fault(at key: Key, _ reason: String) -> DecodingError {
        .dataCorrupted(DecodingError.Context(codingPath: codingPath + [key], debugDescription: reason))
    }

    /// A refusal at a field of one element of a list.
    func fault(at key: Key, _ index: Int, _ field: String, _ reason: String) -> DecodingError {
        let path: [any CodingKey] = codingPath + [key, AnyKey(index: index), AnyKey(stringValue: field)]
        return .dataCorrupted(DecodingError.Context(codingPath: path, debugDescription: reason))
    }

    func require(_ holds: Bool, at key: Key, _ reason: String) throws {
        guard holds else { throw fault(at: key, reason) }
    }

    func require(_ holds: Bool, at key: Key, _ index: Int, _ field: String, _ reason: String) throws {
        guard holds else { throw fault(at: key, index, field, reason) }
    }

    /// A value that may be left out, but is never written as null.
    func presentValue<Value: Decodable>(_ type: Value.Type, forKey key: Key) throws -> Value? {
        contains(key) ? try decode(type, forKey: key) : nil
    }

    func identifier(forKey key: Key) throws -> String {
        let value = try decode(String.self, forKey: key)
        try require(BankText.isIdentifier(value), at: key, "\(FormError.shortened(value)) is not an identifier")
        return value
    }

    func identifierIfPresent(forKey key: Key) throws -> String? {
        contains(key) ? try identifier(forKey: key) : nil
    }
}
