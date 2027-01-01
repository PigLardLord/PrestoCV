import Observation
internal import PrestoCVDomain
import PrestoCVWorkflowPorts

/// The corrections proposed on what the person wrote in the CV an editor has open (ADR 0047, #993), for the page, the
/// card in the CV and the More menu. The person decides each one; the CV never changes by itself, and the text as they
/// wrote it is never lost. The rules are the domain's (`CV.ownTexts`, `CV.answer`) and the editor stores.
@MainActor
@Observable
public final class CorrectionsViewModel {

    // MARK: What the screens show

    /// The cards to decide, the sentences cut off first, then in the order of the CV. A card decided in this visit
    /// stays in its place. The open field is always on a card: one whose text the CV no longer has, or has with nothing
    /// proposed on it, comes before them all.
    public var items: [CorrectionItem] { cards.here }

    /// "Already reviewed": the decisions of the visits before, each to open again. Empty on the first visit.
    public var alreadyDecided: [CorrectionItem] { cards.before }

    /// The numbers of the card in the CV, which is not shown when `toDecide` is zero.
    public var counts: CorrectionCounts {
        cv.flatMap { editor.corrections?.counts(in: $0) } ?? CorrectionCounts(corrections: 0, cutOffs: 0)
    }

    public var status: CorrectionsStatus {
        let cards = cards
        let toDecide = counts.toDecide + (cards.isFieldAlone ? 1 : 0)
        guard toDecide == 0 else { return .toDecide(toDecide) }
        guard asking == nil, !isUnread else { return .checking }
        return cards.here.isEmpty && cards.before.isEmpty ? .nothing : .allDecided
    }

    /// Why the last action changed nothing, until the next one.
    public private(set) var problem: CorrectionProblem?
    /// The card of that action.
    private(set) var problemItem: CorrectionItem.ID?
    /// Where the focus goes after the last action.
    public private(set) var focus: CorrectionFocus?
    /// Whether the person closed the card in the editor, while this CV is open: the menu leads to the page then.
    private(set) var isCardClosed = false
    /// The field open on a card, one at a time; the screen writes `words` in it.
    public var editing: CorrectionEditing?

    // MARK: What it works on

    let editor: EditorViewModel
    let correcting: any OwnTextCorrecting
    /// The decisions made in this visit, in their order.
    private var visit: [Made] = []
    /// The decisions opened again: with the correction each was made on, or nil for a sentence cut off.
    private var reopened: [OwnText: TextCorrection?] = [:]
    private var asking: Task<Void, Never>?
    /// The language the texts were looked at in last.
    private var readLanguage: DocumentLanguage?
    /// The language whose last answer was that the device has no model.
    private var languageWithNoModel: DocumentLanguage?
    /// Whether the texts are read because of a decision, and not of an occasion: the person is among the cards then.
    private var readsAfterADecision = false
    @ObservationIgnored private let languages: [ExportLanguage]
    @ObservationIgnored private let languageDetector: any CVLanguageDetecting
    /// The callers of `load` that still wait: with none, nothing is asked any more.
    @ObservationIgnored private var callers: Set<Int> = []
    @ObservationIgnored private var lastCaller = 0
    /// The last asking, which the next one lets end: the model has one text at a time.
    @ObservationIgnored private var lastAsking: Task<Void, Never>?

    /// - Parameters:
    ///   - languages: The languages a CV can be made in.
    ///   - languageDetector: Reads the language of the words of a CV that keeps none, as the export does.
    public init(editor: EditorViewModel, correcting: any OwnTextCorrecting, languages: [ExportLanguage],
                languageDetector: any CVLanguageDetecting) {
        self.editor = editor
        self.correcting = correcting
        self.languages = languages
        self.languageDetector = languageDetector
    }

    /// The CV as the form shows it, in the language chosen last.
    private var cv: CV? {
        guard var cv = editor.shownCV else { return nil }
        cv.setLanguage(editor.held?.language)
        return cv
    }

    /// The language the texts are corrected in now; nil with no corrections in the CV's.
    var language: DocumentLanguage? { correcting.correctionLanguage(for: languageOfTheCV) }

    /// The one the CV keeps, or the one its words told when they were last read.
    private var languageOfTheCV: DocumentLanguage? { editor.held?.language ?? editor.corrections?.languageOfTheWords }

    private func isCutOff(_ text: String) -> Bool { correcting.isCutOff(text, in: languageOfTheCV) }

    /// Whether the texts were looked at, and in another language: the page cannot say yet that nothing is to decide.
    private var isUnread: Bool { editor.corrections != nil && language != nil && language != readLanguage }

    /// Whether a correction may still come since the page or the CV was opened: texts are being read, and the device
    /// has a model as far as is known.
    var mayStillPropose: Bool {
        guard asking != nil, !readsAfterADecision, languageWithNoModel != language, let cv else { return false }
        return editor.corrections?.next(in: cv) != nil
    }

