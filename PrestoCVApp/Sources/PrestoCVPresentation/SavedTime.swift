import Foundation

/// The time since a CV was saved, and how the view words it (R13). Up to the sixth day the system's own names fit after
/// "saved" in every language ("saved yesterday"); from a week on they do not ("guardado semana passada"), so the words
/// give the number there ("1 week ago", #1018).
public struct SavedTime: Hashable, Sendable {
    public enum Wording: Hashable, Sendable {
        /// The system's name for the time where it has one, as "yesterday".
        case named
        /// Always the number, as "1 week ago".
        case numbered
    }

    public let saved: Date
    public let now: Date
    /// Counts the days here and in the view's words, so that both begin the week at the same moment when the clocks
    /// change.
    public let calendar: Calendar

    public init(saved: Date, now: Date, calendar: Calendar) {
        self.saved = saved
        self.now = now
        self.calendar = calendar
    }

    public var wording: Wording {
        let days = calendar.dateComponents([.day], from: saved, to: now).day ?? 0
        return days < 7 ? .named : .numbered
    }
}
