internal import PrestoCVDomain

/// What the page of the proposed profile shows (#993).
public enum ProfileStanding: Hashable, Sendable {
    /// The proposal, to decide on.
    case proposed(ProfileProposal)
    /// A used profile opened again, beside the text of before.
    case reviewed(ProfileReview)
    case decided(ProfileDecision)
}

/// What the page says under its title, or how its save goes while it is not done.
public enum ProfileBarLine: Hashable, Sendable {
    case saving(SaveStatus)
    case toDecide
    case decided
}

/// The second line of the row in the form.
public enum ProfileRowLine: Hashable, Sendable {
    case toDecide
    case decided(ProfileDecision.Kind)
}

/// When what a profile is composed with is read: the CV opened, or its language changed.
public struct ProfileOccasion: Hashable, Sendable {
    let isOpen: Bool
    let language: DocumentLanguage?
}

extension ProfileProposalViewModel {
    /// Nil when there is nothing to propose and nothing decided.
    public var standing: ProfileStanding? {
        proposal.map(ProfileStanding.proposed) ?? reviewed.map(ProfileStanding.reviewed)
            ?? decision.map(ProfileStanding.decided)
    }

    /// Nil when the form has no row for it. The row stays after a decision, as the way back to it.
    public var rowLine: ProfileRowLine? {
        if let decision { return .decided(decision.kind) }
        return proposal == nil ? nil : .toDecide
    }

    /// A used profile opened again is still decided. A decision that could not be kept shows as a save that failed.
    public var barLine: ProfileBarLine {
        guard editor.saveStatus == .saved else { return .saving(editor.saveStatus) }
        if hasAnUnkeptDecision { return .saving(.failed) }
        return proposal == nil ? .decided : .toDecide
    }

    public var occasion: ProfileOccasion {
        ProfileOccasion(isOpen: editor.shownCV != nil, language: editor.held?.language)
    }

    /// Opens the page from its row, at a new visit.
    public func open() {
        startVisit()
        editor.openProposedProfile()
    }

    /// Closes the page when it has nothing to show any more, as after a conflict whose stored text needs no proposal.
    public func closeIfEmpty() {
        if standing == nil { editor.closeProposedProfile() }
    }
}