    // MARK: - Asking

    /// Asks for the corrections the texts lack, one at a time, until every text has its answer or the task that calls
    /// is cancelled. The view calls it at each `occasion`. A model that is missing ends it.
    public func load() async {
        readsAfterADecision = false
        await read()
    }

    /// Reads the text a decision left, for the correction it may have now.
    private func readAfterADecision() async {
        if asking == nil { readsAfterADecision = true }
        await read()
    }

    private func read() async {
        guard editor.shownCV != nil, !Task.isCancelled else { return }
        if editor.corrections == nil { editor.corrections = CorrectionsRead(correcting: correcting) }
        lastCaller += 1
        let caller = lastCaller
        callers.insert(caller)
        let task = asking ?? startAsking()
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            Task { @MainActor [weak self] in self?.leave(caller) }
        }
        leave(caller)
    }

    private func leave(_ caller: Int) {
        guard callers.remove(caller) != nil, callers.isEmpty else { return }
        asking?.cancel()
        asking = nil
    }

    private func startAsking() -> Task<Void, Never> {
        let before = lastAsking
        let task = Task { [weak self] in
            await before?.value
            await self?.askForEach()
        }
        asking = task
        lastAsking = task
        return task
    }

    /// Reads the language of the words of a CV that keeps none, such as one started blank. The CV does not keep it: the
    /// headings take their language at the export, from all the words there are by then (#407).
    private func readTheWords() async {
        guard let cv, cv.language == nil else { return }
        let told = await languageDetector.language(of: cv, among: languages.map(\.language))
        guard !Task.isCancelled else { return }
        editor.corrections?.languageOfTheWords = told
    }

    private func askForEach() async {
        await readTheWords()
        guard !Task.isCancelled else { return }
        readLanguage = language
        while !Task.isCancelled, let cv, let question = editor.corrections?.next(in: cv) {
            readLanguage = question.language
            let answer: CorrectionAnswer
            do throws(CancellationError) {
                answer = try await correcting.correction(of: question.text, in: question.language,
                                                         isEndMeant: question.isEndMeant)
            } catch { return }
            guard !Task.isCancelled else { return }
            switch answer {
            case .proposal(let correction): editor.corrections?.keep(correction, for: question)
            // A text that failed is asked again the next time the CV is opened
            case .nothing, .failed: editor.corrections?.keep(nil, for: question)
            // Only the language asked for may have no model
            case .unavailable:
                guard question.language == language else { continue }
                languageWithNoModel = question.language
                return asking = nil
            }
            languageWithNoModel = nil
        }
        guard !Task.isCancelled else { return }
        // Nothing is left to ask in the language of now, which may have changed since the last text was asked for
        readLanguage = language
        asking = nil
    }

    // MARK: - The page

    /// Closes the card in the editor.
    public func closeCard() { isCardClosed = true }

    /// The page is opened: the cards decided before are under "Already reviewed", and what was open is closed. A field
    /// with words of theirs stays open with them, on the card of its text.
    public func startVisit() {
        let field = editing, opened = reopened
        visit = []
        reopened = [:]
        editing = nil
        if let field, field.isTyped {
            let review = opened[field.item.text], item = itemNow(of: field.item, isReview: review != nil)
            editing = field.moved(to: item)
            if let review { reopened.updateValue(review, forKey: item.text) }
        }
        problem = nil
        focus = nil
    }

    /// `item` at a new visit, on its text as the CV has it now. When the CV has another text there, or another decision
    /// on it, the item keeps the text it was made on, and says that it is gone (`isTextGone`).
    /// - Parameter isReview: Whether it is a decided card opened again, which is not to decide once its text is there.
    private func itemNow(of item: CorrectionItem, isReview: Bool) -> CorrectionItem {
        let now = cv?.current(item.text, isCutOff: isCutOff)
        let text = now ?? item.text
        let step = now == nil ? CorrectionItem.ID.textGone : 0
        let place = now.flatMap { now in cv.map { CorrectionItem.Place(now.place, in: $0) } } ?? item.place
        return CorrectionItem(id: CorrectionItem.ID(place: text.place, line: text.line, step: step), place: place,
                              written: item.written, standing: item.standing,
                              isToDecide: now == nil || !isReview, text: text)
    }

    /// Puts the correction in the CV as it is proposed.
    public func use(_ item: CorrectionItem) async {
        guard case .proposed(let correction) = item.standing else { return }
        await decide(.use(proposal: correction.text), on: item)
    }

    /// Leaves the text as the person wrote it, or brings it back.
    public func keep(_ item: CorrectionItem) async {
        guard case .proposed(let correction) = item.standing else { return }
        await decide(.keep(proposal: correction.text), on: item)
    }

    /// The sentence that seems cut off ends there: it is never said again. A correction of it can come then.
    public func leaveAsItIs(_ item: CorrectionItem) async {
        guard item.standing == .cutOff, await decide(.leaveAsItIs, on: item) else { return }
        await readAfterADecision()
    }

    /// Opens the field on a card: to complete a sentence, with the text as it is, or to change a correction, with the
    /// proposed text, or with what the person had made of it.
    /// - Returns: False when the field of another card holds words of theirs: it stays open, and this one does not open.
    @discardableResult
    public func startEditing(_ item: CorrectionItem) -> Bool {
        problem = nil
        if let editing, editing.isTyped, editing.item.id != item.id { return false }
        switch item.standing {
        case .cutOff: editing = CorrectionEditing(item: item, words: item.text.text)
        case .proposed(let correction):
            let isEdited = item.text.decision?.kind == .edited
            editing = CorrectionEditing(item: item, words: isEdited ? item.text.text : correction.text)
        case .decided: break
        }
        return true
    }

    /// Closes the field; nothing changes.
    public func stopEditing() {
        editing = nil
        problem = nil
    }

    /// Puts what the field holds in the CV and closes it. The field stays open, with its words, when it could not.
    public func useEdited() async {
        guard let editing, editing.canBeUsed else { return }
        switch editing.item.standing {
        case .cutOff:
            guard await decide(.complete(words: editing.words), on: editing.item) else { return }
            await readAfterADecision()
        case .proposed(let correction):
            await decide(.edit(proposal: correction.text, words: editing.words), on: editing.item)
        case .decided: break
        }
    }

    /// Takes back a decision of this visit: the text and its marks are as they were, and the card waits again.
    public func undo(_ item: CorrectionItem) async {
        problem = nil
        guard let made = visit.first(where: { $0.id == item.id }) else { return }
        let result = await editor.changeLines { cv throws(TextAnswerError) in
            made.reloads == editor.reloads && cv.undo(made.change)
        }
        guard case .success(true) = result else {
            problemItem = item.id
            return problem = .textChanged
        }
        visit.removeAll { $0.id == made.id }
        focus = .item(made.id)
    }

    /// Opens a decided card again, with the text as written and the correction; nothing changes until the person
    /// decides.
    public func review(_ item: CorrectionItem) async {
        problem = nil
        guard case .decided(let shown) = item.standing, shown.action == .review,
              let decision = item.text.decision else { return }
        var correction: TextCorrection?
        if let proposal = decision.proposal {
            correction = await correcting.correction(from: decision.written, to: proposal)
        }
        reopened.updateValue(correction, forKey: item.text)
        focus = .item(item.id)
    }

    /// Closes a card opened again: the decision stays as it was.
    public func closeReview(_ item: CorrectionItem) {
        reopened.removeValue(forKey: item.text)
        if editing?.item.id == item.id { editing = nil }
    }

    /// Gives `answer` to the domain, on the text the form shows now.
    /// - Returns: Whether the CV has it.
    @discardableResult
    private func decide(_ answer: TextAnswer, on item: CorrectionItem) async -> Bool {
        problem = nil
        // A second tap on a card decided by the first
        guard !visit.contains(where: { $0.id == item.id && $0.reloads == editor.reloads && isShown($0) }) else {
            return false
        }
        let result = await editor.changeLines { cv throws(TextAnswerError) in
            try cv.answer(answer, to: item.text, isCutOff: isCutOff)
        }
        switch result {
        case .success(let change):
            if let change {
                visit.append(Made(id: item.id, change: change, wasCutOff: item.standing == .cutOff,
                                  wasDecided: !item.isToDecide, reloads: editor.reloads))
            }
            reopened.removeValue(forKey: item.text)
            if editing?.item.id == item.id { editing = nil }
            focus = next(after: item.id)
            return true
        case .failure(let error):
            problemItem = item.id
            problem = CorrectionProblem(error)
        case nil: break
        }
        return false
    }

    /// The next card to decide after `id`, else the first one, else the title.
    private func next(after id: CorrectionItem.ID) -> CorrectionFocus {
        let items = items
        let place = items.firstIndex { $0.id == id } ?? items.endIndex
        let next = items[place...].first(where: \.isToDecide) ?? items.first(where: \.isToDecide)
        return next.map { .item($0.id) } ?? .title
    }

    /// Whether a card shows the decision `made`, with its text as it left it.
    private func isShown(_ made: Made) -> Bool {
        (items + alreadyDecided).contains { item in
            guard item.id == made.id, case .decided = item.standing else { return false }
            return true
        }
    }

    // MARK: - The cards

    /// A decision of this visit.
    private struct Made {
        let id: CorrectionItem.ID
        let change: AnswerChange
        let wasCutOff: Bool
        /// Whether the card was under "Already reviewed", where it stays.
        let wasDecided: Bool
        /// `EditorViewModel.reloads` when it was made.
        let reloads: Int
    }

    private struct Card {
        let item: CorrectionItem
        let isCutOff: Bool
        let isBefore: Bool
    }

    private var cards: (here: [CorrectionItem], before: [CorrectionItem], isFieldAlone: Bool) {
        guard let cv, let read = editor.corrections else { return ([], [], false) }
        var left = visit.filter { $0.reloads == editor.reloads }
        let texts = read.texts(of: cv)
        let all = texts.flatMap { cards(of: $0, among: texts, in: cv, read, &left) }
        let here = all.filter { !$0.isBefore }
        // The field with no card among them
        let alone = [editing?.item].compactMap { $0 }.filter { item in !all.contains { $0.item.id == item.id } }
        return (alone + here.filter(\.isCutOff).map(\.item) + here.filter { !$0.isCutOff }.map(\.item),
                all.filter(\.isBefore).map(\.item), !alone.isEmpty)
    }

    /// The cards of one text: one for each decision of this visit that led to it, taken from `left`, and one for what
    /// waits or was decided before.
    private func cards(
        of text: OwnText, among texts: [OwnText], in cv: CV, _ read: CorrectionsRead, _ left: inout [Made]
    ) -> [Card] {
        let made = Self.decisions(leadingTo: text, among: texts, from: &left)
        let place = CorrectionItem.Place(text.place, in: cv)
        func card(_ standing: CorrectionItem.Standing, isBefore: Bool) -> Card {
            let id = CorrectionItem.ID(place: text.place, line: text.line, step: made.count)
            return Card(item: CorrectionItem(id: id, place: place, written: text.decision?.written ?? text.text,
                                             standing: standing, isToDecide: !isBefore, text: text),
                        isCutOff: standing == .cutOff, isBefore: isBefore)
        }
        var cards = made.indices.map { index in
            let one = made[index]
            let decision = CorrectionDecision(one.change, action: index == made.count - 1 ? .undo : .none)
            let item = CorrectionItem(id: one.id, place: place, written: one.change.written,
                                      standing: .decided(decision), isToDecide: false, text: text)
            return Card(item: item, isCutOff: one.wasCutOff, isBefore: one.wasDecided)
        }
        if text.seemsCutOff {
            cards.append(card(.cutOff, isBefore: false))
        } else if let correction = read.correction(of: text, in: cv) {
            cards.append(card(.proposed(correction), isBefore: false))
        } else if made.isEmpty, let decision = text.decision {
            let opened = reopened[text].map { $0.map(CorrectionItem.Standing.proposed) ?? .cutOff }
            cards.append(card(opened ?? .decided(CorrectionDecision(decision)), isBefore: true))
        }
        return cards
    }

    /// The decisions of this visit that led to `text`, in their order. One made on the line of another of `texts` that
    /// reads the same is that text's.
    private static func decisions(
        leadingTo text: OwnText, among texts: [OwnText], from left: inout [Made]
    ) -> [Made] {
        let leading = left.indices.filter { left[$0].change.leaves(text) }
        let last = leading.last { left[$0].id.line == text.line } ?? leading.last { index in
            let made = left[index]
            return !texts.contains { $0.line == made.id.line && made.change.leaves($0) }
        }
        guard let last else { return [] }
        var chain = [left.remove(at: last)]
        while let index = left.lastIndex(where: {
            chain[0].change.follows($0.change) && $0.id.line == chain[0].id.line
        }) {
            chain.insert(left.remove(at: index), at: 0)
        }
        return chain
    }
}

