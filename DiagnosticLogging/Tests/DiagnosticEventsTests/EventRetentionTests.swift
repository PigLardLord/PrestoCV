import DiagnosticEvents
import DiagnosticLogging
import Foundation
import Testing

extension LogCategory {
    static let sample = LogCategory("sample")
}

/// A time this many minutes after 2026-12-07 00:00 UTC, with some seconds that the record drops.
func minute(_ minutes: Double, seconds: Double = 17) -> Date {
    Date(timeIntervalSince1970: 1_796_601_600 + minutes * 60 + seconds)
}

/// The record after each entry, from an empty one.
func recorded(_ entries: [(LogEntry, Date)]) -> [RecordedEvent] {
    entries.reduce([]) { kept, next in EventRetention.record(next.0, at: next.1, into: kept) }
}

func entry(_ level: LogLevel, _ event: StaticString, _ fields: LogField...) -> LogEntry {
    LogEntry(level: level, category: .sample, event: event, fields: fields)
}

/// A word as the store reads it back.
func word(_ text: String) throws -> RecordWord {
    try #require(RecordWord(stored: text))
}

/// A failure with a code chosen in code.
enum SampleFailure: LoggableError {
    case broken

    var logCode: StaticString { "broken" }
}

@Suite("What the record keeps")
struct EventRetentionTests {

