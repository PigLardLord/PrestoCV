import Observation
internal import PrestoCVDomain
import PrestoCVWorkflowPorts

/// The composed profile beside the CV an editor has open (#993), for its row in the form and its page: the person uses
/// it, as it is or in words of theirs, or keeps their text, and can take either back. The CV's profile never changes by
/// itself. The proposal is composed from the text the form shows now, so it follows what the person writes, ticks or
/// corrects; the rules are the domain's (`CV.composedProfile`, `CV.use`, `CV.takeBack`) and the editor stores. What they
/// decided, with the text a used profile took the place of, is kept beside the CV (`ProfileComposing.keep`), and so
/// outlives the editor.
@MainActor
@Observable
public final class ProfileProposalViewModel {

    // MARK: What the screens show

    /// The profile to decide on; nil when there is none, or the person decided and did not open it again.
    public var proposal: ProfileProposal? {
        guard !isUsed, let profile = composed, isReviewed || !isDeclined(profile) else { return nil }
        return ProfileProposal(profile: profile, reloads: editor.reloads)
    }

    /// What the person decided on the present proposal. A used profile is decided until they change the text: from then
    /// on it is theirs, and no text of before comes back over it.
    public var decision: ProfileDecision? {
        let text = editor.shownCV?.personal.summary ?? ""
        if let use = held?.use { return ProfileDecision(kind: use, text: text, action: .undo) }
        if let usedBefore {
            return ProfileDecision(kind: usedBefore.isEdited ? .edited : .used, text: text, action: .review)
        }
        guard let composed, isDeclined(composed) else { return nil }
        return ProfileDecision(kind: text.isBlank ? .leftEmpty : .kept, text: text,
                               action: isDecidedNow || held != nil ? .undo : .review)
    }

    /// The profile used in an earlier opening of the CV, opened again beside the text it took the place of; nil when
    /// none is.
    public var reviewed: ProfileReview? {
        guard isReviewed, let usedBefore else { return nil }
        return ProfileReview(text: usedBefore.text, before: usedBefore.before.isEmpty ? nil : usedBefore.before,
                             isEdited: usedBefore.isEdited)
    }

    /// Why the last action changed nothing, until the next one. After `textChanged`, `proposal` is the one to look at.
    public private(set) var problem: CorrectionProblem?
    /// Where the focus goes after the last action.
    public private(set) var focus: ProfileFocus?
    /// The field open on the proposal; the screen writes `words` in it.
    public var editing: ProfileEditing?

    // MARK: What it works on

    let editor: EditorViewModel
    private let composing: any ProfileComposing
    private var composer: ProfileComposer?
    private var made: Made?
    /// What they decided, as it is kept beside the CV. What the coach gave to a proposal they did not want is not
    /// proposed again until that changes, such as with another line ticked: their own text changing does not bring it
    /// back.
    private var choice = ProfileChoice.none
    /// Whether they kept their text in this visit of the page.
    private var isDecidedNow = false
    /// Whether they opened it again.
    private var isReviewed = false
    /// Whether anything was decided in this editor: what is kept beside the CV is then older.
    @ObservationIgnored private var hasDecided = false
    /// The last write of what they decided, which the next one lets end.
    @ObservationIgnored private var keeping: Task<Void, Never>?
    /// Counts the reads, so that only the last one asked for counts.
    @ObservationIgnored private var reads = 0

    public init(editor: EditorViewModel, composing: any ProfileComposing) {
        self.editor = editor
        self.composing = composing
    }

    private var composed: ComposedProfile? { editor.shownCV.flatMap { composer?.profile(of: $0) } }

    /// The change of the profile that can be undone: not once the person changed the text, or the editor took the stored
    /// CV after a conflict.
    private var held: Made? {
        guard let made, made.reloads == editor.reloads, let cv = editor.shownCV, made.change.isHeld(by: cv)
        else { return nil }
        return made
    }

    /// The used profile the CV still has, of which only the two texts are known.
    private var usedBefore: UsedProfile? {
        guard held?.use == nil, let used = choice.used, used.text == editor.shownCV?.personal.summary
        else { return nil }
        return used
    }

    private var isUsed: Bool { held?.use != nil || usedBefore != nil }

    private func isDeclined(_ profile: ComposedProfile) -> Bool { Self.gathered(in: profile) == choice.declined }

    /// The sentences that are not of the person's own text.
    private static func gathered(in profile: ComposedProfile) -> [String] {
        profile.sentences.filter { $0.source != .answer && $0.source != .text }.map(\.text)
    }

    /// Reads what the profile is composed with. The view calls it at each `occasion`.
    public func load() async {
        guard var cv = editor.shownCV else { return }
        cv.setLanguage(editor.held?.language)
        reads += 1
        let read = reads
        let composer = await composing.composer(for: cv)
        guard read == reads else { return }
        self.composer = composer
        if !hasDecided { choice = composer?.choice ?? .none }
    }

    // MARK: - The page

