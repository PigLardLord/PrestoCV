import Foundation
import Testing
@testable import PrestoCVPresentation

@MainActor
@Suite("Settings")
struct SettingsViewModelTests {

    private func settings(
        address: String, version: String = "1.1", build: String = "140", diagnostics: DiagnosticsFake = DiagnosticsFake()
    ) throws -> SettingsViewModel {
        SettingsViewModel(
            supportAddress: address, privacyPolicy: try #require(URL(string: "https://example.org/privacy.html")),
            sourceCode: try #require(URL(string: "https://example.org/source.html")), version: version, build: build,
            appName: "PrestoCV", diagnostics: diagnostics
        )
    }

    @Test("SettingsViewModel lists the groups in order")
    func groupsInOrder() async throws {
        let settings = try settings(address: "help@example.org", diagnostics: DiagnosticsFake(available: false))
        await settings.appear()

        #expect(settings.groups.map(\.kind) == [.support, .tips, .legal, .openSource, .about])
        #expect(settings.groups.map(\.rows) == [
            [.contactSupport(try #require(URL(string: "mailto:help@example.org")))],
            [.tips],
            [.privacyPolicy(try #require(URL(string: "https://example.org/privacy.html")))],
            [.openSourceStatement, .licences, .sourceCode(try #require(URL(string: "https://example.org/source.html")))],
            [.version("1.1"), .build("140")],
        ])
    }

    @Test("SettingsViewModel passes the version and build it was given")
    func versionAndBuildAsGiven() throws {
        let settings = try settings(address: "help@example.org", version: "1.1.2", build: "152.3")

        #expect(settings.groups.last?.rows == [.version("1.1.2"), .build("152.3")])
        #expect(settings.appName == "PrestoCV")
    }

    @Test("the support row is a mail link to the address with nothing attached, and the address shows under it")
    func supportRowIsAMailLink() throws {
        let settings = try settings(address: "help+cv@example.org")

        #expect(settings.groups.first?.rows.map(\.mailLink) == ["mailto:help+cv@example.org"])
        #expect(settings.supportAddress == "help+cv@example.org")
    }

    @Test("an address that makes no mail link leaves the row out and still shows the address")
    func addressWithoutLinkKeepsTheAddress() throws {
        let settings = try settings(address: "//help")

        #expect(settings.groups.first == SettingsGroup(kind: .support, rows: []))
        #expect(settings.supportAddress == "//help")
    }

    @Test("a link the composition could not make leaves its row out, and Legal with it")
    func missingLinksLeaveTheirRowsOut() async {
        let settings = SettingsViewModel(
            supportAddress: "help@example.org", privacyPolicy: nil, sourceCode: nil, version: "1.1", build: "140",
            appName: "PrestoCV", diagnostics: DiagnosticsFake(available: false)
        )
        await settings.appear()

        #expect(settings.groups.map(\.kind) == [.support, .tips, .openSource, .about])
        #expect(settings.groups[2].rows == [.openSourceStatement, .licences])
    }

    // MARK: The Diagnostics row (decision 7)

    @Test("SettingsViewModel shows the diagnostics row only when the gate is open")
    func diagnosticsRowWhenOpen() async throws {
        let open = try settings(address: "help@example.org", diagnostics: DiagnosticsFake(available: true))
        let closed = try settings(address: "help@example.org", diagnostics: DiagnosticsFake(available: false))

        await open.appear()
        await closed.appear()

        #expect(open.groups.map(\.kind) == [.support, .tips, .legal, .openSource, .about, .diagnostics])
        #expect(open.groups.last?.rows == [.diagnostics])
        #expect(closed.groups.map(\.kind) == [.support, .tips, .legal, .openSource, .about])
    }

    @Test("SettingsViewModel treats a gate that has not answered as closed")
    func diagnosticsRowFailsClosedUntilTheAnswer() async throws {
        let reading = DiagnosticsFake(available: true)
        await reading.answer.close()
        let settings = try settings(address: "help@example.org", diagnostics: reading)

        #expect(!settings.groups.contains { $0.kind == .diagnostics })
        let appearing = Task { await settings.appear() }
        #expect(try await reading.answer.holds(1))
        #expect(!settings.groups.contains { $0.kind == .diagnostics })
        await reading.answer.open()
        await appearing.value

        #expect(settings.groups.last?.kind == .diagnostics)
    }

    @Test("SettingsViewModel asks the gate once, however often the sheet appears")
    func asksOnce() async throws {
        let reading = DiagnosticsFake(available: false)
        let settings = try settings(address: "help@example.org", diagnostics: reading)

        await settings.appear()
        await settings.appear()

        #expect(reading.asked == 1)
        #expect(!settings.groups.contains { $0.kind == .diagnostics })
    }

    @Test("SettingsViewModel asks again while the first answer is pending, and the newest answer shows", .timeLimit(.minutes(1)))
    func asksAgainWhilePending() async throws {
        let reading = DiagnosticsFake(available: true)
        await reading.answer.close()
        let settings = try settings(address: "help@example.org", diagnostics: reading)
        let first = Task { await settings.appear() }
        #expect(try await reading.answer.holds(1))
        let second = Task { await settings.appear() }
        #expect(try await reading.answer.holds(2))

        await reading.answer.open()
        await first.value
        await second.value

        #expect(reading.asked == 2)
        #expect(settings.groups.last?.kind == .diagnostics)
    }
}

// MARK: The Diagnostics ask: cancellation and order

extension SettingsViewModelTests {

    @Test("a sheet whose ask was cancelled before the gate answered applies nothing, and asks again at the next appear")
    func aCancelledAskAppliesNothingAndIsAskedAgain() async throws {
        let reading = DiagnosticsFake(available: true)
        await reading.answer.close()
        let settings = try settings(address: "help@example.org", diagnostics: reading)
        let first = Task { await settings.appear() }
        #expect(try await reading.answer.holds(1))

        first.cancel()
        await reading.answer.open()
        await first.value
        #expect(!settings.groups.contains { $0.kind == .diagnostics })
        #expect(reading.asked == 1)

        await settings.appear()

        #expect(reading.asked == 2)
        #expect(settings.groups.last?.kind == .diagnostics)
    }

    @Test("a sheet that applied an answer asks nothing more, even after a cancelled ask")
    func anAppliedAnswerIsNotAskedAgain() async throws {
        let reading = DiagnosticsFake(available: true)
        let settings = try settings(address: "help@example.org", diagnostics: reading)

        await settings.appear()
        await Task { await settings.appear() }.value
        let cancelled = Task { await settings.appear() }
        cancelled.cancel()
        await cancelled.value

        #expect(reading.asked == 1)
        #expect(settings.groups.last?.kind == .diagnostics)
    }

    @Test("an older ask released after a newer one never overwrites the newer answer", .timeLimit(.minutes(1)))
    func anOlderAnswerNeverOverwritesANewerOne() async throws {
        let reading = DiagnosticsFake(available: true)
        await reading.answer.close()
        let settings = try settings(address: "help@example.org", diagnostics: reading)
        let first = Task { await settings.appear() }
        #expect(try await reading.answer.holds(1))
        let second = Task { await settings.appear() }
        #expect(try await reading.answer.holds(2))

        await reading.answer.releaseNewest()
        await second.value
        #expect(settings.groups.last?.kind == .diagnostics)

        reading.setAvailable(false)
        await reading.answer.open()
        await first.value

        #expect(settings.groups.last?.kind == .diagnostics)
    }
}

// MARK: The tips row (#737)

extension SettingsViewModelTests {

    @Test("SettingsViewModel has the tips group second before the sheet appears, with no question to a store")
    func tipsGroupBeforeAnyAnswer() throws {
        let settings = try settings(address: "help@example.org")

        #expect(settings.groups.map(\.kind) == [.support, .tips, .legal, .openSource, .about])
        #expect(settings.groups[1] == SettingsGroup(kind: .tips, rows: [.tips]))
    }

    @Test("SettingsViewModel keeps the tips group while the gate has not answered, and before the diagnostics group")
    func tipsGroupWhileTheGateIsPending() async throws {
        let reading = DiagnosticsFake(available: true)
        await reading.answer.close()
        let settings = try settings(address: "help@example.org", diagnostics: reading)

        let appearing = Task { await settings.appear() }
        #expect(try await reading.answer.holds(1))
        #expect(settings.groups.map(\.kind) == [.support, .tips, .legal, .openSource, .about])
        await reading.answer.open()
        await appearing.value

        #expect(settings.groups.map(\.kind) == [.support, .tips, .legal, .openSource, .about, .diagnostics])
    }
}

private extension SettingsRow {
    /// The link of a support row as text, nil for any other row.
    var mailLink: String? {
        if case .contactSupport(let link) = self { link.absoluteString } else { nil }
    }
}
