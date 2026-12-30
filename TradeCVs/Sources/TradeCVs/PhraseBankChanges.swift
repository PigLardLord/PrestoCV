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

    /// A trade of both files whose content is another, whole on both sides.
    public struct ChangedTrade: Sendable, Equatable {
        public let old: BankTrade
        public let new: BankTrade

        public var id: String { new.id }

        /// What of the trade is another, in the order a file writes it; never empty in a changed trade.
        public var fields: [Field] {
            Field.allCases.filter { field in
                switch field {
                case .names: old.names != new.names
                case .occupations: old.occupations != new.occupations
                case .needs: old.needs != new.needs
                case .closeTrade: old.closeTrade != new.closeTrade
                case .qualifications: old.qualifications != new.qualifications
                case .lines: old.lineIDs != new.lineIDs
                }
            }
        }

        /// The ids of the lines that only the new one offers, in its order.
        public var addedLines: [String] { new.lineIDs.filter(isMissing(from: old)) }
        /// The ids of the lines that only the old one offers, in its order.
        public var removedLines: [String] { old.lineIDs.filter(isMissing(from: new)) }
        /// The lines that both offer; nil when their order is the same.
        public var lineOrder: ChangedOrder? { ChangedOrder(from: old.lineIDs, to: new.lineIDs) }

        private func isMissing(from trade: BankTrade) -> (String) -> Bool {
            let ids = Set(trade.lineIDs)
            return { !ids.contains($0) }
        }
    }

    /// A trade that only the new file has, whole, since one that takes another id is a trade removed and one added.
    public struct AddedTrade: Sendable, Equatable {
        public let trade: BankTrade
        /// Its place among the trades of the new file, from 1.
        public let place: Int
    }

    /// A field of a trade beside its id.
    public enum Field: Sendable, CaseIterable {
        case names, occupations, needs, closeTrade, qualifications
        /// Which lines it offers and in what order; not their words, which are the lines' own.
        case lines
    }

    /// The ids that stay, in the order of each side.
    public struct ChangedOrder: Sendable, Equatable {
        public let old: [String]
        public let new: [String]

        init?(from old: [String], to new: [String]) {
            let before = Set(old), after = Set(new)
            self.old = old.filter(after.contains)
            self.new = new.filter(before.contains)
            guard self.old != self.new else { return nil }
        }
    }

    /// The lines whose id is new, in the order of the new file.
    public let added: [BankLine]
    /// The lines of the same id with anything else different, in the order of the new file.
    public let changed: [ChangedLine]
    /// The lines whose id is no longer there, in the order of the old file.
    public let removed: [BankLine]
    /// The trades whose id is new, in the order of the new file.
    public let addedTrades: [AddedTrade]
    /// The trades whose id is no longer there, whole, in the order of the old file.
    public let removedTrades: [BankTrade]
    /// The trades of both files with a field that is another, in the order of the new file. The words of a line change
    /// no trade.
    public let changedTrades: [ChangedTrade]
    /// The trades of both files; nil when their order is the same.
    public let tradeOrder: ChangedOrder?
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
        addedTrades = newTrades.enumerated().filter { tradesByID[$0.element.id] == nil }
            .map { AddedTrade(trade: $0.element, place: $0.offset + 1) }
        changedTrades = newTrades.compactMap { trade in
            guard let before = tradesByID[trade.id] else { return nil }
            let change = ChangedTrade(old: before, new: trade)
            return change.fields.isEmpty ? nil : change
        }
        removedTrades = oldTrades.filter { !newTradeIDs.contains($0.id) }
        tradeOrder = ChangedOrder(from: oldTrades.map(\.id), to: newTrades.map(\.id))

        let oldNames = old?.qualificationNames ?? [:], newNames = new?.qualificationNames ?? [:]
        qualificationNames = Set(oldNames.keys).union(newNames.keys).sorted().compactMap { token in
            let before = oldNames[token], after = newNames[token]
            return before == after ? nil : ChangedName(token: token, old: before, new: after)
        }
    }
}
