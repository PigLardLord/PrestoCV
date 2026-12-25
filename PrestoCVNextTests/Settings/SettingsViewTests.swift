#if os(iOS)
@testable import PrestoCV
import PrestoCVComposition
import SwiftUI
import Testing

/// The Settings sheet as the app makes it. That the gear opens it, its X closes it and a link leaves for the browser is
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
                contact, tipsRow, privacy, String(localized: "settings.openSource.licences"),
                String(localized: "settings.openSource.source"), String(localized: "settings.openSource.statement"),
            ]
            try await screen.wait(for: tipsRow)
            try await screen.wait(for: rows[5])
            let shown = screen.names.compactMap { name in rows.first { name.hasPrefix($0) } }
            #expect(shown == rows, "The screen reads \(screen.names)")
        }
    }

    @Test("The card reads the app's name, its version with the build, and that it is free, before the rows")
    func theCardOfTheApp() async throws {
        let model = try await ScreenInProcess.composition(tips: "offers").settings.makeSettings()
        let version = String(localized: "settings.about.versionBuild \(model.version) \(model.build)")
        try await open(tips: "offers") { screen in
            let card = try #require(screen.names.firstIndex { $0.contains(version) }, "No card in \(screen.names)")
            let label = screen.names[card]
            #expect(label.hasPrefix(model.appName), "The name comes first: \(label)")
            #expect(label.contains(String(localized: "settings.about.tagline")), "\(label)")
            let first = try #require(screen.names.firstIndex { $0.hasPrefix(contact) })
            #expect(card < first, "The card comes before the rows")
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
