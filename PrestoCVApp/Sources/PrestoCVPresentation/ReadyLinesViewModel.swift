import Observation
internal import PrestoCVDomain
import PrestoCVWorkflowPorts

/// The ready lines of a trade beside the CV an editor has open (#720): the person ticks a line to put it in the CV,
/// takes it back, writes its missing value or their own words, removes it from the list, and undoes the last of these.
/// Nothing enters the CV by itself, and nothing the person wrote goes without an undo. The rules are the domain's
/// (`CV.readyLines(offered:)` and the operations on a line); the editor stores. It does not depend on where the lines
/// are shown.
@MainActor
@Observable
public final class ReadyLinesViewModel {

    public private(set) var status: ReadyLinesStatus = .loading
    /// The last change, while it can be undone: not once the editor took the stored CV after a conflict.
    public var undoable: ReadyLineChange? { undoing.flatMap { $0.reloads == editor.reloads ? $0.change : nil } }
    /// Why the last change was refused, until the next one.
    public private(set) var problem: ReadyLineProblem?

    /// The lines to choose from, those the person began and those in the CV, also while a qualification is asked, the
    /// curated ones first; a line stays where it is when it is ticked.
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

    /// Whether the person closed the card in the editor, while this CV is open: the menu leads to the page then.
    public private(set) var isCardClosed = false
    /// The line the page scrolls to, then reports with `lineWasShown()`.
    public internal(set) var lineToShow: ReadyLineID?
    /// The sections that show all their lines.
    private(set) var whole: Set<ReadyLinesSection.Kind> = []
    /// What the person writes in the fields of a line, kept here until it goes in the CV.
    private var typed: [ReadyLineID: [String: String]] = [:]

