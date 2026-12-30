#if os(iOS)
@testable import PrestoCV
import PrestoCVComposition
import PrestoCVPresentation
import SwiftUI
import Testing

/// Contact support as the app makes it: the record it keeps, the file it shows, and the mail or the share that takes
/// the file away. Mail and the share sheet are the app's stand-ins; the way in from Settings is in `SupportUITests`.
@MainActor
@Suite("Contact support shows the record, sends it and clears it", .keyboardToItself)
struct SupportViewTests {
    private let write = String(localized: "support.with")
    private let clear = String(localized: "support.clear")
    private let empty = String(localized: "support.empty")
    private let fileName = "PrestoCV-support.txt"
    private let address = "support@prestocv.app"
    private let failure = " error import.failed kind=text error=ImportError.tooLarge limit=characters"

    /// Contact support over a record that holds one failed import, open while `body` runs.
    private func open(
        mail: any MailAvailability = SystemMailAvailability(), _ fixtures: [String], storage: String? = nil,
        size: DynamicTypeSize = .large, _ body: (ScreenInProcess, SupportViewModel) async throws -> Void
    ) async throws {
        let place = storage.map { ["-PrestoCVNextStorage", $0] } ?? ["-PrestoCVNextEmptyStorage"]
        let composition = try await ScreenInProcess.composition(place + fixtures, mail: mail)
        let makeSupport: @MainActor () -> SupportViewModel = {
            composition.settings.makeSupport { version, build in "Help with \(version) (\(build))" }
        }
        try await failAnImport(composition.screens.makeImport(support: makeSupport))
        let support = makeSupport()
        let view = NavigationStack { SupportView(support: support) }
            .environment(\.sharesWithStandIn, composition.sharesWithStandIn)
            .environment(\.mailsWithStandIn, composition.mailsWithStandIn)
            .dynamicTypeSize(size)
        try await ScreenInProcess.show(view) { screen in
            try await screen.wait(for: String(localized: "support.explain"))
            try await body(screen, support)
        }
    }

    /// Imports a text longer than an import reads, which the record then holds.
    private func failAnImport(_ importer: ImportViewModel) async throws {
        importer.text = String(repeating: "A line of a text far longer than any CV is.\n", count: 3_000)
        importer.importText()
        for _ in 0..<200 where importer.status == .importing { try await Task.sleep(for: .milliseconds(25)) }
        try #require(importer.status == .failed(.tooLarge))
    }

    @Test("The mail is addressed to support with the file attached, and a sent mail is confirmed")
    func theMail() async throws {
        try await open(["-PrestoCVNextMail", "standIn"]) { screen, support in
            try screen.tap(write)
            try await screen.wait(for: address)
            #expect(screen.shows("Help with "))
            #expect(screen.shows(fileName))
            let attached = try #require(screen.names.first { $0.hasPrefix("App: ") }, "The mail holds the file")
            #expect(attached.contains(failure))
            #expect(attached == support.file)
            try screen.tap("Send")
            try await screen.wait(for: String(localized: "support.mail.sent"))
        }
    }

    @Test("A mail that is not sent stays silent when cancelled and tells a failure", arguments: [
        ("Cancel", false), ("Save draft", false), ("Fail", true),
    ])
    func theMailIsNotSent(button: String, tells: Bool) async throws {
        try await open(["-PrestoCVNextMail", "standIn"]) { screen, support in
            try screen.tap(write)
            try await screen.wait(for: fileName)
            try screen.tap(button)
            try await screen.wait(for: write)
            try await screen.wait("The mail has ended") { support.mail == nil }
            let failed = String(localized: "support.mail.failed")
            if tells { try await screen.wait(for: failed) }
            try await screen.stays("Only a failure is told") {
                screen.shows(failed) == tells && !screen.shows(String(localized: "support.mail.sent"))
            }
        }
    }

    @Test("When the system has no composer to show, the screen says the email could not be prepared")
    func theComposerDoesNotOpen() async throws {
        try await open(mail: SaysItCan(), []) { screen, _ in
            try screen.tap(write)
            try await screen.wait(for: String(localized: "support.mail.failed"))
        }
    }

