import PrestoCVDomain

/// A period as an import keeps it: with the reason to check it, when it has one.
extension ImportedPeriod {
    /// The period as the value of the piece that states it.
    func quoted(from piece: Piece) -> Sourced<ImportedPeriod> {
        var check: CheckReason?
        if end == .unstated {
            check = .periodOpenEnd
        } else if !isReadable {
            check = .periodUnreadable
        }
        return Sourced(value: self, spans: [piece.span], reading: .period, check: check)
    }

    /// Whether the CV's own period rule accepts the period (R6).
    var isReadable: Bool {
        guard let end else { return PartialDate(year: start.year, month: start.month) != nil }
        let from = (year: start.year, month: start.month)
        do {
            switch end {
            case .current: return try Period.make(start: from, end: nil, current: true) != nil
            case .date(let date):
                return try Period.make(start: from, end: (date.year, date.month), current: false) != nil
            case .unstated: return try Period.make(start: from, end: nil, current: false) != nil
            }
        } catch {
            return false
        }
    }
}
