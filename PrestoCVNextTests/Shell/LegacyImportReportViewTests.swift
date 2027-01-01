#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import SwiftUI
import Testing

/// The report of what the import of the released app's store left out, as the app makes it over old files. The list's
/// marks and the sheet's own closing are in `LegacyImportReportUITests`.
@MainActor
@Suite("The report of the old copies removes them only when the person confirms", .keyboardToItself)
struct LegacyImportReportViewTests {
    private let remove = String(localized: "legacyImport.remove")
    private let removeTitle = String(localized: "legacyImport.remove.title")
    private let notNow = String(localized: "legacyImport.notNow")
    private let remindNoMore = String(localized: "legacyImport.remindNoMore")

    /// A CV of the released app whose email and design the import cannot keep, and whose dates it cannot read.
    private let backend = """
        {"id":"5A000000-0000-4000-8000-000000000001","createdAt":"2026-10-01T00:00:00Z",
         "updatedAt":"2026-10-02T00:00:00Z","name":"Backend",
         "personalInfo":{"name":"Ines Calloway","email":"not an address"},"look":{"palette":"ocean"},
         "relevant_experience":[{"title":"Baker","period":"a while ago"}]}
        """

    /// The launch arguments of a store that holds the old file `backend`, and a damaged one when `damaged` says so.
    private func oldStore(damaged: Bool) throws -> [String] {
        var files = ["cv_5A000000-0000-4000-8000-000000000001.json": backend]
        if damaged { files["cv_5A000000-0000-4000-8000-000000000002.json"] = "not a CV" }
        return [
            "-PrestoCVNextStorage", "old-copies-\(UUID().uuidString)",
            "-PrestoCVNextLegacySeed", try JSONEncoder().encode(files).base64EncodedString(),
        ]
    }

    /// The report a launch with `arguments` makes; without the old files, the launch reads the store as it is.
    private func report(_ arguments: [String]) async throws -> LegacyImportReportViewModel {
        let report = try await ScreenInProcess.composition(arguments).screens.makeLegacyImportReport(
            untitled: "Untitled", numbered: { title, number in "\(title) \(number)" })
        await report.load()
        return report
    }

    private func open(
        _ report: LegacyImportReportViewModel, size: DynamicTypeSize = .large,
        _ body: (ScreenInProcess) async throws -> Void
    ) async throws {
        try await ScreenInProcess.show(LegacyImportReportView(report: report).dynamicTypeSize(size)) { screen in
            try await screen.wait(for: String(localized: "legacyImport.summary \(1)"))
            try await body(screen)
        }
    }

    @Test("It names what each CV lost and how many files were not imported")
    func whatWasLeftOut() async throws {
        try await open(try await report(try oldStore(damaged: true))) { screen in
            #expect(screen.names.contains("Backend, details left out: Design and Email"))
            #expect(screen.names.contains("Backend, to check: A date that was not clear"))
            #expect(screen.shows(String(localized: "legacyImport.header.failed")))
            #expect(screen.shows(String(localized: "legacyImport.failed.damaged \(1)")))
        }
    }

    @Test("The question can be cancelled and keeps the old copies; its Remove removes them for good", arguments: [
        DynamicTypeSize.large, .accessibility5,
    ])
    func removing(size: DynamicTypeSize) async throws {
        let store = try oldStore(damaged: false)
        let first = try await report(store)
        try await open(first, size: size) { screen in
            try screen.tap(remove)
            try await screen.wait(for: removeTitle)
            #expect(screen.shows(String(localized: "legacyImport.remove.message")))
            try screen.tap(String(localized: "legacyImport.cancel"))
            try await screen.wait(for: notNow)
            #expect(first.state == .review)
        }
        let second = try await report(Array(store.prefix(2)))
        try await open(second, size: size) { screen in
            try screen.tap(remove)
            try await screen.wait(for: removeTitle)
            try screen.tap(remove)
            try await screen.wait("The old copies are removed") { second.state == .removed }
            try await screen.wait("Nothing more is asked") { !screen.shows(remove) && !screen.shows(notNow) }
        }
        let third = try await report(Array(store.prefix(2)))
        #expect(third.state == .hidden)
    }

    @Test("Not now brings the report back at the next launch, unless reminders are turned off", arguments: [
        (false, LegacyReportState.review), (true, .hidden),
    ])
    func notNow(noMore: Bool, atTheNextLaunch state: LegacyReportState) async throws {
        let store = try oldStore(damaged: false)
        let first = try await report(store)
        try await open(first) { screen in
            if noMore {
                try screen.tap(remindNoMore)
                #expect(first.remindsNoMore)
            }
            try screen.tap(notNow)
            #expect(!first.isPresented)
        }
        let next = try await report(Array(store.prefix(2)))
        #expect(next.state == state)
    }

    @Test("An old copy that changed since the report stays, the report says so, and Done closes it")
    func keptCopy() async throws {
        let store = try oldStore(damaged: false)
        let report = try await report(store)
        let folder = FileManager.default.temporaryDirectory.appending(path: "PrestoCVNextFixture-\(store[1])/Legacy")
        let old = folder.appending(path: "cv_5A000000-0000-4000-8000-000000000001.json")
        try await open(report) { screen in
            try Data(backend.replacing("Backend", with: "Frontend").utf8).write(to: old)
            try screen.tap(remove)
            try await screen.wait(for: removeTitle)
            try screen.tap(remove)
            try await screen.wait("One old copy stays") { report.state == .keptSome(1) }
            try await screen.waitToRead(String(localized: "legacyImport.result.kept \(1)"))
            #expect(FileManager.default.fileExists(atPath: old.path()))
            try screen.tap(String(localized: "legacyImport.done"))
            #expect(!report.isPresented)
        }
    }

    // MARK: Words

    @Test("The end of the removal is announced, with how many copies stayed", arguments: [
        (LegacyReportState.removed, "Old copies removed."),
        (.keptSome(1), "1 old copy stays on this device. Your CVs are in the app."),
        (.keptSome(3), "3 old copies stay on this device. Your CVs are in the app."),
    ])
    func announced(state: LegacyReportState, expected: String) throws {
        #expect(english(try #require(LegacyImportReportView.announcement(of: state))) == expected)
    }

    @Test("A report that is still open announces nothing", arguments: [LegacyReportState.hidden, .review, .removing])
    func notAnnounced(state: LegacyReportState) {
        #expect(LegacyImportReportView.announcement(of: state) == nil)
    }

    @Test("Every detail a CV can lose has its own name")
    func detailNames() {
        let names = LegacyDetail.allCases.map { english(LegacyImportReportView.name(of: $0)) }
        #expect(names == [
            "Design", "Email", "Phone", "Website", "Skill level", "Certification year", "Certification link",
            "Profile", "Document language", "A date that was not clear",
        ])
    }

    private func english(_ words: LocalizedStringResource) -> String {
        var words = words
        words.locale = Locale(identifier: "en")
        return String(localized: words)
    }
}
#endif
