#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import PrestoCVWorkflowPorts
import SwiftUI
import Testing

/// The licences the app carries, as Settings makes them.
@MainActor
@Suite("Licences lists the work of others and shows each text")
struct LicencesViewTests {
    @Test("Each notice is a row with its licence, and a row opens its notice and its text")
    func aRowOpensItsText() async throws {
        let licences = try await ScreenInProcess.composition(["-PrestoCVNextEmptyStorage"]).settings.makeLicences()
        try await ScreenInProcess.show(NavigationStack { LicencesView(licences: licences) }) { screen in
            let loading = String(localized: "settings.licences.loading")
            try await screen.wait("The wait is told") { screen.reads(loading) }
            await licences.load()
            let first = try #require(licences.rows.first, "The app carries notices")
            try await screen.wait(for: first.title)
            #expect(!screen.reads(loading))
            for row in licences.rows {
                let shown = screen.names.first { $0.hasPrefix(row.title) }
                #expect(shown?.contains(row.licenceName) == true, "\(row.title) names its licence")
            }
            let noOthers = String(localized: "settings.licences.noOthers")
            #expect(screen.shows(noOthers) == (licences.othersState == .noOthers))

            let detail = try #require(licences.detail(of: first.id))
            let paragraph = try #require(detail.licenceParagraphs.first)
            #expect(!screen.shows(paragraph))
            try screen.tap(first.title)
            try await screen.wait(for: paragraph)
            #expect(screen.shows(String(localized: "settings.licences.text")))
            #expect(detail.noticeParagraphs.allSatisfy(screen.shows))
        }
    }

    @Test("Notices that could not be read say so, and a new try lists them")
    func failedRead() async throws {
        let licences = LicencesViewModel(reading: ReadsOnTheSecondTry())
        try await ScreenInProcess.show(NavigationStack { LicencesView(licences: licences) }) { screen in
            let failed = String(localized: "settings.licences.failed")
            await licences.load()
            try await screen.wait(for: failed)
            #expect(!screen.shows("A font"))
            try screen.tap(String(localized: "settings.licences.retry"))
            try await screen.wait(for: "A font")
            #expect(!screen.shows(failed))
        }
    }
}

/// Notices whose first read fails, as the app's own bundled ones never do.
private actor ReadsOnTheSecondTry: LicenceNoticesReading {
    private struct Unreadable: Error {}
    private var hasFailed = false

    func notices() async throws -> [LicenceNotice] {
        guard hasFailed else {
            hasFailed = true
            throw Unreadable()
        }
        let licence = Licence(id: "open", name: "An open licence", text: "Use it freely.")
        return [
            LicenceNotice(id: "font", title: "A font", isThirdParty: true, text: "By its author.", licence: licence),
        ]
    }
}
#endif
