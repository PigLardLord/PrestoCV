import SwiftUI

/// What a status line says about the thing it stands by. A tone gives the mark its symbol and its colour; the words say
/// the same, so the colour is never the only sign. A case lands here with its first user; `ToneTests` walks the cases.
enum Tone: Hashable, Sendable, CaseIterable {
    /// Something went wrong and the person can act on it
    case problem
    /// It works, and a part is missing
    case caution
    /// A piece of work went through
    case done

    /// The symbol of the mark.
    var symbol: Symbol {
        switch self {
        case .problem, .caution: Symbol.alert
        case .done: Symbol.done
        }
    }

    /// The colour of the mark.
    var mark: AnyShapeStyle {
        switch self {
        case .problem: AnyShapeStyle(Color.statusProblem)
        case .caution: AnyShapeStyle(Color.statusCaution)
        case .done: AnyShapeStyle(.secondary)
        }
    }
}