    /// The page is opened: what was open is closed, and a decision made before is one to open again.
    func startVisit() {
        isDecidedNow = false
        isReviewed = false
        editing = nil
        problem = nil
        focus = nil
    }

    /// Puts `proposal` in the CV, in place of the text it was shown beside. When the CV changed since, or was read
    /// again after a conflict, nothing changes.
    public func use(_ proposal: ProfileProposal) async { await put(proposal.text, over: proposal) }

    /// Opens the field with the proposed text.
    public func startEditing() {
        problem = nil
        editing = proposal.map { ProfileEditing(proposal: $0, words: $0.text) }
    }

    /// Closes the field; nothing changes.
    public func stopEditing() {
        editing = nil
        problem = nil
    }

    /// Puts what the field holds in the CV and closes it. The field stays open, with its words, when it could not.
    public func useEdited() async {
        guard let editing, editing.canBeUsed else { return }
        await put(editing.words, over: editing.proposal)
    }

    /// Leaves the CV's profile as it is and proposes no more.
    public func keep() async {
        problem = nil
        guard proposal != nil, let composed else { return }
        editing = nil
        isReviewed = false
        isDecidedNow = true
        focus = .title
        await remember(ProfileChoice(declined: Self.gathered(in: composed), used: nil))
    }

    /// Takes back a decision, once: the text, its ticked lines and its marks are as they were, or the profile is
    /// proposed again.
    public func undo() async {
        problem = nil
        guard decision?.action == .undo else { return }
        guard let undone = held else {
            focus = .proposal
            return await remember(.none)
        }
        let result = await editor.changeLines { cv throws(ProposalError) in
            undone.reloads == editor.reloads && cv.undo(undone.change)
        }
        guard case .success(true) = result else { return }
        made = nil
        focus = .proposal
        await remember(undone.former)
    }

    /// Opens a decided proposal again beside the person's text, or a used profile beside the text of before; nothing
    /// changes until they decide.
    public func review() {
        problem = nil
        guard decision?.action == .review else { return }
        isReviewed = true
        focus = .proposal
    }

    /// Leaves the used profile opened again as it is.
    public func stayWithUsed() {
        problem = nil
        guard reviewed != nil else { return }
        isReviewed = false
        focus = .title
    }

    /// Brings back the text that the used profile opened again took the place of, and proposes no more. `undo()` then
    /// gives the used profile back.
    public func goBack() async {
        problem = nil
        guard reviewed != nil, let used = usedBefore else { return }
        let result = await editor.changeLines { cv throws(TextAnswerError) in
            Made(change: try cv.takeBack(used.text, to: used.before), use: nil, reloads: editor.reloads, former: choice)
        }
        switch result {
        case .success(let back):
            made = back
            isReviewed = false
            focus = .title
            await remember(ProfileChoice(declined: composed.map(Self.gathered), used: nil))
        case .failure(let error): problem = CorrectionProblem(error)
        case nil: break
        }
    }

    private func put(_ words: String, over proposal: ProfileProposal) async {
        problem = nil
        // A second tap on a proposal used by the first
        guard !isUsed else { return }
        let result = await editor.changeLines { cv throws(TextAnswerError) in
            guard proposal.reloads == editor.reloads, composer?.profile(of: cv) == proposal.profile else {
                throw .textChanged
            }
            let change = try cv.use(proposal.profile, as: words)
            return Made(change: change, use: cv.personal.summary == proposal.text ? .used : .edited,
                        reloads: editor.reloads, former: choice)
        }
        switch result {
        case .success(let use):
            made = use
            editing = nil
            isReviewed = false
            focus = .title
            let isEdited = use.use == .edited, before = proposal.profile.replaced
            let text = editor.shownCV?.personal.summary ?? ""
            await remember(ProfileChoice(
                // What a text of theirs lacks of the proposal, they took out
                declined: isEdited ? composed.map(Self.gathered) : nil,
                // Words changed back to the text of before leave nothing to go back to
                used: text == before ? nil : UsedProfile(before: before, text: text, isEdited: isEdited)))
        case .failure(let error): problem = CorrectionProblem(error)
        case nil: break
        }
    }

    /// Keeps what the person decided beside the CV. When it cannot be kept, the decision holds while the CV is open.
    private func remember(_ decided: ProfileChoice) async {
        choice = decided
        hasDecided = true
        guard let id = editor.shownCV?.id else { return }
        let task = Task { [composing, keeping] in
            await keeping?.value
            do { try await composing.keep(decided, for: id) } catch { return }
        }
        keeping = task
        await task.value
    }

    /// A change of the CV's profile, with what takes it back.
    private struct Made {
        let change: ProfileChange
        /// `used` or `edited` for a proposal put in the CV; nil for the text of before brought back.
        let use: ProfileDecision.Kind?
        /// `EditorViewModel.reloads` when it was made.
        let reloads: Int
        /// What was decided before it.
        let former: ProfileChoice
    }
}
