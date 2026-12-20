/// How far a save has come, as a code the view draws as the mark beside the save status in the editor's bar (#696,
/// R13).
public enum SaveProgress: Hashable, Sendable {
    /// The store is being written or read.
    case saving
    /// The store holds what the form shows, and nothing waits.
    case saved
}

extension SaveStatus {
    /// Whether the status is brief: a few words that say where the text stands (saved, waiting for the pause, being
    /// saved), which stand under the CV's name in the editor's bar. Any other status explains a problem in a sentence,
    /// too long for the bar, which the form shows in full.
    public var isBrief: Bool {
        switch self {
        case .saved, .pending, .saving: true
        case .notEnoughContent, .textTooLong, .tooManyEntries, .tooLarge, .unreadable, .conflict, .deletedElsewhere,
             .failed:
            false
        }
    }

    /// The mark of a save under way or done, nil for a status whose words stand alone.
    public var progress: SaveProgress? {
        switch self {
        case .saving: .saving
        case .saved: .saved
        case .pending, .notEnoughContent, .textTooLong, .tooManyEntries, .tooLarge, .unreadable, .conflict,
             .deletedElsewhere, .failed:
            nil
        }
    }
}
