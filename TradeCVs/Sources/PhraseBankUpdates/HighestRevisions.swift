// MARK: - The revisions already given

/// The highest revision of each market and part among the files given to it. The publishing tool and the app that signs
/// both hold a file to it (ADR 0048, section 2): a revision never names other bytes, so what was withdrawn comes back
/// only under a higher one, though the last manifest no longer shows the one it had.
public struct HighestRevisions: Sendable, Equatable {
    /// By `BankEntry.place`.
    private var highest: [String: Int] = [:]

    public init(of entries: [BankEntry] = []) { add(entries) }

    public mutating func add(_ entries: [BankEntry]) {
        for entry in entries { highest[entry.place] = max(entry.revision, highest[entry.place] ?? 0) }
    }

    /// The revision that a new file of a market and part takes; 1 when it had none.
    public func next(_ market: String, _ part: String) -> Int {
        (highest[BankEntry.place(market, part)] ?? 0) + 1
    }

    /// Whether the entry's revision was reached: a file that is new may not have it.
    public func reaches(_ entry: BankEntry) -> Bool { entry.revision < next(entry.market, entry.part) }
}

// MARK: - Its stored form

/// An object with a revision for each `<market>/<part>`, held to the rules of an entry.
extension HighestRevisions: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        highest = try container.decode([String: Int].self)
        guard highest.allSatisfy({ BankEntry.isPlace($0.key) && BankLimits.numbers.contains($0.value) }) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "no revision of a market and part")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(highest)
    }
}
