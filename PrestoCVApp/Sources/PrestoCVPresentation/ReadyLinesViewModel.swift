import Observation
internal import PrestoCVDomain
import PrestoCVWorkflowPorts

/// The ready lines of a trade beside the CV an editor has open (#720): the person ticks a line to put it in the CV,
/// takes it back, writes its missing value or their own words, removes it from the list, and undoes the last of these.
/// Nothing enters the CV by itself. The rules are the domain's (`CV.readyLines(offered:)` and the operations on a
/// line); the editor stores. It does not depend on where the lines are shown.
@MainActor
@Observable
public final class ReadyLinesViewModel {

    public private(set) var status: ReadyLinesStatus = .loading
    /// The last change, while it can be undone.
    public var undoable: ReadyLineChange? { undoing?.change }
    /// Why the last change was refused, until the next one.
    public private(set) var problem: ReadyLineProblem?

    /// The lines to choose from and those in the CV, the curated ones first; a line stays where it is when it is
    /// ticked.
    public var rows: [ReadyLineRow] {
        lines.compactMap { ReadyLineRow($0, source: sources[$0.proposal.line.id], jobRow: editor.row(ofJob:)) }
    }

    /// The numbers of the card. The export's notice has its own from the same rule
    /// (`ExportSheetViewModel.linesWaiting`).
    public var count: ReadyLinesCount { ReadyLinesCount(ReadyLineCounts(lines)) }

    /// The first line that waits for a value, where the export's notice leads.
    public var firstWaiting: ReadyLineID? { rows.first { $0.standing == .waitsForValue }?.id }

    /// The job the duties go in, nil while the CV has none: the one the person picked, else the latest.
    public var job: RowID? { editor.job(of: pickedJob).flatMap(editor.row(ofJob:)) }

    /// Whether there is a job to pick for the duties: the CV has more than one.
    public var asksForTheJob: Bool { editor.form.experiences.count > 1 }

    private let editor: EditorViewModel
    private let offering: any ReadyLinesOffering
    private var sources: [LineID: ReadyLineSource] = [:]
    private var undoing: Undoing?
    private var pickedJob: RowID?
    /// What the person answered here on the qualifications.
    @ObservationIgnored private var qualifications: [String: Bool] = [:]
    /// Counts the reads, so that only the last one asked for is shown.
    @ObservationIgnored private var reads = 0

    public init(editor: EditorViewModel, offering: any ReadyLinesOffering) {
        self.editor = editor
        self.offering = offering
    }

    private var lines: [ReadyLine] { editor.shownCV?.readyLines(offered: editor.offeredLines ?? []) ?? [] }

    // MARK: - What is offered

    /// Reads the lines from the bank as it is now: the view calls it each time it appears, once the CV is open.
    public func load() async {
        guard let cv = editor.shownCV else { return }
        reads += 1
        let read = reads
        let offer = await offering.offer(for: cv.id, job: editor.job(of: pickedJob), qualifications: qualifications)
        guard read == reads else { return }
        var offered: [LineProposal] = []
        sources = [:]
        switch offer {
        case .none: status = .none
        case .asks(let qualification, let trade): status = .asksQualification(qualification, trade: trade)
        case .lines(let bank):
            offered = bank.lines
            sources = bank.sources
            status = .lines(ReadyLinesHeading(trade: bank.trade, missing: bank.missing, unanswered: bank.unanswered,
                                              needsAJob: bank.dutiesWithoutAJob > 0))
        }
        editor.offeredLines = offered
    }

    /// The person says whether they hold `qualification`: a yes offers the lines that need it, a no those of the close
    /// trade, if there is one.
    public func answer(_ qualification: String, holds: Bool) async {
        qualifications[qualification] = holds
        await load()
    }

    /// Offers the duties for the job of `row`. A duty already in the CV stays in its job.
    public func pickJob(_ row: RowID) async {
        pickedJob = row
        await load()
    }

    // MARK: - What the person does

