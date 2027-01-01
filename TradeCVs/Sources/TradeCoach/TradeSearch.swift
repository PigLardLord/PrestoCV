import TradeCVs

// MARK: - The list of trades and its search

/// A trade of the list the person picks from: its id, spelled as `TradeCV.trade`, and its names.
public struct TradeEntry: Sendable, Equatable {
    public let trade: String
    public let names: TradeNames
    /// Whether the trade has curated lines: these are the common trades, shown before anything is typed.
    public let isCurated: Bool
    /// The legal qualifications to ask for right after the trade is picked; empty for a trade open to all. Which lines a
    /// person without one is offered is said by `offer(to:seed:knowing:)` alone.
    public let needs: [String]
    /// Every legal qualification the coach asks about for the trade: those it needs, then the others its files name.
    public let qualifications: [String]
    /// The trade whose lines a person without what this one needs is offered; nil when it has none.
    public let close: CloseTrade?
    /// How the CV writes a qualification the person holds, by its token, for those of the trade and of its close trade
    /// that the files name (`PhraseBankFile.qualificationNames`).
    public let qualificationNames: [String: String]

    public init(
        trade: String, names: TradeNames, isCurated: Bool = false, needs: [String] = [], qualifications: [String] = [],
        close: CloseTrade? = nil, qualificationNames: [String: String] = [:]
    ) {
        self.trade = trade
        self.names = names
        self.isCurated = isCurated
        self.needs = needs
        self.qualifications = (needs + qualifications).uniqued
        self.close = close
        self.qualificationNames = qualificationNames
    }

    /// The entry of a trade's form.
    public init(_ form: TradeCV) {
        self.init(trade: form.trade, names: form.names)
    }

    /// The names of the trade itself: the shown one, and those for a man and for a woman.
    var ownNames: [String] {
        [names.shown] + [names.gendered?.masculine, names.gendered?.feminine].compactMap { $0 }
    }
}

/// The close trade of one that needs a qualification (`BankTrade.closeTrade`), for the person who does not hold it.
public struct CloseTrade: Sendable, Equatable {
    /// Its names, for the job the CV may name; nil when it cannot be named before the answers: another file reserves it
    /// too, or the trade's needs lead to different close trades.
    public let names: TradeNames?
    /// Every legal qualification the coach asks about for the close trade.
    public let qualifications: [String]

    public init(names: TradeNames?, qualifications: [String] = []) {
        self.names = names
        self.qualifications = qualifications
    }

    /// The close trade that the needs of a trade lead to, one place for each need, nil for a need with none.
    init?(_ entries: [TradeEntry?]) {
        let found = entries.compactMap { $0 }
        guard let first = found.first else { return nil }
        let isOne = found.count == entries.count && found.allSatisfy { $0.trade == first.trade }
        self.init(
            names: isOne && first.needs.isEmpty ? first.names : nil,
            qualifications: found.flatMap(\.qualifications).uniqued)
    }
}

extension Sequence<PhraseBankFile> {
    /// The names of the qualifications, by token, as a CV prints them: one that two files name keeps the curated
    /// one's words.
    public var qualificationNames: [String: String] {
        PhraseBankFile.Part.allCases.flatMap { part in filter { $0.part == part } }
            .reduce(into: [:]) { names, file in names.merge(file.qualificationNames) { first, _ in first } }
    }

    /// The trades of the files of one market, one entry for each trade the person can pick (#718). A trade that several
    /// files hold (`BankTrade.identities`) is one entry, with the id and the names of the curated file and the other
    /// names among its aliases, each once, so any of them finds it; it needs what any of them needs, and is
    /// asked about the qualifications any of them names.
    /// `offer(to:seed:knowing:)` takes the entry's id.
    public func entries() -> [TradeEntry] {
        let printed = qualificationNames
        let trades = PhraseBankFile.Part.allCases.flatMap { part in
            filter { $0.part == part }.flatMap(\.trades).map { (part: part, trade: $0) }
        }
        var kept: [MergedTrade] = []
        var places: [String: Int] = [:]
        var placesByID: [String: Int] = [:]
        var joined: [Set<Int>] = []
        for (part, trade) in trades {
            let same = Set(trade.identities.compactMap { places[$0] })
            for index in same { kept[index].join(trade) }
            joined.append(same)
            placesByID[trade.id] = placesByID[trade.id] ?? same.min() ?? kept.count
            guard same.isEmpty else { continue }
            for identity in trade.identities { places[identity] = kept.count }
            kept.append(MergedTrade(trade, part: part))
        }
        // The lines of a trade that joins two entries wait for what either needs (`offer(to:seed:knowing:)`)
        for same in joined where same.count > 1 {
            let needs = same.sorted().flatMap { kept[$0].needs }
            for index in same { kept[index].qualifications += needs }
        }
        return kept.map { merged in
            let close = CloseTrade(merged.needs.map { need in
                merged.closeTrades[need].flatMap { placesByID[$0] }.map { kept[$0].entry() }
            })
            return merged.entry(close: close, printed: printed)
        }
    }
}

