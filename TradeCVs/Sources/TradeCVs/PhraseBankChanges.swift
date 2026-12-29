// MARK: - What changed between two files of the phrase bank

/// The differences between two revisions of a market and part. The report of a publication and the app that signs it
/// both count with this, so that a person can compare their numbers (ADR 0048, section 8).
public struct PhraseBankChanges: Sendable, Equatable {
    public struct ChangedLine: Sendable, Equatable {
        public let old: BankLine
        public let new: BankLine
    }

    /// How a CV writes a qualification, by its token, with nil on the side that has no name for it.
    public struct ChangedName: Sendable, Equatable {
        public let token: String
        public let old: String?
        public let new: String?
    }

    /// The names of a trade of both files.
    public struct ChangedTradeNames: Sendable, Equatable {
        public let id: String
        public let old: TradeNames
        public let new: TradeNames
    }

    /// The lines whose id is new, in the order of the new file.
    public let added: [BankLine]
    /// The lines of the same id with anything else different, in the order of the new file.
    public let changed: [ChangedLine]
    /// The lines whose id is no longer there, in the order of the old file.
    public let removed: [BankLine]
    /// The ids of the trades, in the same orders. A trade is changed when its names, its occupations, its
    /// qualifications or which lines it offers, and in what order, are; not when only the words of a line are.
    public let addedTrades: [String]
    public let changedTrades: [String]
    public let removedTrades: [String]
    /// The changed trades whose names are others, in the order of the new file.
    public let tradeNames: [ChangedTradeNames]
    /// The printed names of the qualifications that were added, changed or removed, by their tokens in order.
    public let qualificationNames: [ChangedName]

    /// From no file, everything is added; to none, everything is removed.
    public init(from old: PhraseBankFile?, to new: PhraseBankFile?) {
        let oldLines = old?.lines ?? [], newLines = new?.lines ?? []
        let oldByID = Dictionary(uniqueKeysWithValues: oldLines.map { ($0.id, $0) })
        let newIDs = Set(newLines.map(\.id))
        added = newLines.filter { oldByID[$0.id] == nil }
        changed = newLines.compactMap { line in
            guard let before = oldByID[line.id], before != line else { return nil }
            return ChangedLine(old: before, new: line)
        }
        removed = oldLines.filter { !newIDs.contains($0.id) }

        let oldTrades = old?.trades ?? [], newTrades = new?.trades ?? []
        let tradesByID = Dictionary(uniqueKeysWithValues: oldTrades.map { ($0.id, $0) })
        let newTradeIDs = Set(newTrades.map(\.id))
        addedTrades = newTrades.map(\.id).filter { tradesByID[$0] == nil }
        changedTrades = newTrades.filter { trade in
            tradesByID[trade.id].map { !$0.hasSameContent(as: trade) } ?? false
        }.map(\.id)
        tradeNames = newTrades.compactMap { trade in
            guard let before = tradesByID[trade.id], before.names != trade.names else { return nil }
            return ChangedTradeNames(id: trade.id, old: before.names, new: trade.names)
        }
        removedTrades = oldTrades.map(\.id).filter { !newTradeIDs.contains($0) }

        let oldNames = old?.qualificationNames ?? [:], newNames = new?.qualificationNames ?? [:]
        qualificationNames = Set(oldNames.keys).union(newNames.keys).sorted().compactMap { token in
            let before = oldNames[token], after = newNames[token]
            return before == after ? nil : ChangedName(token: token, old: before, new: after)
        }
    }
}

private extension BankTrade {
    func hasSameContent(as other: BankTrade) -> Bool {
        names == other.names && occupations == other.occupations && needs == other.needs
            && closeTrade == other.closeTrade && qualifications == other.qualifications
            && lines.map(\.id) == other.lines.map(\.id)
    }
}