private extension CorrectionDecision {
    init(_ decision: TextDecision) {
        kind = Kind(decision.kind)
        text = decision.text
        action = .review
    }

    init(_ change: AnswerChange, action: Action) {
        kind = change.decision.map { Kind($0.kind) } ?? .completed
        text = change.after
        self.action = action
    }
}

private extension CorrectionDecision.Kind {
    init(_ kind: TextDecision.Kind) {
        self = switch kind {
        case .used: .used
        case .edited: .edited
        case .kept: .kept
        case .endMeant: .leftAsItIs
        }
    }
}

private extension CorrectionItem.Place {
    init(_ place: ValuePlace, in cv: CV) {
        guard case .entry(_, let id) = place else { self = .summary; return }
        let sections = cv.sections
        if let job = sections.experiences.first(where: { $0.id == id }) {
            self = .entry(.experiences, RowName(first: [job.company, job.role], or: .experiences))
        } else if let study = sections.education.first(where: { $0.id == id }) {
            self = .entry(.education, RowName(first: [study.school, study.degree], or: .education))
        } else {
            let certification = sections.certifications.first { $0.id == id }
            self = .entry(.certifications, RowName(first: [certification?.issuer ?? "", certification?.name ?? ""],
                                                   or: .certifications))
        }
    }
}