    /// Puts the line in the CV. A line with a gap is chosen instead, and waits: once its value is written (`fill`), a
    /// tick puts it in the CV.
    public func tick(_ id: ReadyLineID) async {
        await change(id) { cv throws(ProposalError) in
            guard cv.draft?.proposals.first(where: { $0.line.id == id.line })?.hasEmptyGap != true else { return nil }
            try cv.confirm(line: id.line)
            return .untick(id)
        }
    }

    /// Takes the line out of the CV, or lets go of one that waits for a value: it is offered again. A line the CV had
    /// before the tick, in the person's own words, stays there.
    public func untick(_ id: ReadyLineID) async {
        await change(id) { cv throws(ProposalError) in
            guard cv.draft?.records.contains(where: { $0.line.id == id.line }) == true else {
                try cv.letGo(line: id.line)
                return nil
            }
            try cv.unconfirm(line: id.line)
            return .tick(id)
        }
    }

    /// Takes a line that is not in the CV off the list: it is not offered again, unless this is undone.
    public func remove(_ id: ReadyLineID) async {
        await change(id) { cv throws(ProposalError) in
            try cv.remove(line: id.line)
            return .restore(id)
        }
    }

    /// Writes the person's `value` in the gap `token`; a blank one empties it again. The line is not ticked by it.
    public func fill(_ token: String, of id: ReadyLineID, with value: String) async {
        await change(id) { cv throws(ProposalError) in
            try cv.fillGap(token, inLine: id.line, with: value)
            return nil
        }
    }

    /// Puts the person's own `words` in the CV for the line, in the CV already or not: the text is theirs from then on,
    /// and the line is offered unticked.
    public func edit(_ id: ReadyLineID, as words: String) async {
        await change(id) { cv throws(ProposalError) in
            let wasTicked = cv.draft?.records.contains { $0.line.id == id.line } == true
            if let rewritten = try cv.rewrite(line: id.line, as: words) { return .putBack(rewritten) }
            return wasTicked ? nil : .untick(id)
        }
    }

    /// Undoes the last change, once.
    public func undo() async {
        guard let undoing else { return }
        self.undoing = nil
        problem = nil
        let result = await editor.changeLines { cv throws(ProposalError) in
            switch undoing {
            case .untick(let id):
                // A line the CV had already was not written by the tick, and stays
                if cv.draft?.handled.contains(id.line) == true { try cv.letGo(line: id.line) }
                else { try cv.unconfirm(line: id.line) }
            case .tick(let id): try cv.confirm(line: id.line)
            case .restore(let id): try cv.restore(line: id.line)
            case .putBack(let rewritten): try cv.undo(rewritten)
            }
        }
        if case .failure(let error) = result { problem = ReadyLineProblem(line: undoing.line, code: .init(error)) }
    }

    /// Runs `change` on the CV with the line kept as it is offered now, and remembers how to undo it.
    private func change(_ id: ReadyLineID, _ change: (inout CV) throws(ProposalError) -> Undoing?) async {
        problem = nil
        let offered = editor.offeredLines?.first { $0.line.id == id.line }
        let result = await editor.changeLines { cv throws(ProposalError) in
            if let offered { try cv.keep(offered) }
            return try change(&cv)
        }
        switch result {
        case .success(let undoing): self.undoing = undoing
        case .failure(let error): problem = ReadyLineProblem(line: id, code: .init(error))
        case nil: break
        }
    }

    /// What takes the last change back.
    private enum Undoing {
        case untick(ReadyLineID), tick(ReadyLineID), restore(ReadyLineID), putBack(RewrittenLine)

        var change: ReadyLineChange {
            switch self {
            case .untick: .ticked
            case .tick: .unticked
            case .restore: .removed
            case .putBack: .edited
            }
        }

        var line: ReadyLineID {
            switch self {
            case .untick(let id), .tick(let id), .restore(let id): id
            case .putBack(let rewritten): ReadyLineID(line: rewritten.line)
            }
        }
    }
}
