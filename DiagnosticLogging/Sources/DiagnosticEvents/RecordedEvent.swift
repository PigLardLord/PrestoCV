import DiagnosticLogging
import Foundation

/// One event the record keeps (ADR 0043): a log entry of notice and above, by its level, category, event and fields, and
/// when it happened, to the minute. A log entry carries no free text (ADR 0030), and the record keeps less: no identifier,
/// since a support file has no use for the ids of a person's CVs. An event that comes again with the same fields is kept
/// once, with how many times it came and when it came first and last; a duration does not tell two events apart, and the
/// record keeps the latest.
public struct RecordedEvent: Sendable, Equatable {
    public let level: LogLevel
    public let category: RecordWord
    public let event: RecordWord
    public let fields: [RecordedField]
    /// When it came first, to the minute
    public let first: Date
    /// When it came last, to the minute
    public let last: Date
    /// How many times it came: 1 or more
    public let count: Int

    /// The most times an event is counted: a count that reaches it stays there.
    package static let maximumCount = 999_999
    /// The most fields an event keeps: the file reads back no more, so the entry's later ones are left out.
    package static let maximumFields = 32

    /// An event of the record as the store read it back. The store checks each word and each number before it makes one.
    package init(
        level: LogLevel, category: RecordWord, event: RecordWord, fields: [RecordedField], first: Date, last: Date, count: Int
    ) {
        self.level = level
        self.category = category
        self.event = event
        self.fields = fields
        self.first = first
        self.last = last
        self.count = min(max(count, 1), Self.maximumCount)
    }

    /// The entry as the record keeps it: its identifiers left out, its time cut to the minute.
    init(_ entry: LogEntry, at time: Date) {
        let minute = Self.minute(of: time)
        self.init(
            level: entry.level, category: RecordWord(code: entry.category.name), event: RecordWord(code: entry.event.description),
            fields: Array(entry.fields.compactMap(RecordedField.init).prefix(Self.maximumFields)), first: minute, last: minute, count: 1
        )
    }

    /// The same event, come once more as `later`: counted, with the fields it came with now. Its times stay in order
    /// whichever came first, as two threads or a clock set back can make `later` the earlier.
    func repeated(as later: RecordedEvent) -> RecordedEvent {
        RecordedEvent(
            level: level, category: category, event: event, fields: later.fields, first: min(first, later.first),
            last: max(last, later.last),
            count: min(count, Self.maximumCount - 1) + 1
        )
    }

    /// Whether two events are the same event: the same level, category, event and fields, durations aside.
    func isRepeat(of other: RecordedEvent) -> Bool {
        level == other.level && category == other.category && event == other.event
            && fields.filter(\.tellsApart) == other.fields.filter(\.tellsApart)
    }

    /// The start of the minute `time` falls in
    static func minute(of time: Date) -> Date {
        Date(timeIntervalSince1970: (time.timeIntervalSince1970 / 60).rounded(.down) * 60)
    }
}

/// A value of a recorded event, of the kinds a log field has, but the identifier (ADR 0030, ADR 0043).
public struct RecordedField: Sendable, Equatable {
    public enum Value: Sendable, Equatable {
        case count(Int)
        /// A duration in microseconds
        case duration(microseconds: Int64)
        case flag(Bool)
        case token(RecordWord)
        /// The type of an error, and its code when it has one
        case error(type: RecordWord, code: RecordWord?)
    }

    public let key: RecordWord
    public let value: Value

    /// A field as the store read it back.
    package init(key: RecordWord, value: Value) {
        self.key = key
        self.value = value
    }

    /// The field as the record keeps it, or nil for an identifier, which the record never keeps.
    init?(_ field: LogField) {
        let value: Value
        switch field.value {
        case .count(let count): value = .count(count)
        case .duration(let duration): value = .duration(microseconds: Self.microseconds(duration))
        case .flag(let flag): value = .flag(flag)
        case .token(let token): value = .token(RecordWord(code: token))
        case .identifier: return nil
        case .error(let type, let code): value = .error(type: RecordWord(code: type), code: code.map { RecordWord(code: $0) })
        }
        self.init(key: RecordWord(code: field.key), value: value)
    }

    /// Whether the field tells two events apart: every field but a duration does.
    var tellsApart: Bool {
        if case .duration = value { return false }
        return true
    }

    /// A duration in whole microseconds, rounded down, and bounded where it would not fit.
    private static func microseconds(_ duration: Duration) -> Int64 {
        let (seconds, attoseconds) = duration.components
        let (whole, overflow) = seconds.multipliedReportingOverflow(by: 1_000_000)
        guard !overflow else { return seconds < 0 ? .min : .max }
        let (total, sumOverflow) = whole.addingReportingOverflow(attoseconds / 1_000_000_000_000)
        guard !sumOverflow else { return seconds < 0 ? .min : .max }
        return total
    }
}

/// A word of the record: a name or a code chosen in code, such as `import.failed`, `tooLarge` or `ImportError`. It holds
/// only ASCII letters, digits and `_ . < >`, from 1 to 128 characters, so it can carry no sentence, no address and no
/// name a person wrote (ADR 0043).
public struct RecordWord: Sendable, Hashable {
    public let text: String

    /// The longest a word may be
    package static let maximumLength = 128

    /// A word of the code, as it is: any other character becomes `_`, a word too long is cut, and an empty one is `_`.
    /// Only the record makes one, from a log entry, whose words come from the code (ADR 0030).
    init(code: String) {
        let kept = String(code.unicodeScalars.prefix(Self.maximumLength).map { Self.allows($0) ? Character($0) : "_" })
        text = kept.isEmpty ? "_" : kept
    }

    /// A word read back from the store, or nil when it is not one a log entry can give.
    package init?(stored: String) {
        guard (1...Self.maximumLength).contains(stored.unicodeScalars.count), stored.unicodeScalars.allSatisfy(Self.allows) else {
            return nil
        }
        text = stored
    }

    private static func allows(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar {
        case "a"..."z", "A"..."Z", "0"..."9", "_", ".", "<", ">": true
        default: false
        }
    }
}
