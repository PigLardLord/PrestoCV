internal import PrestoCVDomain

/// The CV as the editor shows it at one moment, stored or not, for an export. Only this target reads what it holds.
public struct ExportSnapshot: Sendable {
    let cv: CV
    /// How many ready lines the person chose and that wait for a value, which the PDF does not hold: those of the list
    /// they chose from (`offered`), or those the CV keeps when no list was read. Either way
    /// the page of the ready lines shows each of them. A line never chosen is not counted.
    let linesWaiting: Int

    init(cv: CV, offered: [LineProposal]? = nil) {
        self.cv = cv
        linesWaiting = offered.map { ReadyLineCounts(cv.readyLines(offered: $0)).waiting }
            ?? cv.openProposals.waitingForAnswer
    }
}
