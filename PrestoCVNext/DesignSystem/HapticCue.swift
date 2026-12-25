import SwiftUI

/// What a haptic says, as the system plays it: a screen names a cue and never the system's feedback (#694). A cue lands
/// with its first user.
enum HapticCue: CaseIterable {
    /// A piece of work went through, such as a copy of a CV or a tip
    case success
    /// Something the person asked to remove is gone, such as a CV: a light tap
    case removal
    /// Something the person asked to add is there, such as a row of the editor: a light tap
    case addition

    fileprivate var feedback: SensoryFeedback {
        switch self {
        case .success: .success
        case .removal: .impact(weight: .light)
        case .addition: .impact(weight: .light)
        }
    }
}

extension View {
    /// Plays `cue` each time `trigger` changes.
    func haptic<Trigger: Equatable>(_ cue: HapticCue, trigger: Trigger) -> some View {
        sensoryFeedback(cue.feedback, trigger: trigger)
    }

    /// Plays `cue` when `trigger` changes and `condition` holds for its old and new value.
    func haptic<Trigger: Equatable>(
        _ cue: HapticCue, trigger: Trigger, condition: @escaping (Trigger, Trigger) -> Bool
    ) -> some View {
        sensoryFeedback(cue.feedback, trigger: trigger, condition: condition)
    }
}