    let editor: EditorViewModel
    private let offering: any ReadyLinesOffering
    private var sources: [LineID: ReadyLineSource] = [:]
    private var undoing: Undoing?
    private var pickedJob: RowID?
    /// The qualifications of the trade the person answered on, here or in the coach, as the last read told.
    private var answered: [QualificationAnswer] = []
    /// The lines the person is not offered, by the qualification they lack for them.
    private var reserved: [String: Set<LineID>] = [:]
    /// What the person answered here on the qualifications, nil for an answer they took back.
    @ObservationIgnored private var given: [String: Bool?] = [:]
    /// Whether an answer of `given` is still to be kept beside the CV, and whether that runs.
    @ObservationIgnored private var hasAnswersToKeep = false
    @ObservationIgnored private var isKeeping = false
    /// The qualification the person just said they do not hold, and their answer before it, until a read tells its
    /// lines.
    @ObservationIgnored private var refusal: Refusal?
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
        let offer = await offering.offer(for: cv.id, job: editor.job(of: pickedJob), qualifications: given)
        guard read == reads else { return }
        var offered: [LineProposal] = []
        sources = [:]
        answered = []
        reserved = [:]
        switch offer {
        case .none: status = .none
        case .asks(let qualification, let trade): status = .asksQualification(qualification, trade: trade)
        case .lines(let bank):
            offered = bank.lines
            sources = bank.sources
            answered = bank.answered
            reserved = bank.reserved
            status = .lines(ReadyLinesHeading(trade: bank.trade, isCloseTrade: bank.isCloseTrade,
                                              unanswered: bank.unanswered, needsAJob: bank.dutiesWithoutAJob > 0))
        }
        editor.offeredLines = offered
        if reopened == nil { closeQuestion() }
        if case .lines = offer { await letGoOfTheRefused() }
        await keepAnswers()
    }

    /// The person says whether they hold `qualification`: a yes offers the lines that need it, a no those of the close
    /// trade, if there is one, and lets go of the lines that need it and wait for the person, which can be undone. A
    /// line in the CV stays. The answer they had given changes nothing; another one takes the place of any undo.
    public func answer(_ qualification: String, holds: Bool) async {
        closeQuestion()
        let before = given[qualification] ?? answered.first { $0.qualification == qualification }?.holds
        guard before != holds else { return }
        undoing = nil
        problem = nil
        refusal = holds ? nil : Refusal(qualification: qualification, before: before)
        given[qualification] = .some(holds)
        hasAnswersToKeep = true
        await load()
    }

    /// Opens the question of `answer` again, on a page of its own.
    public func reopen(_ answer: ReadyLinesAnswer) { editor.reopenedQualification = answer.id }

    private func closeQuestion() { editor.reopenedQualification = nil }

    /// Keeps the answers beside the CV once what they changed in it is stored. While it cannot be stored they are kept
    /// in memory alone, and the next read tries again.
    private func keepAnswers() async {
        guard !isKeeping else { return }
        isKeeping = true
        defer { isKeeping = false }
        while hasAnswersToKeep, let cv = editor.shownCV?.id {
            await editor.saveWhatItShows()
            guard editor.storeHoldsWhatItShows else { return }
            hasAnswersToKeep = false
            await offering.keep(given, for: cv)
        }
    }

    /// The answers on the qualifications, each with how many lines in the CV ask for one the person lacks.
    public var answers: [ReadyLinesAnswer] {
        guard case .lines = status else { return [] }
        let taken = lines.filter { if case .taken = $0.standing { true } else { false } }.map(\.proposal.line.id)
        return answered.map { answer in
            let lacking = answer.holds ? [] : reserved[answer.qualification] ?? []
            return ReadyLinesAnswer(
                id: answer.qualification, holds: answer.holds, isRequired: answer.isRequired,
                toCheck: taken.count(where: lacking.contains))
        }
    }

    /// Lets go of the lines that wait and need the qualification the person just said they lack, once.
    private func letGoOfTheRefused() async {
        guard let refusal else { return }
        self.refusal = nil
        let reserved = reserved[refusal.qualification] ?? []
        let result = await editor.changeLines { cv throws(ProposalError) in
            let waiting = (cv.draft?.proposals ?? []).filter { $0.state == .open && reserved.contains($0.line.id) }
            var changes: [LineChange] = []
            for line in waiting.map(\.line.id) {
                let change = try cv.changeLine(line, offered: nil) { cv throws(ProposalError) in
                    try cv.letGo(line: line)
                }
                if let change { changes.append(change) }
            }
            return changes
        }
        guard case .success(let changes) = result, !changes.isEmpty else { return }
        undoing = Undoing(change: .letGo(changes.count), changes: changes,
                          refusal: refusal, reloads: editor.reloads)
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
        await change(id) { cv, _ throws(ProposalError) in
            guard cv.draft?.proposals.first(where: { $0.line.id == id.line })?.hasEmptyGap != true
            else { return .chosen }
            try cv.confirm(line: id.line)
            return .ticked
        }
    }

    /// Takes the line out of the CV, or lets go of one that waits for a value: it is offered again. What the person
    /// wrote stays in the CV: a line they had before the tick, or a skill they gave a level since.
    public func untick(_ id: ReadyLineID) async {
        await change(id) { cv, _ throws(ProposalError) in
            if cv.draft?.records.contains(where: { $0.line.id == id.line }) == true {
                try cv.unconfirm(line: id.line)
                guard cv.draft?.handled.contains(id.line) == true else { return .unticked }
            }
            try cv.letGo(line: id.line)
            return .unticked
        }
    }

    /// Takes a line off the list: it is not offered again, unless this is undone. A line the CV has because the person
    /// wrote the same text leaves that text there; a ticked one is refused (`inTheCV`).
    public func remove(_ id: ReadyLineID) async {
        await change(id) { cv, offered throws(ProposalError) in
            try cv.takeOff(line: id.line, offered: offered)
            return .removed
        }
    }

    /// Writes the person's `value` in the gap `token`; a blank one empties it again. The line is not ticked by it.
    public func fill(_ token: String, of id: ReadyLineID, with value: String) async {
        await change(id) { cv, _ throws(ProposalError) in
            try cv.fillGap(token, inLine: id.line, with: value)
            return .filled
        }
    }

    /// Puts the person's own `words` in the CV for the line, in the CV already or not: the text is theirs from then on,
    /// and the line is offered unticked.
    public func edit(_ id: ReadyLineID, as words: String) async {
        await change(id) { cv, offered throws(ProposalError) in
            try cv.rewrite(line: id.line, offered: offered, as: words)
            return cv.draft?.records.contains { $0.line.id == id.line } == true ? .ticked : .edited
        }
    }

    /// Closes the card in the editor.
    public func closeCard() { isCardClosed = true }

    /// Shows all the lines of a section.
    public func showAll(_ section: ReadyLinesSection.Kind) { whole.insert(section) }

    /// The page has scrolled to the line.
    public func lineWasShown() { lineToShow = nil }

    /// What the field of the gap `token` holds.
    public func typed(_ token: String, of id: ReadyLineID) -> String { typed[id]?[token] ?? "" }

    /// The person writes in the field of the gap `token`. The line takes it with `putIn(_:)`.
    public func type(_ value: String, in token: String, of id: ReadyLineID) { typed[id, default: [:]][token] = value }

    /// Puts the line in the CV with the values written in its fields, as one change: undone, the line waits again and
    /// its fields still hold them.
    public func putIn(_ id: ReadyLineID) async {
        guard canPutIn(id), let row = rows.first(where: { $0.id == id }) else { return }
        await change(id) { cv, _ throws(ProposalError) in
            for field in row.fields { try cv.fillGap(field.id, inLine: id.line, with: typed(field.id, of: id)) }
            try cv.confirm(line: id.line)
            return .ticked
        }
    }

    /// Undoes the last change, once: the line, and what the person wrote in it, are as they were before. Of several
    /// lines let go together, each that can come back does, and `problem` tells the first that cannot. Gives back the
    /// lines of the change, in the order they changed; none when there was nothing to undo.
    @discardableResult
    public func undo() async -> [ReadyLineID] {
        guard let undoing else { return [] }
        self.undoing = nil
        problem = nil
        let result = await editor.changeLines { cv throws(ProposalError) -> ReadyLineProblem? in
            guard undoing.reloads == editor.reloads else { return nil }
            var first: ReadyLineProblem?
            // The last one first, so that each finds the lines where it left them
            for change in undoing.changes.reversed() {
                do throws(ProposalError) { try cv.undo(change) } catch {
                    first = ReadyLineProblem(line: ReadyLineID(line: change.line), code: .init(error))
                }
            }
            return first
        }
        if case .success(let refused) = result { problem = refused }
        guard undoing.reloads == editor.reloads else { return [] }
        if let refusal = undoing.refusal {
            given[refusal.qualification] = .some(refusal.before)
            hasAnswersToKeep = true
            await load()
        }
        return undoing.changes.map { ReadyLineID(line: $0.line) }
    }

    /// Runs `change` on the CV with the line kept as it is offered now, and remembers how to undo it. A change that
    /// changed nothing leaves the undo of the one before.
    private func change(
        _ id: ReadyLineID, _ change: (inout CV, LineProposal?) throws(ProposalError) -> ReadyLineChange
    ) async {
        problem = nil
        let offered = editor.offeredLines?.first { $0.line.id == id.line }
        let result = await editor.changeLines { cv throws(ProposalError) in
            var kind = ReadyLineChange.edited
            let done = try cv.changeLine(id.line, offered: offered) { cv throws(ProposalError) in
                kind = try change(&cv, offered)
            }
            return done.map { Undoing(change: kind, changes: [$0], refusal: nil, reloads: editor.reloads) }
        }
        switch result {
        case .success(let undoing): if let undoing { self.undoing = undoing }
        case .failure(let error): problem = ReadyLineProblem(line: id, code: .init(error))
        case nil: break
        }
    }

    /// A no to a qualification, and the answer the person had given before it.
    private struct Refusal {
        let qualification: String
        let before: Bool?
    }

    /// What takes the last change back.
    private struct Undoing {
        let change: ReadyLineChange
        let changes: [LineChange]
        /// The no that let go of the lines, which is taken back with them.
        let refusal: Refusal?
        /// `EditorViewModel.reloads` when the change was made.
        let reloads: Int
    }
}