/// A trade of a market while the files that hold it are put together.
private struct MergedTrade {
    let trade: BankTrade
    let part: PhraseBankFile.Part
    var aliases: [String]
    var needs: [String]
    var qualifications: [String]
    /// The close trade by need, from the first trade that states the need, as the offer reads it.
    var closeTrades: [String: String] = [:]

    init(_ trade: BankTrade, part: PhraseBankFile.Part) {
        self.trade = trade
        self.part = part
        aliases = trade.names.aliases
        needs = []
        qualifications = trade.qualifications
        require(trade)
    }

    /// Adds what the trade needs, with the close trade for who does not hold it.
    private mutating func require(_ trade: BankTrade) {
        guard let need = trade.needs, !needs.contains(need) else { return }
        needs.append(need)
        closeTrades[need] = trade.closeTrade
    }

    /// Adds what another file says of the trade: its names among the aliases, each once, what it needs and names.
    mutating func join(_ other: BankTrade) {
        let own = TradeEntry(trade: trade.id, names: trade.names).ownNames
        var known = Set((own + aliases).map(Folding.folded))
        let names = TradeEntry(trade: other.id, names: other.names).ownNames + other.names.aliases
        aliases += names.filter { known.insert(Folding.folded($0)).inserted }
        qualifications += other.qualifications
        require(other)
    }

    func entry(close: CloseTrade? = nil, printed: [String: String] = [:]) -> TradeEntry {
        let asked = needs + qualifications + (close?.qualifications ?? [])
        return TradeEntry(
            trade: trade.id,
            names: TradeNames(shown: trade.names.shown, gendered: trade.names.gendered, aliases: aliases),
            isCurated: part == .curated, needs: needs, qualifications: qualifications, close: close,
            qualificationNames: printed.filter { asked.contains($0.key) })
    }
}

/// A trade the search found.
public struct TradeMatch: Sendable, Equatable {
    public let entry: TradeEntry
    /// The other name that found it ("Detto anche"); nil when its own names hold the whole search.
    public let otherName: String?
}

/// The search of the list of trades ("Cerca il tuo mestiere", #718): pure, so it is tested without a view. It reads the
/// names once, when it is made: a market has thousands of trades, and the person searches at every letter.
public struct TradeSearch: Sendable {
    /// The entries in the order of the list, each with the words of its names.
    private let read: [(entry: TradeEntry, own: [Substring], aliases: [(name: String, words: [Substring])])]

    /// How many trades the market has.
    public var count: Int { read.count }

    /// The common trades, for before anything is typed: those with curated lines, in the order of the list.
    public var common: [TradeEntry] { read.map(\.entry).filter(\.isCurated) }

    /// The trade with this id, as the market names it; nil when the market has none.
    public func trade(_ id: String) -> TradeEntry? { read.first { $0.entry.trade == id }?.entry }

    public init(_ entries: [TradeEntry]) {
        read = entries
            .map { (entry: $0, folded: Folding.folded($0.names.shown)) }
            .sorted { Self.isBefore($0, $1) }
            .map { entry, _ in
                (entry, entry.ownNames.flatMap(Folding.words), entry.names.aliases.map { ($0, Folding.words($0)) })
            }
    }

    /// The trades whose names hold every word of the query at the start of one of their words, ignoring case and
    /// accents: "cuoc", "CUOCA" and "chef" find the cook. Every word of the query must start a word of one of the
    /// trade's names (the shown name, both gendered names, the aliases), in any order. An empty or blank query finds
    /// every trade. The trades whose own names hold the whole query come first, then those that need an alias, each in
    /// the alphabetical order of the shown names, ignoring case and accents.
    public func results(for query: String) -> [TradeMatch] {
        let wanted = Folding.words(query)
        var byName: [TradeMatch] = []
        var byAlias: [TradeMatch] = []
        for trade in read {
            let missing = wanted.filter { !Self.starts($0, aWordOf: trade.own) }
            if missing.isEmpty {
                byName.append(TradeMatch(entry: trade.entry, otherName: nil))
            } else if missing.allSatisfy({ piece in
                trade.aliases.contains { Self.starts(piece, aWordOf: $0.words) }
            }) {
                // The alias that holds the whole search, or else the first that adds a word of it
                let whole = trade.aliases.first { alias in wanted.allSatisfy { Self.starts($0, aWordOf: alias.words) } }
                let part = trade.aliases.first { alias in missing.contains { Self.starts($0, aWordOf: alias.words) } }
                byAlias.append(TradeMatch(entry: trade.entry, otherName: (whole ?? part)?.name))
            }
        }
        return byName + byAlias
    }

    private static func starts(_ piece: Substring, aWordOf words: [Substring]) -> Bool {
        words.contains { $0.hasPrefix(piece) }
    }

    /// The order of the list: the shown names folded, then as written, then the ids, so that no two entries tie.
    private static func isBefore(
        _ first: (entry: TradeEntry, folded: String), _ second: (entry: TradeEntry, folded: String)
    ) -> Bool {
        if first.folded != second.folded { return first.folded < second.folded }
        let names = (first.entry.names.shown, second.entry.names.shown)
        return names.0 != names.1 ? names.0 < names.1 : first.entry.trade < second.entry.trade
    }
}
