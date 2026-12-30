import Observation
internal import PrestoCVDomain
import PrestoCVWorkflowPorts

/// The composed profile beside the CV an editor has open (#993), for its row in the form and its page: the person uses
/// it, as it is or in words of theirs, or keeps their text, and can take either back. The CV's profile never changes by
/// itself. The proposal is composed from the text the form shows now, so it follows what the person writes, ticks or
/// corrects; the rules are the domain's (`CV.composedProfile`, `CV.use`) and the editor stores. That they did not want
/// it is kept beside the CV (`ProfileComposing.keepDeclined`), and so outlives the editor.
@MainActor
@Observable
public final class ProfileProposalViewModel {

    // MARK: What the screens show

    /// The profile to decide on; nil when there is none, or the person decided and did not open it again.
    public var proposal: ProfileProposal? {
        guard heldUse == nil, let profile = composed, isReviewed || !isDeclined(profile) else { return nil }
        return ProfileProposal(profile: profile, reloads: editor.reloads)
    }

    /// What the person decided on the present proposal. A used profile is decided while its editor is open and nobody
    /// changed it: the CV keeps no text it took the place of.
    public var decision: ProfileDecision? {
        let text = editor.shownCV?.personal.summary ?? ""
        if let heldUse { return ProfileDecision(kind: heldUse.isEdited ? .edited : .used, text: text, action: .undo) }
        guard let composed, isDeclined(composed) else { return nil }
        return ProfileDecision(kind: text.isBlank ? .leftEmpty : .kept, text: text,
                               action: isDecidedNow ? .undo : .review)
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
    private var used: Used?
    /// What the coach gave to the proposal the person did not want: it is not proposed again until that changes, such
    /// as with another line ticked. Their own text changing does not bring it back.
    private var declined: [String]?
    /// Whether they said so in this visit of the page.
    private var isDecidedNow = false
    /// Whether they opened it again.
    private var isReviewed = false
    /// Whether anything was decided in this editor: what is kept beside the CV is then older.
    @ObservationIgnored private var hasDecided = false
    /// The last write of what they did not want, which the next one lets end.
    @ObservationIgnored private var keeping: Task<Void, Never>?
    /// Counts the reads, so that only the last one asked for counts.
    @ObservationIgnored private var reads = 0

    public init(editor: EditorViewModel, composing: any ProfileComposing) {
        self.editor = editor
        self.composing = composing
    }

    private var composed: ComposedProfile? { editor.shownCV.flatMap { composer?.profile(of: $0) } }

    /// The use of a profile that can be undone: not once the person changed the text, or the editor took the stored CV
    /// after a conflict.
    private var heldUse: Used? {
        guard let used, used.reloads == editor.reloads, let cv = editor.shownCV, used.change.isHeld(by: cv)
        else { return nil }
        return used
    }

    private func isDeclined(_ profile: ComposedProfile) -> Bool { Self.gathered(in: profile) == declined }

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
        if !hasDecided { declined = composer?.declined }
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
        await remember(Self.gathered(in: composed))
    }

    /// Takes back a decision of this visit, once: the text, its ticked lines and its marks are as they were, or the
    /// profile is proposed again.
    public func undo() async {
        problem = nil
        guard let undone = heldUse else {
            guard decision?.action == .undo else { return }
            focus = .proposal
            return await remember(nil)
        }
        let result = await editor.changeLines { cv throws(ProposalError) in
            undone.reloads == editor.reloads && cv.undo(undone.change)
        }
        guard case .success(true) = result else { return }
        used = nil
        focus = .proposal
        await remember(undone.declined)
    }

    /// Opens a decided proposal again beside the person's text; nothing changes until they decide.
    public func review() {
        problem = nil
        guard decision?.action == .review else { return }
        isReviewed = true
        focus = .proposal
    }

    private func put(_ words: String, over proposal: ProfileProposal) async {
        problem = nil
        // A second tap on a proposal used by the first
        guard heldUse == nil else { return }
        let result = await editor.changeLines { cv throws(TextAnswerError) in
            guard proposal.reloads == editor.reloads, composer?.profile(of: cv) == proposal.profile else {
                throw .textChanged
            }
            return Used(change: try cv.use(proposal.profile, as: words), isEdited: cv.personal.summary != proposal.text,
                        reloads: editor.reloads, declined: declined)
        }
        switch result {
        case .success(let made):
            used = made
            editing = nil
            isReviewed = false
            focus = .title
            // What a text of theirs lacks of the proposal, they took out
            await remember(made.isEdited ? composed.map(Self.gathered) : nil)
        case .failure(let error): problem = CorrectionProblem(error)
        case nil: break
        }
    }

    /// Keeps what the person did not want beside the CV. When it cannot be kept, the decision holds while the CV is
    /// open.
    private func remember(_ sentences: [String]?) async {
        declined = sentences
        hasDecided = true
        guard let id = editor.shownCV?.id else { return }
        let task = Task { [composing, keeping] in
            await keeping?.value
            do { try await composing.keepDeclined(sentences, for: id) } catch { return }
        }
        keeping = task
        await task.value
    }

    /// What takes a used profile back.
    private struct Used {
        let change: ProfileChange
        /// Whether the text is of the person's words.
        let isEdited: Bool
        /// `EditorViewModel.reloads` when it was used.
        let reloads: Int
        /// What they had not wanted before.
        let declined: [String]?
    }
}