    @Test("With no account in Mail the address is copied and the file is shared", .pasteboardToItself)
    func withoutMail() async throws {
        try await open(["-PrestoCVNextMail", "none", "-PrestoCVNextShareStandIn"]) { screen, support in
            #expect(screen.shows(String(localized: "support.noMail")))
            #expect(screen.shows(address), "The address can be read, not only copied")
            #expect(!screen.shows(write))
            UIPasteboard.general.string = ""
            try screen.tap(String(localized: "support.copyAddress"))
            #expect(UIPasteboard.general.string == address)
            try await screen.wait(for: String(localized: "support.copied"))
            try screen.tap(String(localized: "support.share"))
            try await screen.wait(for: fileName)
            try screen.tap("Fail")
            try await screen.wait(for: String(localized: "support.share.failed"))
            #expect(support.share == nil)
        }
    }

    @Test("The file is shown on request, and clearing the record empties it")
    func theRecordIsCleared() async throws {
        try await open(["-PrestoCVNextMail", "standIn"]) { screen, _ in
            #expect(!screen.shows("App: "))
            try screen.tap(String(localized: "support.preview"))
            try await screen.wait(for: "App: ")
            #expect(screen.names.contains { $0.contains(failure) })
            #expect(!screen.shows(empty))
            try screen.tap(clear)
            try await screen.wait(for: empty)
            #expect(!screen.shows(clear))
            let file = try #require(screen.names.first { $0.hasPrefix("App: ") }, "The file still shows")
            #expect(file.contains("\nEvents: none"))
        }
    }

    @Test("VoiceOver reads the file in English, and the rows around it in the person's language")
    func theFileIsReadInEnglish() async throws {
        try await open(["-PrestoCVNextMail", "standIn"]) { screen, support in
            try screen.tap(String(localized: "support.preview"))
            try await screen.wait(for: "App: ")
            #expect(screen.voice(of: support.file) == "en")
            let row = String(localized: "support.explain")
            #expect(screen.shows(row), "The row whose voice is asked for is there")
            #expect(screen.voice(of: row) == nil)
        }
    }

    @Test("A record that cannot be cleared says so and stays, and clearing it later empties it")
    func failedClear() async throws {
        let storage = "support-\(UUID().uuidString)"
        let failed = String(localized: "support.clear.failed")
        try await open(["-PrestoCVNextMail", "none"], storage: storage) { screen, _ in
            try screen.tap(String(localized: "support.preview"))
            try await screen.wait(for: "App: ")
            let files = FileManager.default
            let record = files.temporaryDirectory.appending(path: "PrestoCVNextFixture-\(storage)/Support").path()
            try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: record)
            defer {
                do {
                    if files.fileExists(atPath: record) {
                        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: record)
                    }
                } catch {
                    Issue.record(error)
                }
            }
            try screen.tap(clear)
            try await screen.wait(for: failed)
            #expect(screen.names.contains { $0.contains(failure) }, "The record still shows")
            #expect(!screen.shows(empty))

            try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: record)
            try screen.tap(clear)
            try await screen.wait(for: empty)
            #expect(!screen.shows(failed))
        }
    }

    @Test("At the largest text every way to write and the record can be chosen")
    func theLargestText() async throws {
        try await open(["-PrestoCVNextMail", "none"], size: .accessibility5) { screen, _ in
            for key: LocalizedStringResource in [
                "support.copyAddress", "support.share", "support.without", "support.preview", "support.clear",
            ] {
                #expect(screen.isEnabled(String(localized: key)), "\(String(localized: key))")
            }
            try screen.tap(clear)
            try await screen.wait(for: empty)
        }
    }

    @Test("At the largest text every row is tall enough to tap, and the file opens under its own", arguments: [
        ("standIn", ["support.with", "support.without", "support.preview"]),
        ("none", ["support.noMail", "support.copyAddress", "support.share", "support.without", "support.preview"]),
    ])
    func rowsAtTheLargestText(mail: String, rows: [String]) async throws {
        try await open(["-PrestoCVNextMail", mail], size: .accessibility5) { screen, support in
            for key in rows {
                let height = screen.frame(of: String(localized: String.LocalizationValue(key))).height
                #expect(height >= TapTarget.minimumHeight, "\(key) is \(height) points tall")
            }
            #expect(screen.reads(String(localized: "support.explain")), "The explanation is whole")
            #expect(screen.shows(clear) || screen.reads(empty), "Clear, or that the record is empty, shows")
            try screen.tap(String(localized: "support.preview"))
            try await screen.wait(for: "App: ")
            #expect(screen.names.contains(support.file))
        }
    }
}

/// A device that says it can write a mail, whatever the simulator answers.
private struct SaysItCan: MailAvailability {
    func canWriteMail() -> Bool { true }
}
#endif
