import Foundation
import Testing
import PrestoCVPresentation

@Suite("The time since a CV was saved")
struct SavedTimeTests {

    private static func calendar(in zone: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        return calendar
    }

    private func wording(
        _ age: DateComponents, before now: String, in zone: String = "UTC"
    ) throws -> SavedTime.Wording {
        let calendar = try Self.calendar(in: zone)
        let now = try Date(now, strategy: .iso8601)
        let saved = try #require(calendar.date(byAdding: age, to: now))
        return SavedTime(saved: saved, now: now, calendar: calendar).wording
    }

    @Test("up to the sixth day the time has the system's name", arguments: [
        DateComponents(second: 0), DateComponents(hour: -2), DateComponents(day: -1), DateComponents(day: -3),
        DateComponents(day: -6, hour: -23, minute: -59),
    ])
    func named(age: DateComponents) throws {
        #expect(try wording(age, before: "2026-12-15T12:00:00Z") == .named)
    }

    @Test("from a week on the time is given with its number", arguments: [
        DateComponents(day: -7), DateComponents(day: -14), DateComponents(month: -1), DateComponents(year: -1),
    ])
    func numbered(age: DateComponents) throws {
        #expect(try wording(age, before: "2026-12-15T12:00:00Z") == .numbered)
    }

    @Test("a week is seven days of the calendar, also when the clocks change in it", arguments: [
        "2026-03-30T12:00:00Z", "2026-10-27T12:00:00Z",
    ])
    func clocksChange(now: String) throws {
        #expect(try wording(DateComponents(day: -7), before: now, in: "Europe/Lisbon") == .numbered)
        #expect(try wording(DateComponents(day: -7, minute: 1), before: now, in: "Europe/Lisbon") == .named)
    }

    @Test("a CV saved after the list's clock, as when the clock was set back, keeps the system's name")
    func savedAhead() throws {
        #expect(try wording(DateComponents(day: 8), before: "2026-12-15T12:00:00Z") == .named)
    }
}
