// MARK: - The lines a person is offered

/// The ready lines of the bank for one person (ADR 0047): those of the trade they picked, or of its close trade when
/// they do not hold the qualification the law asks for. An offer is only a list to choose from: the person ticks a line
/// to take it, and nothing here enters a CV.
public struct BankOffer: Sendable, Equatable {
    /// The trade whose lines these are: the one picked, or its close trade.
    public let trade: BankTrade
    /// The legal qualification of the picked trade that the person does not hold; nil when they may do the trade.
    public let missing: String?
    /// The curated lines, then the open ones, each in the order of its trade, the most common first. None when the
    /// person may not do the trade and it has no close trade.
    public let lines: [OfferedLine]
}

/// A line of the bank in the words picked for the person, with their answers and the gaps that wait for one.
public struct OfferedLine: Sendable, Equatable {
    public let line: BankLine
    /// The layer the line is from.
    public let part: PhraseBankFile.Part
    public let filled: FilledLine
}

extension Sequence<PhraseBankFile> {
    /// What the person who gave `answers` is offered from the files of one market, or nil when none has a trade
    /// `answers.trade`. Pure: the same files, answers and seed always give the same lines in the same words, and a line
    /// that joins or leaves the bank changes none of the others.
    ///
    /// A trade is one across the files by its id or by an occupation in common (`BankTrade.occupations`): the person is
    /// offered the lines of all of them, the curated first. What any file says a trade or a line needs holds in every
    /// file, also for the close trade, so that no file opens what another reserves.
    ///
    /// The qualifications the person holds are the flags of `answers`. The seed, one per CV, picks each line's wording,
    /// so two people of one trade do not read the same list; who gave a gender reads the wordings in it where a line
    /// has some they can fill. A line with a gap the app cannot ask for, one that is not in `gaps`, is not offered, nor
    /// is one that counts what the person has none of ("0 years of experience"). The slots of `answers` are about the
    /// trade picked, so in a close trade's lines every slot is a gap.
    public func offer(to answers: TradeAnswers, seed: String, knowing gaps: Set<String>) -> BankOffer? {
        let files = PhraseBankFile.Part.allCases.flatMap { part in filter { $0.part == part } }
        let trades = files.flatMap { file in file.trades.map { (part: file.part, trade: $0) } }
        guard let named = trades.first(where: { $0.trade.id == answers.trade })?.trade else { return nil }
        let held = answers.flags
        let barred = trades.map(\.trade).filter { !$0.isOpen(to: held) }
        // A part may leave out a need the other states, so a trade or a line is the person's only when no part bars it
        let hidden = Set(trades.flatMap(\.trade.lines).filter { !$0.isOpen(to: held) }.map(\.id))
        let unmet = trades.map(\.trade).first { $0.isSame(as: named) && !$0.isOpen(to: held) }
        let close = unmet.flatMap { unmet in trades.first { $0.trade.id == unmet.closeTrade }?.trade }
        let first = trades.first { $0.trade.isSame(as: named) }?.trade ?? named
        let trade = close ?? first
        let offered = unmet != nil && close == nil ? [] : trades.filter { candidate in
            candidate.trade.isSame(as: trade) && !barred.contains { $0.isSame(as: candidate.trade) }
        }
        // Their years in the trade they picked are not years in its close trade
        let filler = Filler(answers: close == nil ? answers : answers.withoutSlots, seed: seed, gaps: .kept)
        var seen = hidden
        let lines = offered.flatMap { part, trade in
            trade.lines(holding: held, knowing: gaps).compactMap { line -> OfferedLine? in
                guard seen.insert(line.id).inserted, !line.countsZero(of: filler.answers.slots) else { return nil }
                return filler.filled(id: line.id, forms: line.forms).map {
                    OfferedLine(line: line, part: part, filled: $0)
                }
            }
        }
        return BankOffer(trade: trade, missing: unmet?.needs, lines: lines)
    }
}

extension BankTrade {
    /// What makes the trade one with a trade of another file: its id and its occupations. Two trades with any of these
    /// in common are one trade for the person who searches.
    public var identities: [String] { [id] + occupations }

    func isSame(as other: BankTrade) -> Bool {
        !Set(identities).isDisjoint(with: other.identities)
    }
}

private extension BankLine {
    /// The wordings as the filler reads them: the neutral ones, then the gendered pairs.
    var forms: [Forms] {
        texts.map(Forms.neutral) + gendered.map { .gendered(masculine: $0.masculine, feminine: $0.feminine) }
    }

    /// Whether any wording has a number slot the person answered with zero. Read from the line, not from the wording
    /// picked, so that no seed shows a line another hides.
    func countsZero(of slots: [String: String]) -> Bool {
        (texts + gendered.flatMap { [$0.masculine, $0.feminine] }).contains { wording in
            SlotText.countedSlots(of: wording).contains { slots[$0].flatMap(SlotText.number) == 0 }
        }
    }
}

private extension TradeAnswers {
    var withoutSlots: TradeAnswers {
        TradeAnswers(
            trade: trade, gender: gender, band: band, slots: [:], flags: flags, roles: roles,
            employerTypes: employerTypes, goals: goals, qualities: qualities)
    }
}
