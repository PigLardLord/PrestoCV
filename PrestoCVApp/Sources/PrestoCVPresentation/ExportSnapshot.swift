internal import PrestoCVDomain

/// The CV as the editor shows it at one moment, stored or not, for an export. Only this target reads what it holds.
public struct ExportSnapshot: Sendable {
    let cv: CV
    /// How many ready lines the person chose and that wait for a value, which the PDF does not hold: those of the list
    /// they chose from (`offered`), or those the CV keeps when no list was read. Either way
    /// the page of the ready lines shows each of them. A line never chosen is not counted.
    let linesWaiting: Int
    /// What the person has not decided on their own texts: the PDF has them as they wrote them.
    let corrections: CorrectionCounts

    init(cv: CV, offered: [LineProposal]? = nil, corrections: CorrectionsRead? = nil) {
        self.cv = cv
        self.corrections = corrections?.counts(in: cv) ?? CorrectionCounts(corrections: 0, cutOffs: 0)
        linesWaiting = offered.map { cv.readyLines(offered: $0).count { $0.standing == .waiting } }
            ?? cv.openProposals.waitingForAnswer
    }
}

/// One row of the export's notice, with its own "Review": what waits for the person, never a reason not to export.
public enum ExportNoticeRow: Hashable, Sendable {
    /// Lines that wait for a value, which are not in the PDF.
    case readyLines(Int)
    /// The PDF has the person's own text.
    case corrections(CorrectionCounts)

    /// The rows of the one card: first what is missing from the PDF, last what is in it as the person wrote it.
    static func rows(corrections: CorrectionCounts, linesWaiting: Int) -> [ExportNoticeRow] {
        (linesWaiting > 0 ? [.readyLines(linesWaiting)] : [])
            + (corrections.toDecide > 0 ? [.corrections(corrections)] : [])
    }
}
