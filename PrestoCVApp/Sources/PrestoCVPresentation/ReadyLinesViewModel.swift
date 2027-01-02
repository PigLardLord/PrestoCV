import Observation
internal import PrestoCVDomain
import PrestoCVWorkflowPorts

/// The ready lines of a trade beside the CV an editor has open (#720): the person ticks a skill to put it in the CV,
/// takes it back, removes it from the list, and undoes the last of these. The phrases of the profile and of the duties
/// are examples to copy (`examples`, ADR 0053); one that was chosen when they were ticked and still waits for a value
/// is here until the person completes it or takes it out.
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

    /// The skills to choose from and those in the CV, also while a qualification is asked, the curated ones first, and
    /// the lines of any place that wait for a value. A phrase of the profile or of a job that is in the CV is the
    /// person's text, and is not here.
    public var rows: [ReadyLineRow] {
        lines.compactMap { ReadyLineRow($0, source: sources[$0.proposal.line.id], jobRow: editor.row(ofJob:)) }
            .filter { $0.place == .skills || $0.standing == .waitsForValue }
    }

    /// The numbers of the page's bar. The export's notice has its own count of the lines that wait, from the same rule
    /// (`ExportSheetViewModel.linesWaiting`).
    public var count: ReadyLinesCount { ReadyLinesCount(rows) }

    /// The first line that waits for a value, where the export's notice leads.
    public var firstWaiting: ReadyLineID? { rows.first { $0.standing == .waitsForValue }?.id }

    /// Whether the person closed the card in the editor, while this CV is open: the menu leads to the page then.
    public private(set) var isCardClosed = false
    /// The line the page scrolls to, then reports with `lineWasShown()`.
    public internal(set) var lineToShow: ReadyLineID?
    /// Whether the page shows all the skills.
    private(set) var showsAllSkills = false
    /// What the person writes in the fields of a line, kept here until it goes in the CV.
    private var typed: [ReadyLineID: [String: String]] = [:]

    /// The phrases to copy, which are read with the lines.
    public let examples: PhraseExamplesViewModel

    let editor: EditorViewModel
    private let offering: any ReadyLinesOffering
    private var sources: [LineID: ReadyLineSource] = [:]
    private var undoing: Undoing?
    /// The qualifications of the trade the person answered on, here or in the coach, as the last read told.
    private var answered: [QualificationAnswer] = []
    /// The lines the person is not offered, by the qualification they lack for them.
    private var reserved: [String: Set<LineID>] = [:]
    /// Whether an answer given here could not be kept beside the CV: a no, until the next thing the person does, or
    /// another answer, which each thing they do next tries again.
    var hasAnUnkeptAnswer: Bool { couldNotKeepANo || couldNotKeepAnother }
    private var couldNotKeepANo = false
    private var couldNotKeepAnother = false
    /// What the person answered here on the qualifications, until it is kept beside the CV and read from there. A no is
    /// here only once it is kept.
    @ObservationIgnored private var given: [String: Given] = [:]
    /// The qualifications the person just said they do not hold, while that is still to be kept: until then the answer
    /// before it counts.
    @ObservationIgnored private var refusing: Set<String> = []
    /// Keeps the answers, while that runs.
    @ObservationIgnored private var keeping: Task<Void, Never>?
    /// The qualification of the no kept last, and the answer before it, until a read tells its lines.
    @ObservationIgnored private var refusal: Refusal?
    /// Counts the reads as they are asked for, so that only the last one is shown.
    @ObservationIgnored private var reads = 0

    public init(editor: EditorViewModel, offering: any ReadyLinesOffering, examples: PhraseExamplesViewModel) {
        self.editor = editor
        self.offering = offering
        self.examples = examples
    }

    private var lines: [ReadyLine] { editor.shownCV?.readyLines(offered: editor.offeredLines ?? []) ?? [] }

    // MARK: - What is offered

    /// Reads the lines from the bank as it is now: the view calls it each time it appears, once the CV is open. The
    /// answers given here are kept first, so that what is read has them, with any given in another window.
    public func load() async {
        // Counted before the wait: a read begun before an answer does not know it, and is not shown after it
        reads += 1
        let read = reads
        await keepAnswers()
        guard let cv = editor.shownCV else { return }
        let unkept = given.filter { !$0.value.isKept }.mapValues(\.holds)
        let offer = await offering.offer(for: cv.id, in: editor.held?.language, qualifications: unkept)
        guard read == reads else { return }
        given = given.filter { !$0.value.isKept }
        var offered: [LineProposal] = [], phrases: [PhraseExample] = []
        sources = [:]
        answered = []
        reserved = [:]
        switch offer {
        case .none: status = .none
        case .asks(let qualification, let trade): status = .asksQualification(qualification, trade: trade)
        case .lines(let bank):
            offered = bank.skills
            phrases = bank.examples
            sources = bank.sources
            answered = bank.answered
            reserved = bank.reserved
            status = .lines(ReadyLinesHeading(trade: bank.trade, isCloseTrade: bank.isCloseTrade,
                                              isInAnotherLanguage: bank.isInAnotherLanguage,
                                              unanswered: bank.unanswered))
        }
        editor.offeredLines = offered
        examples.offer(phrases)
        if reopened == nil { closeQuestion() }
        if case .lines = offer { await letGoOfTheRefused() }
    }

    /// The person says whether they hold `qualification`: a yes offers the lines that need it, a no those of the close
    /// trade, if there is one, and lets go of the lines that need it and wait for the person, which can be undone. A
    /// line in the CV stays. The answer they had given changes nothing; another one takes the place of any undo. A no
    /// that cannot be kept beside the CV changes nothing either (`hasAnUnkeptAnswer`): the person can answer again.
    public func answer(_ qualification: String, holds: Bool) async {
        closeQuestion()
        couldNotKeepANo = false
        let before = answerInForce(on: qualification)
        let last = refusing.contains(qualification) ? Bool?.some(false) : before
        guard last != holds else { return }
        if holds {
            refusing.remove(qualification)
            undoing = nil
            problem = nil
            refusal = nil
            give(true, on: qualification, over: before)
        } else {
            refusing.insert(qualification)
        }
        await load()
    }

    /// The person's answer on `qualification` now: given here, else as the last read told.
    private func answerInForce(on qualification: String) -> Bool? {
        if let given = given[qualification] { return given.holds }
        return answered.first { $0.qualification == qualification }?.holds
    }

    /// Takes `holds` as the answer on `qualification`, still to be kept beside the CV over `before`, or over what is
    /// kept there while the answer before it is not.
    private func give(_ holds: Bool?, on qualification: String, over before: Bool?) {
        let unkept = given[qualification].flatMap { $0.isKept ? nil : $0 }
        given[qualification] = Given(holds: holds, before: unkept.map(\.before) ?? before)
    }

    /// Opens the question of `answer` again, on a page of its own.
    public func reopen(_ answer: ReadyLinesAnswer) { editor.reopenedQualification = answer.id }

    private func closeQuestion() { editor.reopenedQualification = nil }

    /// Keeps the answers beside the CV, one after the other: a no first, before the CV changes for it, and any other
    /// once the CV is stored. A no that cannot be kept is dropped; another answer is tried again at the next call, and
    /// meanwhile what is kept is the stricter one.
    private func keepAnswers() async {
        while let keeping { await keeping.value }
        guard !refusing.isEmpty || given.contains(where: { !$0.value.isKept }) else { return }
        let task = Task {
            for qualification in refusing.sorted() { await keepNo(on: qualification) }
            for qualification in given.keys.sorted() { await keepAnswer(on: qualification) }
            couldNotKeepAnother = given.contains { $0.value.hasFailed }
            keeping = nil
        }
        keeping = task
        await task.value
    }

    /// Keeps a no, which takes effect only then.
    private func keepNo(on qualification: String) async {
        let isKept = await keep(false, on: qualification, over: answerInForce(on: qualification))
        // The person may have said yes meanwhile: that is still to be kept, over this no
        guard refusing.remove(qualification) != nil else {
            if isKept { given[qualification]?.before = false }
            return
        }
        guard isKept else { return couldNotKeepANo = true }
        refusal = Refusal(qualification: qualification, before: answerInForce(on: qualification))
        given[qualification] = Given(holds: false, before: false, isKept: true)
        undoing = nil
        problem = nil
    }

    /// Keeps a yes, or an answer taken back, once the CV is stored, if it is still the answer then.
    private func keepAnswer(on qualification: String) async {
        guard given[qualification]?.isKept == false else { return }
        await editor.saveWhatItShows()
        guard editor.storeHoldsWhatItShows, !refusing.contains(qualification),
              let answer = given[qualification], !answer.isKept else { return }
        let isKept = await keep(answer.holds, on: qualification, over: answer.before)
        // Another answer may have been given meanwhile: it is still to be kept, over this one
        if given[qualification]?.holds == answer.holds {
            given[qualification]?.isKept = isKept
            given[qualification]?.hasFailed = !isKept
        } else if isKept {
            given[qualification]?.before = answer.holds
        }
    }

    private func keep(_ holds: Bool?, on qualification: String, over before: Bool?) async -> Bool {
        guard let cv = editor.shownCV?.id else { return false }
        do {
            try await offering.keep(ChangedAnswer(qualification: qualification, holds: holds, before: before), for: cv)
            return true
        } catch {
            return false   // the store logged why, and the page says so
        }
    }

    /// The answers on the qualifications, each with the lines in the CV that ask for one the person lacks, and the
    /// skill that still names it.
    public var answers: [ReadyLinesAnswer] {
        guard case .lines = status else { return [] }
        let taken = lines.compactMap { line -> (id: LineID, text: String)? in
            guard case .taken(let text) = line.standing else { return nil }
            return (line.proposal.line.id, text)
        }
        return answered.map { answer in
            let lacking = lines(lackedBy: answer)
            return ReadyLinesAnswer(
                id: answer.qualification, holds: answer.holds, isRequired: answer.isRequired,
                toCheck: taken.filter { lacking.contains($0.id) }.map(\.text),
                skillToCheck: answer.skillToCheck(in: editor.content))
        }
    }

    /// The lines that ask for a qualification the person lacks, by the answers of the last read.
    var linesLackingAQualification: Set<LineID> {
        answered.reduce(into: []) { $0.formUnion(lines(lackedBy: $1)) }
    }

    /// The lines that ask for the qualification of `answer`, none when the person holds it.
    private func lines(lackedBy answer: QualificationAnswer) -> Set<LineID> {
        answer.holds ? [] : reserved[answer.qualification] ?? []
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

    /// Shows all the skills.
    public func showAllSkills() { showsAllSkills = true }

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
        couldNotKeepANo = false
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
            give(refusal.before, on: refusal.qualification, over: false)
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
        couldNotKeepANo = false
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
        await keepAnswers()
    }

    /// An answer given here.
    private struct Given {
        /// Nil for an answer taken back.
        let holds: Bool?
        /// The answer kept beside the CV before it, nil when there was none.
        var before: Bool?
        var isKept = false
        var hasFailed = false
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