    @Test("An entry is kept by its level, category, event and fields, at the start of its minute, counted once")
    func anEntryIsKept() throws {
        let kept = recorded([(entry(.notice, "sample.chosen", .token("kind", "pdf"), .count("pages", 3)), minute(5))])

        let event = try #require(kept.first)
        #expect(kept.count == 1)
        #expect(event.level == .notice)
        #expect(event.category == (try word("sample")))
        #expect(event.event == (try word("sample.chosen")))
        #expect(event.fields == [
            RecordedField(key: try word("kind"), value: .token(try word("pdf"))),
            RecordedField(key: try word("pages"), value: .count(3)),
        ])
        #expect(event.first == minute(5, seconds: 0))
        #expect(event.last == minute(5, seconds: 0))
        #expect(event.count == 1)
    }

    @Test("An identifier is never kept, and the other fields stay in their order")
    func identifiersAreLeftOut() throws {
        let cv = try #require(UUID(uuidString: "6F1C2A3B-4D5E-4F60-8A9B-0C1D2E3F4A5B"))
        let kept = recorded([
            (entry(.error, "sample.failed", .count("before", 1), .identifier("cv", cv), .flag("after", true)), minute(0)),
        ])

        #expect(kept[0].fields == [
            RecordedField(key: try word("before"), value: .count(1)),
            RecordedField(key: try word("after"), value: .flag(true)),
        ])
    }

    @Test("An error is kept by its type and code, a duration in microseconds")
    func errorsAndDurations() throws {
        let kept = recorded([
            (entry(.error, "sample.failed", .error(SampleFailure.broken), .duration("elapsed", .milliseconds(41) + .microseconds(660))), minute(0)),
        ])

        #expect(kept[0].fields == [
            RecordedField(key: try word("error"), value: .error(type: try word("SampleFailure"), code: try word("broken"))),
            RecordedField(key: try word("elapsed"), value: .duration(microseconds: 41_660)),
        ])
    }

    @Test("The 101st event drops the oldest")
    func theLimitDropsTheOldest() {
        let entries = (0..<101).map { index in (entry(.error, "sample.failed", .count("index", index)), minute(Double(index))) }

        let kept = recorded(entries)

        #expect(kept.count == EventRetention.limit)
        #expect(kept.first?.fields.first?.value == .count(1))
        #expect(kept.last?.fields.first?.value == .count(100))
    }

    @Test("An event that last came more than 14 days ago is forgotten, at the next entry and when the record is read")
    func oldEventsAreForgotten() throws {
        let fourteenDays = 14.0 * 24 * 60
        let kept = recorded([
            (entry(.error, "sample.old"), minute(0)),
            (entry(.error, "sample.kept"), minute(1)),
            (entry(.error, "sample.new"), minute(fourteenDays + 1, seconds: 0)),
        ])

        #expect(kept.map(\.event) == [try word("sample.kept"), try word("sample.new")])
        #expect(EventRetention.current(kept, at: minute(fourteenDays + 1, seconds: 59)).map(\.event)
            == [try word("sample.kept"), try word("sample.new")])
        #expect(EventRetention.current(kept, at: minute(fourteenDays + 2, seconds: 0)).map(\.event) == [try word("sample.new")])
    }

    @Test("An event that comes again is kept once, last, counted, with the time it came first and last and its latest duration")
    func repeatsCollapse() throws {
        let kept = recorded([
            (entry(.notice, "sample.unavailable", .token("reason", "notEligible"), .duration("elapsed", .milliseconds(2))), minute(0)),
            (entry(.error, "sample.failed"), minute(1)),
            (entry(.notice, "sample.unavailable", .token("reason", "notEligible"), .duration("elapsed", .milliseconds(9))), minute(2)),
            (entry(.notice, "sample.unavailable", .token("reason", "notEligible"), .duration("elapsed", .milliseconds(5))), minute(3)),
        ])

        #expect(kept.map(\.event) == [try word("sample.failed"), try word("sample.unavailable")])
        let repeated = try #require(kept.last)
        #expect(repeated.count == 3)
        #expect(repeated.first == minute(0, seconds: 0))
        #expect(repeated.last == minute(3, seconds: 0))
        #expect(repeated.fields.last?.value == .duration(microseconds: 5_000))
    }

    @Test("Another level, token, count or flag is another event")
    func otherValuesAreOtherEvents() {
        let kept = recorded([
            (entry(.notice, "sample.event", .token("reason", "one")), minute(0)),
            (entry(.notice, "sample.event", .token("reason", "two")), minute(1)),
            (entry(.error, "sample.event", .token("reason", "one")), minute(2)),
            (entry(.notice, "sample.event", .token("reason", "one"), .count("n", 1)), minute(3)),
            (entry(.notice, "sample.event", .token("reason", "one"), .flag("f", true)), minute(4)),
        ])

        #expect(kept.count == 5)
        #expect(kept.allSatisfy { $0.count == 1 })
    }

    @Test("A count read back past the most an event is counted stays at the most, and counting on does not overflow")
    func theCountIsBounded() throws {
        let stored = RecordedEvent(
            level: .error, category: try word("sample"), event: try word("sample.failed"), fields: [], first: minute(0, seconds: 0),
            last: minute(0, seconds: 0), count: .max
        )

        let kept = EventRetention.record(entry(.error, "sample.failed"), at: minute(1), into: [stored])

        #expect(stored.count == 999_999)
        #expect(kept.map(\.count) == [999_999])
    }

    @Test("An event that comes with an earlier time than the one kept, as two threads or a clock set back make it, keeps first before last")
    func anEarlierRepeatKeepsTheTimesInOrder() throws {
        let kept = recorded([
            (entry(.error, "sample.failed"), minute(5)),
            (entry(.error, "sample.failed"), minute(3)),
        ])

        let event = try #require(kept.first)
        #expect(kept.count == 1)
        #expect(event.count == 2)
        #expect(event.first == minute(3, seconds: 0))
        #expect(event.last == minute(5, seconds: 0))
    }

    @Test("An entry with more fields than the record reads back is kept with the first ones only")
    func fieldsAreCapped() throws {
        let fields = (0..<40).map { LogField.count("field", $0) }

        let kept = recorded([(LogEntry(level: .error, category: .sample, event: "sample.failed", fields: fields), minute(0))])

        #expect(kept[0].fields.count == RecordedEvent.maximumFields)
        #expect(kept[0].fields.first?.value == .count(0))
        #expect(kept[0].fields.last?.value == .count(31))
    }

    @Test("The same event again after more than 14 days counts once and starts at the new time, the old count and first time forgotten")
    func aRepeatAfterTheGapStartsAgain() {
        let failed = entry(.error, "sample.failed")
        let kept = recorded([(failed, minute(0)), (failed, minute(5)), (failed, minute(15 * 24 * 60))])

        #expect(kept.map(\.count) == [1])
        #expect(kept.first?.first == minute(15 * 24 * 60, seconds: 0))
    }

    @Test("An event dated more than a day after now, as a clock set ahead leaves it, is forgotten, and one within the day is kept")
    func eventsFromTheFutureAreForgotten() throws {
        let day = 24.0 * 60
        let kept = recorded([
            (entry(.error, "sample.now"), minute(0)),
            (entry(.error, "sample.tomorrow"), minute(day, seconds: 0)),
            (entry(.error, "sample.later"), minute(day + 2, seconds: 0)),
        ])

        #expect(EventRetention.current(kept, at: minute(0)).map(\.event) == [try word("sample.now"), try word("sample.tomorrow")])
        #expect(
            EventRetention.current(kept, at: minute(3)).map(\.event)
                == [try word("sample.now"), try word("sample.tomorrow"), try word("sample.later")]
        )
    }
}

@Suite("The words of the record")
struct RecordWordTests {

    @Test("A word read back holds only letters, digits and _ . < >, from 1 to 128 characters", arguments: [
        ("import.failed", true), ("ImportError", true), ("Wrapper<Int>", true), ("tooLarge_2", true),
        ("", false), ("two words", false), ("line\nbreak", false), ("ada@example.com", false), ("città", false),
        ("Lena Hartmann", false), (String(repeating: "a", count: 128), true), (String(repeating: "a", count: 129), false),
    ])
    func storedWords(text: String, isWord: Bool) {
        #expect((RecordWord(stored: text) != nil) == isWord)
    }

    @Test("A word of the code keeps its letters and turns any other character into _")
    func codeWords() throws {
        let kept = recorded([(LogEntry(level: .error, category: .sample, event: "sample.failed", fields: [.error(Generic<Int>.failure)]), minute(0))])

        #expect(kept[0].fields.first?.value == .error(type: try word("Generic<Int>"), code: nil))
    }
}

/// An error whose type name holds a generic argument.
enum Generic<Value>: Error {
    case failure
}
