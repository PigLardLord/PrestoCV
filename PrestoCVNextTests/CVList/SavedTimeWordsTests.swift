import SwiftUI
import Testing
import PrestoCVPresentation
@testable import PrestoCV

/// The words after "saved" in every language of the app, each as a native reader would write it there.
@Suite("The words of the time since a CV was saved")
struct SavedTimeWordsTests {

    struct Expected: Sendable, CustomTestStringConvertible {
        let tag: String
        let yesterday: String
        let threeDays: String
        let week: String
        let twoWeeks: String
        let month: String
        let year: String
        var testDescription: String { tag }
    }

    @Test("yesterday, three days, one and two weeks, a month and a year ago", arguments: [
        Expected(
            tag: "en", yesterday: "yesterday", threeDays: "3 days ago", week: "1 week ago", twoWeeks: "2 weeks ago",
            month: "1 month ago", year: "1 year ago"),
        Expected(
            tag: "de", yesterday: "gestern", threeDays: "vor 3 Tagen", week: "vor 1 Woche", twoWeeks: "vor 2 Wochen",
            month: "vor 1 Monat", year: "vor 1 Jahr"),
        Expected(
            tag: "es", yesterday: "ayer", threeDays: "hace 3 días", week: "hace 1 semana", twoWeeks: "hace 2 semanas",
            month: "hace 1 mes", year: "hace 1 año"),
        Expected(
            tag: "es-ES", yesterday: "ayer", threeDays: "hace 3 días", week: "hace 1 semana",
            twoWeeks: "hace 2 semanas", month: "hace 1 mes", year: "hace 1 año"),
        Expected(
            tag: "fr", yesterday: "hier", threeDays: "il y a 3 jours", week: "il y a 1 semaine",
            twoWeeks: "il y a 2 semaines", month: "il y a 1 mois", year: "il y a 1 an"),
        Expected(
            tag: "it", yesterday: "ieri", threeDays: "3 giorni fa", week: "1 settimana fa", twoWeeks: "2 settimane fa",
            month: "1 mese fa", year: "1 anno fa"),
        Expected(
            tag: "pt", yesterday: "ontem", threeDays: "há 3 dias", week: "há 1 semana", twoWeeks: "há 2 semanas",
            month: "há 1 mês", year: "há 1 ano"),
        Expected(
            tag: "pt-PT", yesterday: "ontem", threeDays: "há 3 dias", week: "há 1 semana", twoWeeks: "há 2 semanas",
            month: "há 1 mês", year: "há 1 ano"),
    ])
    func words(expected: Expected) throws {
        #expect(try words(DateComponents(day: -1), in: expected.tag) == expected.yesterday)
        #expect(try words(DateComponents(day: -3), in: expected.tag) == expected.threeDays)
        #expect(try words(DateComponents(day: -7), in: expected.tag) == expected.week)
        #expect(try words(DateComponents(day: -14), in: expected.tag) == expected.twoWeeks)
        #expect(try words(DateComponents(month: -1), in: expected.tag) == expected.month)
        #expect(try words(DateComponents(year: -1), in: expected.tag) == expected.year)
    }

    private func words(_ age: DateComponents, in tag: String) throws -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let now = try Date("2026-12-15T12:00:00Z", strategy: .iso8601)
        let saved = try #require(calendar.date(byAdding: age, to: now))
        return SavedTime(saved: saved, now: now, calendar: calendar).words(in: Locale(identifier: tag))
    }
}
