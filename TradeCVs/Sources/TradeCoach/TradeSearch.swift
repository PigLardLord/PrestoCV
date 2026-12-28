import TradeCVs

// MARK: - The list of trades and its search

/// A trade of the list the person picks from: its id, spelled as `TradeCV.trade`, and its names.
public struct TradeEntry: Sendable, Equatable {
    public let trade: String
    public let names: TradeNames
    /// Whether the trade has curated lines: these are the common trades, shown before anything is typed.
    public let isCurated: Bool
    /// The legal qualifications to ask for right after the trade is picked; empty for a trade open to all. What a
    /// person without one is offered, the close trade included, is said by `offer(to:seed:knowing:)` alone.
    public let needs: [String]
    /// Every legal qualification the coach asks about for the trade: those it needs, then the others its files name.
    public let qualifications: [String]

    public init(
        trade: String, names: TradeNames, isCurated: Bool = false, needs: [String] = [], qualifications: [String] = []
    ) {
        self.trade = trade
        self.names = names
        self.isCurated = isCurated
        self.needs = needs
        self.qualifications = (needs + qualifications).uniqued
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

extension Sequence<PhraseBankFile> {
    /// The trades of the files of one market, one entry for each trade the person can pick (#718). A trade that several
    /// files hold (`BankTrade.identities`) is one entry, with the id and the names of the curated file and the other
    /// names among its aliases, each once, so any of them finds it; it needs what any of them needs, and is
    /// asked about the qualifications any of them names.
    /// `offer(to:seed:knowing:)` takes the entry's id.
    public func entries() -> [TradeEntry] {
        let trades = PhraseBankFile.Part.allCases.flatMap { part in
            filter { $0.part == part }.flatMap(\.trades).map { (part: part, trade: $0) }
        }
        var kept: [(
            trade: BankTrade, part: PhraseBankFile.Part, aliases: [String], needs: [String], asked: [String]
        )] = []
        var places: [String: Int] = [:]
        for (part, trade) in trades {
            let needs = [trade.needs].compactMap { $0 }
            let same = Set(trade.identities.compactMap { places[$0] })
            for index in same {
                let entry = TradeEntry(trade: kept[index].trade.id, names: kept[index].trade.names)
                var known = Set((entry.ownNames + kept[index].aliases).map(Folding.folded))
                let names = TradeEntry(trade: trade.id, names: trade.names).ownNames + trade.names.aliases
                kept[index].aliases += names.filter { known.insert(Folding.folded($0)).inserted }
                kept[index].needs += needs.filter { !kept[index].needs.contains($0) }
                kept[index].asked += trade.qualifications
            }
            guard same.isEmpty else { continue }
            for identity in trade.identities { places[identity] = kept.count }
            kept.append((trade, part, trade.names.aliases, needs, trade.qualifications))
        }
        return kept.map { trade, part, aliases, needs, asked in
            let names = TradeNames(shown: trade.names.shown, gendered: trade.names.gendered, aliases: aliases)
            return TradeEntry(
                trade: trade.id, names: names, isCurated: part == .curated, needs: needs, qualifications: asked)
        }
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
