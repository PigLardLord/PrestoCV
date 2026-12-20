import TradeCVs

// MARK: - The list of trades and its search

/// A trade of the list the person picks from: its id, spelled as `TradeCV.trade`, and its names.
public struct TradeEntry: Sendable, Equatable {
    public let trade: String
    public let names: TradeNames

    public init(trade: String, names: TradeNames) {
        self.trade = trade
        self.names = names
    }

    /// The entry of a trade's form.
    public init(_ form: TradeCV) {
        self.init(trade: form.trade, names: form.names)
    }

    /// Every name the search reads: the shown name, the name for a man and for a woman, and the aliases.
    var searchedNames: [String] {
        [names.shown] + [names.gendered?.masculine, names.gendered?.feminine].compactMap { $0 } + names.aliases
    }
}

/// The search of the list of trades ("Cerca il tuo mestiere", #718): pure, so it is tested without a view.
public enum TradeSearch {
    /// The trades whose names hold every word of the query at the start of one of their words, ignoring case and
    /// accents: "cuoc", "CUOCA" and "chef" find the cook. Every word of the query must start a word of one of the
    /// trade's names (the shown name, both gendered names, the aliases), in any order. An empty or blank query finds
    /// every trade. The results are in the alphabetical order of the shown names, ignoring case and accents.
    public static func results(for query: String, in entries: [TradeEntry]) -> [TradeEntry] {
        let wanted = Folding.words(query)
        let found = entries.filter { entry in
            let words = entry.searchedNames.flatMap(Folding.words)
            return wanted.allSatisfy { piece in words.contains { $0.hasPrefix(piece) } }
        }
        return found.sorted(by: alphabetically)
    }

    /// The order of the list: the shown names folded, then as written, then the ids, so that no two entries tie.
    private static func alphabetically(_ first: TradeEntry, _ second: TradeEntry) -> Bool {
        let keys = (Folding.folded(first.names.shown), Folding.folded(second.names.shown))
        if keys.0 != keys.1 { return keys.0 < keys.1 }
        if first.names.shown != second.names.shown { return first.names.shown < second.names.shown }
        return first.trade < second.trade
    }
}
