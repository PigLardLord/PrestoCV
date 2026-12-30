import PrestoCVPresentation
import SwiftUI

// The words of the proposed profile (#993): the view model gives codes and the person's words, and only the view turns
// them into sentences (R13).

enum ProposedProfileWords {
    /// That `count` sentences of the person's seem cut off and are not in the proposal.
    static func leftOut(_ count: Int) -> LocalizedStringResource {
        count == 1 ? "proposedProfile.leftOut" : "proposedProfile.leftOut.several \(count)"
    }
}

extension ProfileRowLine {
    var words: LocalizedStringResource {
        switch self {
        case .toDecide: "proposedProfile.line"
        case .decided(let kind): kind.words
        }
    }
}

extension ProfileBarLine {
    var words: LocalizedStringResource {
        switch self {
        case .saving(let status): status.words
        case .toDecide: "proposedProfile.toDecide"
        case .decided: "corrections.allDecided"
        }
    }

    var isBrief: Bool {
        switch self {
        case .saving(let status): status.isBrief
        case .toDecide, .decided: true
        }
    }

    /// The mark in front of the words: that of a save, as on the page of the corrections.
    var mark: SaveStatusTitle.Mark? {
        switch self {
        case .saving(let status): status.progress?.mark
        case .toDecide, .decided: nil
        }
    }
}

extension ProfileDecision.Kind {
    var words: LocalizedStringResource {
        switch self {
        case .used: "proposedProfile.decided.used"
        case .edited: "corrections.decided.edited"
        case .kept: "corrections.decided.kept"
        case .leftEmpty: "proposedProfile.decided.leftEmpty"
        }
    }
}

extension ProfileProposal.Source {
    var words: String {
        switch self {
        case .tickedLine: String(localized: "proposedProfile.source.ticked")
        case .qualities: String(localized: "proposedProfile.source.quality")
        case .answer(let question):
            String(localized: "proposedProfile.source.answer \(String(localized: question.words))")
        case .text: String(localized: "proposedProfile.source.text")
        }
    }
}

private extension ProfileProposal.Question {
    /// The question as the coach asks it.
    var words: LocalizedStringResource {
        switch self {
        case .years: "coach.question.years"
        case .aboutThem: "coach.question.goals"
        }
    }
}
