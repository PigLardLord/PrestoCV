import DiagnosticLogging
import Foundation

/// What the record keeps (ADR 0043): the 100 latest events, none older than 14 days nor dated more than a day ahead, an
/// event that comes again kept once.
/// A store applies it at every entry, and again when it is read, so a record nobody adds to still forgets.
public enum EventRetention {
    /// The most events the record keeps
    public static let limit = 100
    /// The longest the record keeps an event after it last came: 14 days
    public static let age: TimeInterval = 14 * 24 * 60 * 60
    /// The furthest ahead of now an event may be dated: a day. A clock set ahead leaves events that would never age out.
    public static let skew: TimeInterval = 24 * 60 * 60

    /// The record once `entry` came at `time`: the events older than `age` at `time` go first, so that an event that comes
    /// again after its record expired starts again; then a repeat of a kept event moves it last, counted once more, and a
    /// new event goes last; then the oldest past `limit` go.
    public static func record(_ entry: LogEntry, at time: Date, into kept: [RecordedEvent]) -> [RecordedEvent] {
        let new = RecordedEvent(entry, at: time)
        var events = current(kept, at: time)
        if let index = events.firstIndex(where: { $0.isRepeat(of: new) }) {
            let repeated = events.remove(at: index).repeated(as: new)
            events.append(repeated)
        } else {
            events.append(new)
        }
        return current(events, at: time)
    }

    /// The events kept at `time`: those that came last no longer ago than `age` and no more than `skew` ahead, the `limit`
    /// latest of them, oldest first.
    public static func current(_ kept: [RecordedEvent], at time: Date) -> [RecordedEvent] {
        let oldest = RecordedEvent.minute(of: time.addingTimeInterval(-age))
        let latest = RecordedEvent.minute(of: time.addingTimeInterval(skew))
        return Array(kept.filter { $0.last >= oldest && $0.last <= latest }.suffix(limit))
    }
}
