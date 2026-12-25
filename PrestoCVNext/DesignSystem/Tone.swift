import SwiftUI

/// What a status line says about the thing it stands by. A tone gives the mark its symbol and its colour; the words say
/// the same, so the colour is never the only sign. A case lands here with its first user; `ToneTests` walks the cases.
enum Tone: Hashable, Sendable, CaseIterable {
    /// Something went wrong and the person can act on it
    case problem
    /// It works, and a part is missing
    case caution
    /// A fact to know, with nothing wrong
    case information
    /// A piece of work went through
    case done

    /// The symbol of the mark.
    var symbol: Symbol {
        switch self {
        case .problem: Symbol.alert
        case .caution: Symbol.caution
        case .information: Symbol.information
        case .done: Symbol.done
        }
    }

    /// The colour of the mark.
    var mark: AnyShapeStyle {
        switch self {
        case .problem: AnyShapeStyle(Color.statusProblem)
        case .caution: AnyShapeStyle(Color.statusCaution)
        case .information, .done: AnyShapeStyle(.secondary)
        }
    }

    /// The colour of the tile at the head of a notice of this tone; nil for thanks, whose notice shows its own mark.
    var tile: TileColour? {
        switch self {
        case .problem: TileColour.problem
        case .caution: TileColour.warning
        case .information: TileColour.azure
        case .done: nil
        }
    }

    /// What VoiceOver reads in place of the tile of a notice of this tone, which says what its colour says; nil for
    /// a notice with no tile.
    var noticeWord: LocalizedStringResource? {
        switch self {
        case .problem: "notice.tone.problem"
        case .caution: "notice.tone.warning"
        case .information: "notice.tone.info"
        case .done: nil
        }
    }
}
