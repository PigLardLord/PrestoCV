#if os(iOS)
@testable import PrestoCV
import PrestoCVComposition
import SwiftUI
import Testing

/// The Settings sheet as the app makes it. That the gear opens it, Done closes it and a link leaves for the browser is
/// in `SettingsUITests`.
@MainActor
@Suite("Settings shows its rows in order, and the tips row whatever the store answers")
struct SettingsViewTests {
    private let contact = String(localized: "settings.support.contact")
    private let privacy = String(localized: "settings.privacy")
    private let tipsRow = String(localized: "settings.tips.title")

    /// Settings over the given answer of the store, open while `body` runs.
    private func open(tips answer: String, _ body: (ScreenInProcess) async throws -> Void) async throws {
        let factory = try await ScreenInProcess.composition(tips: answer).settings
        let settings = SettingsView(
            settings: factory.makeSettings(), licences: factory.makeLicences(),
            diagnostics: factory.makeDiagnostics(), tips: factory.makeTips(),
            support: factory.makeSupport { version, build in "\(version) \(build)" })
        try await ScreenInProcess.show(settings) { screen in
            try await screen.wait(for: contact)
            try await body(screen)
        }
    }

    @Test("The rows come in the groups' order")
    func rowsInOrder() async throws {
        try await open(tips: "offers") { screen in
            let rows = [
                contact, tipsRow, privacy, String(localized: "settings.openSource.statement"),
                String(localized: "settings.openSource.licences"), String(localized: "settings.openSource.source"),
                String(localized: "settings.about.version"), String(localized: "settings.about.build"),
            ]
            try await screen.wait(for: tipsRow)
            try await screen.wait(for: rows[7])
            let shown = screen.names.compactMap { name in rows.first { name.hasPrefix($0) } }
            #expect(shown == rows, "The screen reads \(screen.names)")
        }
    }

    @Test("Version and Build read a value after their name", arguments: [
        "settings.about.version", "settings.about.build",
    ])
    func valuesShow(key: String) async throws {
        let name = String(localized: String.LocalizationValue(key))
        try await open(tips: "offers") { screen in
            try await screen.wait(for: name)
            let label = try #require(screen.names.first { $0.hasPrefix(name) })
            #expect(label.count > name.count + 2, "\(name) has a value: \(label)")
        }
    }

    @Test("The tips row shows whatever the store answers, and opens the reason", arguments: [
        ("notAllowed", String(localized: "settings.tips.notAllowed")),
        ("unreachable", String(localized: "settings.tips.unreachable")),
        ("noOffers", String(localized: "settings.tips.noOffers")),
        ("failed", String(localized: "settings.tips.failed")),
    ])
    func tipsRowAlwaysShows(answer: String, message: String) async throws {
        try await open(tips: answer) { screen in
            try await screen.wait(for: tipsRow)
            try screen.tap(tipsRow)
            try await screen.wait(for: message)
        }
    }
}
#endif
