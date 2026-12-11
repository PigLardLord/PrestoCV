import DiagnosticLogging
import Foundation

/// The text of the support file (ADR 0043): the app's version and build, the system, the kind of device, then the events
/// of the record, newest first, each on one line with its time in UTC to the minute. It names no model and no identifier,
/// and holds only what the facts and the record's words give, so the person sends what the screen showed them.
public enum SupportReport {
    /// The file's text. `events` are the record's, oldest first as the store gives them; nil when the record could not be
    /// read, which the file then says instead of listing any.
    public static func text(facts: DeviceFacts, events: [RecordedEvent]?) -> String {
        var lines = [
            "App: \(facts.appVersion) (\(facts.build))",
            "System: \(facts.system)",
            "Device: \(facts.family.reportName)",
        ]
        switch events {
        case nil:
            lines.append("Events: the record could not be read")
        case let events? where events.isEmpty:
            lines.append("Events: none")
        case let events?:
            lines.append("Events, newest first (UTC):")
            lines += events.reversed().map(line)
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// One event: its time, level, event and fields, and, for one that came more than once, how many times and since when.
    private static func line(of event: RecordedEvent) -> String {
        var parts = [UTCMinute.text(of: event.last), level(event.level), event.event.text]
        parts += event.fields.map { "\($0.key.text)=\(value($0.value))" }
        if event.count > 1 {
            parts.append("(\(event.count) times since \(UTCMinute.text(of: event.first)))")
        }
        return parts.joined(separator: " ")
    }

    private static func level(_ level: LogLevel) -> String {
        switch level {
        case .debug: "debug"
        case .info: "info"
        case .notice: "notice"
        case .error: "error"
        case .fault: "fault"
        }
    }

    /// A value as a log line writes it (ADR 0030): a duration in milliseconds with one decimal.
    private static func value(_ value: RecordedField.Value) -> String {
        switch value {
        case .count(let count): String(count)
        case .duration(let microseconds): milliseconds(microseconds)
        case .flag(let flag): flag ? "true" : "false"
        case .token(let token): token.text
        case .error(let type, let code): code.map { "\(type.text).\($0.text)" } ?? type.text
        }
    }

    /// Milliseconds with one decimal, rounded half away from zero: `41.7ms`.
    private static func milliseconds(_ microseconds: Int64) -> String {
        let magnitude = microseconds.magnitude
        let tenths = magnitude / 100 + (magnitude % 100 >= 50 ? 1 : 0)
        return "\(microseconds < 0 ? "-" : "")\(tenths / 10).\(tenths % 10)ms"
    }
}

/// A time in UTC to the minute, `2026-12-07 18:42`, from the calendar's arithmetic alone: no formatter, no time zone and
/// no locale of the device can change it.
enum UTCMinute {
    /// The first and the last minute it writes as a date: earlier or later times are written as `?`.
    private static let range: ClosedRange<Double> = -62_135_596_800...253_402_300_799

    static func text(of time: Date) -> String {
        let seconds = time.timeIntervalSince1970
        guard range.contains(seconds) else { return "?" }
        let minutes = Int((seconds / 60).rounded(.down))
        let (days, minuteOfDay) = floorDivision(minutes, 1_440)
        let (year, month, day) = civil(days: days)
        return "\(padded(year, 4))-\(padded(month, 2))-\(padded(day, 2)) \(padded(minuteOfDay / 60, 2)):\(padded(minuteOfDay % 60, 2))"
    }

    /// The quotient rounded down, and a remainder that is never negative.
    private static func floorDivision(_ value: Int, _ divisor: Int) -> (Int, Int) {
        let remainder = value % divisor
        return remainder < 0 ? (value / divisor - 1, remainder + divisor) : (value / divisor, remainder)
    }

    /// The year, month and day of a day counted from 1970-01-01, in the proleptic Gregorian calendar (H. Hinnant's
    /// `civil_from_days`).
    private static func civil(days: Int) -> (year: Int, month: Int, day: Int) {
        let shifted = days + 719_468
        let era = (shifted >= 0 ? shifted : shifted - 146_096) / 146_097
        let dayOfEra = shifted - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1_460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let monthIndex = (5 * dayOfYear + 2) / 153
        let day = dayOfYear - (153 * monthIndex + 2) / 5 + 1
        let month = monthIndex < 10 ? monthIndex + 3 : monthIndex - 9
        return (yearOfEra + era * 400 + (month <= 2 ? 1 : 0), month, day)
    }

    private static func padded(_ number: Int, _ digits: Int) -> String {
        let text = String(number)
        return String(repeating: "0", count: max(0, digits - text.count)) + text
    }
}
