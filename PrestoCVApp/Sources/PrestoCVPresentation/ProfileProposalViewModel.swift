import Observation
internal import PrestoCVDomain
import PrestoCVWorkflowPorts

/// The composed profile beside the CV an editor has open (#993): the person uses it, or keeps their text, and can undo
/// either. The CV's profile never changes by itself. The proposal is composed from the text the form shows now,
/// so it follows what the person writes, ticks or corrects; the rules are the domain's (`CV.composedProfile`, `CV.use`)
/// and the editor stores.
@MainActor
@Observable
public final class ProfileProposalViewModel {

    /// The profile to decide on; nil when there is none, or the person decided.
    public var proposal: ProfileProposal? {
        guard let profile = composed, Self.gathered(in: profile) != kept else { return nil }
        return ProfileProposal(profile: profile, reloads: editor.reloads)
    }

    /// The last decision, while it can be undone: a used profile not once the person changed it, or the editor took the
    /// stored CV after a conflict.
    public var undoable: ProfileDecision? {
        if kept != nil { return .kept }
        guard let used, used.reloads == editor.reloads, let cv = editor.shownCV, used.change.isHeld(by: cv)
        else { return nil }
        return .used
    }

    /// Whether the proposal the person meant to use was no longer the present one: nothing changed, and `proposal` is
    /// the one to look at. False again after the next decision.
    public private(set) var wasOutdated = false

    private let editor: EditorViewModel
    private let composing: any ProfileComposing
    private var composer: ProfileComposer?
    private var used: Used?
    /// What the coach gave to the proposal the person did not want: it is not proposed again until that changes, such
    /// as with another line ticked. Their own text changing does not bring it back.
    private var kept: [ProfileSentence]?
    /// Counts the reads, so that only the last one asked for counts.
    @ObservationIgnored private var reads = 0

    public init(editor: EditorViewModel, composing: any ProfileComposing) {
        self.editor = editor
        self.composing = composing
    }

    private var composed: ComposedProfile? { editor.shownCV.flatMap { composer?.profile(of: $0) } }

    /// The sentences that are not of the person's own text.
    private static func gathered(in profile: ComposedProfile) -> [ProfileSentence] {
        profile.sentences.filter { $0.source != .answer && $0.source != .text }
    }

    /// Reads what the profile is composed with, in the CV's language as it is now: the view calls it each time it
    /// appears, once the CV is open.
    public func load() async {
        guard let cv = editor.shownCV else { return }
        reads += 1
        let read = reads
        let composer = await composing.composer(for: cv)
        guard read == reads else { return }
        self.composer = composer
    }

    /// Puts `proposal` in the CV, in place of the text it was shown beside. When the CV changed since, or was read
    /// again after a conflict, nothing changes (`wasOutdated`).
    public func use(_ proposal: ProfileProposal) async {
        wasOutdated = false
        let result = await editor.changeLines { cv throws(ProposalError) -> Used? in
            guard proposal.reloads == editor.reloads, composer?.profile(of: cv) == proposal.profile else { return nil }
            return cv.use(proposal.profile).map { Used(change: $0, reloads: editor.reloads) }
        }
        guard case .success(let change) = result, let change else { return wasOutdated = true }
        used = change
        kept = nil
    }

    /// Leaves the CV's profile as it is and proposes no more.
    public func keep() {
        wasOutdated = false
        kept = composed.map(Self.gathered) ?? kept
    }

    /// Undoes the last decision, once: the text, its ticked lines and its marks are as they were, or the profile is
    /// proposed again.
    public func undo() async {
        wasOutdated = false
        guard kept == nil else { return kept = nil }
        guard let used else { return }
        self.used = nil
        _ = await editor.changeLines { cv throws(ProposalError) in
            used.reloads == editor.reloads && cv.undo(used.change)
        }
    }

    /// What takes a used profile back.
    private struct Used {
        let change: ProfileChange
        /// `EditorViewModel.reloads` when it was used.
        let reloads: Int
    }
}
